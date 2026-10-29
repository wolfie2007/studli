# Studli network-access feature: feasibility research

**Date:** 2026-10-25. **Status:** exploratory only. Three tools remain locked: Bill Roulette, Scan to PDF and offline one-phone Imposter Game. The owner asked whether an optional VPN or simpler VPN-free approach could help on Pakistani university Wi-Fi where social-media services are blocked. No network feature is approved for implementation.

## Main finding

A VPN can be built/integrated, but there is no universal small client-side switch that bypasses every kind of campus block without an alternate traffic route. Encrypted DNS can mitigate DNS-response manipulation or DNS-only filtering when the chosen resolver is reachable. It does not alter the destination IP of the subsequent social-app connection, so IP blocking remains. Application/hostname inspection and encrypted-DNS restrictions can add other barriers. Even tunnel endpoints/protocols can be blocked. The actual filtering mechanism on any target campus is unestablished.

Primary technical sources: [RFC 9505: censorship techniques](https://www.rfc-editor.org/rfc/rfc9505.html), [RFC 7754: blocking/filtering](https://www.rfc-editor.org/rfc/rfc7754.html), [RFC 9076: DNS privacy](https://www.rfc-editor.org/rfc/rfc9076.html), [Google secure DNS transports](https://developers.google.com/speed/public-dns/docs/secure-transports).

## Product options

| Approach | Where it helps | Cost/limitations |
| --- | --- | --- |
| User configures Android Private DNS | DNS-only blocks, if external encrypted DNS is permitted | No Studli relay servers; user changes OS setting; Android 9+; resolver/network-dependent; may affect internal campus domains/captive login |
| Studli uses encrypted DNS for its own requests | Studli-originated requests only | Cannot change Instagram/TikTok/other apps' connections; not a device-wide unblocker |
| Local DNS changer via Android VpnService | Routes selected DNS through a chosen resolver without relaying all application traffic | Still uses Android's VPN interface/consent and can conflict with another VPN; still cannot overcome general IP/app blocking |
| Per-app proxy | Apps or browser explicitly support that proxy | External relay, recurring traffic/server costs and protocol support; not universal Android-app compatibility |
| Full device/per-app VPN tunnel | Can route traffic through an accessible remote endpoint when direct destination access is blocked | Ongoing bandwidth/servers, reliability/security operations and consent; may itself be blocked; no universal guarantee |

Android supports Private DNS using DNS over TLS from Android 9: https://developers.google.com/speed/public-dns/docs/using . Programmatic global private DNS setters are device-owner/management APIs, not ordinary consumer app toggles: https://developer.android.com/reference/android/app/admin/DevicePolicyManager . A normal Studli flow should not promise to silently change these settings.

Cloudflare explicitly distinguishes DNS-only mode, which does not tunnel device traffic, from WARP traffic-and-DNS tunneling: https://developers.cloudflare.com/warp-client/warp-modes/ . Existing encrypted DNS and tunnel products mean this would not, by itself, be a new technical breakthrough.

## Android and distribution considerations

Android VpnService requires system user consent and the VPN right can be revoked when another application is granted it. Platform VPN overview: https://developer.android.com/develop/connectivity/vpn .

Google Play restricts VpnService use to core VPN functionality or listed qualifying purposes. A small VPN tile in a primarily study-library app cannot be assumed eligible; actual applicability and review remain unresolved. This is a concrete distribution issue, not a claim that all possible Studli network features are forbidden. https://support.google.com/googleplay/android-developer/answer/12564964 .

No Pakistan-specific legal conclusion was researched or asserted. No campus firewall was scanned, network setting changed, authentication bypass attempted or traffic intercepted.

## Recommendation

Do not lock an 'unblocks all campus Wi-Fi without VPN' promise. First test the same affected apps/sites on actual representative campus Wi-Fi with mobile-data fallback disabled, before and after a user-selected reachable encrypted-DNS setting. Record the campus/network, date, blocked service, baseline and outcome. If it works, that supports a limited DNS-based workaround for that network, not all universities. Restore the user's prior DNS setting if campus resources or login stop resolving.

If DNS is insufficient, evaluate a properly operated VPN/proxy as a separate service decision, including recurring traffic costs and Play eligibility. Do not present a proxy as cost-free simply because it is not named a VPN. No APK-size, bandwidth-price, RAM, battery or network-success claims have been measured here.

Research/documentation only. No app source, permissions, dependencies, device network settings, screens or visible strings changed. Existing Session 59 analyzer/test results remain the latest observed runtime health checks; no new implementation to test in this inquiry.
