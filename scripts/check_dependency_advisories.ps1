param([string]$Flutter = 'flutter')
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath (Split-Path -Parent $PSScriptRoot)
$inventoryText = & $Flutter pub deps --json
if ($LASTEXITCODE -ne 0) { throw 'Dependency inventory failed.' }
$inventory = ($inventoryText -join "`n") | ConvertFrom-Json
$packages = @($inventory.packages | Where-Object { $_.source -eq 'hosted' })
$queries = @($packages | ForEach-Object {
    @{ package = @{ ecosystem = 'Pub'; name = $_.name }; version = $_.version }
})
$response = Invoke-RestMethod -Method Post -Uri 'https://api.osv.dev/v1/querybatch' `
    -ContentType 'application/json' -Body (@{ queries = $queries } | ConvertTo-Json -Depth 8) -TimeoutSec 60
if (@($response.results).Count -ne $packages.Count) { throw 'Incomplete OSV response.' }
$findings = @()
for ($index = 0; $index -lt $packages.Count; $index++) {
    $result = $response.results[$index]
    $findings += @{ package = $packages[$index].name; version = $packages[$index].version; advisories = @($result.vulns) }
    if ($result.next_page_token) { throw 'OSV response requires pagination; cannot certify a complete scan.' }
}
$diagnostics = Join-Path (Get-Location) 'build/diagnostics'
New-Item -ItemType Directory -Path $diagnostics -Force | Out-Null
@{ checkedAt = [DateTime]::UtcNow.ToString('o'); source = 'https://api.osv.dev/v1/querybatch'; packages = $findings } |
    ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $diagnostics 'dependency-advisories.json') -Encoding utf8
$affected = @($findings | Where-Object { @($_.advisories | Where-Object { $_ }).Count -gt 0 })
if ($affected.Count -gt 0) {
    $affected | ConvertTo-Json -Depth 8 | Write-Output
    throw "$($affected.Count) dependencies have reported advisories. Review the retained report."
}
Write-Output "OSV reported no advisories for $($packages.Count) hosted Pub dependencies. Native dependency inventory is retained separately."
