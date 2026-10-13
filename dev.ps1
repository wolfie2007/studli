param([string]$DeviceId)
$ErrorActionPreference='Stop'
Set-Location -LiteralPath $PSScriptRoot
$env:BOT='true'
$env:CI='true'
$env:JAVA_HOME='D:\SDK\java\jdk-17.0.20.1+1'
$env:ANDROID_HOME='D:\SDK\android'
$env:ANDROID_SDK_ROOT=$env:ANDROID_HOME
$env:JAVA_TOOL_OPTIONS='-Djdk.net.unixdomain.tmpdir=D:/SDK/java-temp -Djava.io.tmpdir=D:/SDK/java-temp'
$flutter='D:\SDK\flutter\bin\flutter.bat'
$adb=Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe'
if(-not (Test-Path -LiteralPath $flutter)){throw 'Flutter SDK is missing at D:\SDK\flutter.'}
if(-not $DeviceId){
  $connected=@((& $adb devices) | Where-Object {$_ -match '^\S+\s+device\b'})
  if($connected.Count -eq 0){throw 'Connect an Android phone by USB, enable USB debugging, and accept Allow USB debugging on the phone. Then run this script again.'}
  if($connected.Count -gt 1){& $adb devices;throw 'Multiple phones are connected. Run .\dev.ps1 -DeviceId YOUR_DEVICE_ID.'}
  $DeviceId=($connected[0] -split '\s+')[0]
}
Write-Host 'Starting Study Library. Press r for hot reload, R for restart, q to stop.'
& $flutter run -d $DeviceId
exit $LASTEXITCODE
