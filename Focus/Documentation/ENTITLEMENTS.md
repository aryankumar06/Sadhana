# Focus — Signing, Entitlements & Apple Developer Portal Guide

**Status:** Milestone 0 (Capability & Signing Audit)  
**Team ID:** `<TEAM_ID>` (configured locally in gitignored `Focus/Config/LocalSigning.xcconfig`)
**Bundle Identifier Prefix (`<PREFIX>`):** `dev.sadhana.focus` (configurable via `.xcconfig`)

---

## 1. Current Signing & Provisioning Audit

Verified directly on the host machine during Milestone 0:

| Item | Verified Status |
| :--- | :--- |
| **Development Identity** | `<DEVELOPMENT_SIGNING_IDENTITY>` (local Keychain / Xcode Automatic Signing) |
| **Distribution Identity** | `<DISTRIBUTION_SIGNING_IDENTITY>` (App Store / TestFlight) |
| **Team ID** | `<TEAM_ID>` (`Focus/Config/LocalSigning.xcconfig`, gitignored) |
| **Deployment Targets** | iOS `17.0` (`TARGETED_DEVICE_FAMILY = 1`, iPhone-only), watchOS `10.0` |
| **Local Provisioning Profiles** | 10 profiles installed for unrelated apps. **ZERO** Focus provisioning profiles exist locally. |
| **Capability Profiles Locally** | **ZERO** local profiles contain `com.apple.developer.family-controls`, `com.apple.security.application-groups`, or `com.apple.developer.icloud-container-identifiers`. |
| **Family Controls Distribution Approvals** | **ZERO** Family Controls Distribution approvals exist today. |
| **Registered Test Device (Local Pairing)** | `<OWNER_IPHONE>` (`<DEVICE_UDID>`). Register owner's physical iPhone and paired Apple Watch in Apple Developer Portal. |

> **Honesty Gate:** Focus is **NOT** currently eligible for TestFlight or App Store distribution. Do not claim App Store readiness until Apple approves the Family Controls Distribution entitlement for every applicable target and signed release archives are verified on physical hardware.

---

## 2. Per-Target Entitlement Matrix

Principles:
- **Least privilege:** Only grant an entitlement to targets that directly invoke the corresponding Apple framework.
- **No Screen Time entitlements on Widgets or Watch:** `FamilyControls` is unavailable on watchOS, and iOS Widgets are read-only display surfaces that must never touch `ManagedSettings` or `DeviceActivity`.
- **Single CloudKit endpoint:** Only `Focus-iOS` receives iCloud / CloudKit entitlements. Extensions and Watch never access CloudKit.

| Target | Bundle Identifier | `com.apple.developer.family-controls` | `com.apple.security.application-groups` | iCloud / CloudKit (`iCloud.dev.sadhana.focus`) | `aps-environment` (M7 CloudKit silent push) |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `Focus-iOS` | `dev.sadhana.focus.ios` | **Required** (`.individual` auth, picker, ManagedSettings, DeviceActivity) | **Required** (`group.dev.sadhana.focus`) | **Required (M7+)** (`CloudKit` service) | Optional (M7+, for silent subscription notifications) |
| `Focus-ActivityMonitor` | `dev.sadhana.focus.ios.activitymonitor` | **Required** (runs `DeviceActivityMonitor` & applies `ManagedSettingsStore`) | **Required** (`group.dev.sadhana.focus`) | **No** | **No** |
| `Focus-ShieldConfiguration` | `dev.sadhana.focus.ios.shieldconfiguration` | **Required** (`ManagedSettingsUI` shield configuration service) | **Required** (`group.dev.sadhana.focus`) | **No** | **No** |
| `Focus-ShieldAction` | `dev.sadhana.focus.ios.shieldaction` | **Required** (`ManagedSettings` shield action service) | **Required** (`group.dev.sadhana.focus`) | **No** | **No** |
| `Focus-Widgets` | `dev.sadhana.focus.ios.widgets` | **No** (display-only) | **Required** (`group.dev.sadhana.focus`) | **No** | **No** |
| `Focus-Watch` | `dev.sadhana.focus.ios.watchkitapp` | **No** (unavailable on watchOS) | **Required (M8)** (`group.dev.sadhana.focus.watch`) | **No** (syncs via WatchConnectivity) | **No** |
| `Focus-WatchWidgets` | `dev.sadhana.focus.ios.watchkitapp.widgets` | **No** (unavailable on watchOS) | **Required (M9)** (`group.dev.sadhana.focus.watch`) | **No** | **No** |

---

## 3. Reference `.entitlements` Configurations

### 3.1 `Focus-iOS.entitlements`
- **M1–M6 (local enforcement; this is the file already in the repo at `Applications/iOS/App/Focus-iOS.entitlements`):**
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.developer.family-controls</key>
    <true/>
    <key>com.apple.security.application-groups</key>
    <array>
        <string>group.dev.sadhana.focus</string>
    </array>
</dict>
</plist>
```
- **M7+ (adds CloudKit Private Database):**
```xml
    <key>com.apple.developer.icloud-container-identifiers</key>
    <array>
        <string>iCloud.dev.sadhana.focus</string>
    </array>
    <key>com.apple.developer.icloud-services</key>
    <array>
        <string>CloudKit</string>
    </array>
```

### 3.2 Screen Time Extensions (`Focus-ActivityMonitor`, `Focus-ShieldConfiguration`, `Focus-ShieldAction`)
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.developer.family-controls</key>
    <true/>
    <key>com.apple.security.application-groups</key>
    <array>
        <string>group.dev.sadhana.focus</string>
    </array>
</dict>
</plist>
```

### 3.3 `Focus-Widgets.entitlements`
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.application-groups</key>
    <array>
        <string>group.dev.sadhana.focus</string>
    </array>
</dict>
</plist>
```

### 3.4 `Focus-Watch.entitlements` & `Focus-WatchWidgets.entitlements`
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.application-groups</key>
    <array>
        <string>group.dev.sadhana.focus.watch</string>
    </array>
</dict>
</plist>
```

---

## 4. Family Controls: Development vs. Distribution Entitlements

Apple enforces a strict two-tier model for `com.apple.developer.family-controls`:

| Dimension | Family Controls (Development) | Family Controls (Distribution) |
| :--- | :--- | :--- |
| **Apple Portal Capability Name** | `Family Controls (Development)` (under Capabilities) | `Family Controls (Distribution)` (under Additional Capabilities after approval) |
| **Manual Apple Approval Required?** | **No** — immediately selectable in Apple Developer Portal for paid Developer Program accounts | **Yes** — requires submitting Apple's Family Controls Entitlement Request Form and receiving approval |
| **Allowed Build Types** | Debug / Development builds signed with `Apple Development` installed directly from Xcode onto registered physical iOS devices | Ad Hoc, TestFlight, and App Store Release archives signed with `Apple Distribution` |
| **Scope of Approval** | Enabled per App ID by the Account Holder / Admin | Granted **per individual App ID** — must be approved for `Focus-iOS` AND each Screen Time extension App ID (`Focus-ActivityMonitor`, `Focus-ShieldConfiguration`, `Focus-ShieldAction`) |
| **Current Status for Focus** | **Configure on Apple Developer Portal for `<TEAM_ID>`** | **Requires explicit Apple distribution approval** — blocks M11 (TestFlight / App Store) until approved |

### Platform Costs & Account Requirements
- **Apple Developer Program Membership:** Required (paid annual subscription) for `Family Controls (Development)`, App Groups, CloudKit, TestFlight, and App Store distribution. Free personal Apple IDs cannot provision `com.apple.developer.family-controls`.
- **iCloud / CloudKit:** Uses the owner's personal iCloud Private Database quota; no external server cost, but subject to Apple's CloudKit rate limits and user storage quota.

---

## 5. Exact Manual Apple Developer Portal Actions

All actions below must be performed by the Account Holder / Admin for Team `<TEAM_ID>` at `https://developer.apple.com/account`:

### Phase A — Required Before the M1 Physical-Device Gate and M5 (Development Signing)
1. **Verify Device Registration (`Certificates, Identifiers & Profiles -> Devices`):**
   - Confirm `<OWNER_IPHONE>` (`<DEVICE_UDID>`) is registered under Team `<TEAM_ID>`.
   - Later (before M8), register the paired Apple Watch UDID as well.
2. **Register App Groups (`Identifiers -> + -> App Groups`):**
   - Create `group.dev.sadhana.focus` (Description: `Focus iOS App Group`).
   - Create `group.dev.sadhana.focus.watch` (Description: `Focus watchOS App Group`).
3. **Register CloudKit Container (`Identifiers -> + -> iCloud Containers`):**
   - Create `iCloud.dev.sadhana.focus` (Description: `Focus Personal Private CloudKit Container`).
4. **Register All 7 Explicit App IDs (`Identifiers -> + -> App IDs -> App`):**
   - `dev.sadhana.focus.ios` — Enable: `App Groups` (attach `group.dev.sadhana.focus`), `Family Controls (Development)`, and `iCloud` (Include CloudKit support, attach `iCloud.dev.sadhana.focus`).
   - `dev.sadhana.focus.ios.activitymonitor` — Enable: `App Groups` (`group.dev.sadhana.focus`), `Family Controls (Development)`.
   - `dev.sadhana.focus.ios.shieldconfiguration` — Enable: `App Groups` (`group.dev.sadhana.focus`), `Family Controls (Development)`.
   - `dev.sadhana.focus.ios.shieldaction` — Enable: `App Groups` (`group.dev.sadhana.focus`), `Family Controls (Development)`.
   - `dev.sadhana.focus.ios.widgets` — Enable: `App Groups` (`group.dev.sadhana.focus`).
   - `dev.sadhana.focus.ios.watchkitapp` — Enable: `App Groups` (`group.dev.sadhana.focus.watch`).
   - `dev.sadhana.focus.ios.watchkitapp.widgets` — Enable: `App Groups` (`group.dev.sadhana.focus.watch`).
5. **Provisioning Profiles (Automatic or Manual):**
   - With Xcode Automatic Signing enabled for Team `<TEAM_ID>`, allow Xcode to generate/download Development profiles containing the exact entitlements above, OR manually create `iOS App Development` profiles for each iOS/extension App ID linked to `<DEVELOPMENT_SIGNING_IDENTITY>` and device `<DEVICE_UDID>`.
   - Verify downloaded profiles in `~/Library/MobileDevice/Provisioning Profiles/` contain `com.apple.developer.family-controls` before testing on hardware.

### Phase B — Required Before M11 (TestFlight & App Store Distribution)
1. **Submit Family Controls Distribution Entitlement Request:**
   - Navigate to Apple's official request form: `https://developer.apple.com/contact/request/family-controls-distribution`.
   - Sign in as the **Account Holder** for Team `<TEAM_ID>`.
   - Submit requests covering **every App ID that requires `com.apple.developer.family-controls`**, explicitly listing:
     - `dev.sadhana.focus.ios`
     - `dev.sadhana.focus.ios.activitymonitor`
     - `dev.sadhana.focus.ios.shieldconfiguration`
     - `dev.sadhana.focus.ios.shieldaction`
   - **Required justification accuracy:**
     - Clearly state that Focus is a **personal digital-wellbeing / self-restriction app for a single adult owner on their own iPhone** using `AuthorizationCenter.shared.requestAuthorization(for: .individual)` ONLY.
     - Explicitly confirm that the app does **not** use `.child` authorization, Family Sharing, parental controls, or remote device management.
     - Explain how each extension is used: `DeviceActivityMonitor` applies/clears scheduled focus shields; `ShieldConfiguration` renders the Focus shield screen; `ShieldAction` handles user interaction on the shield.
     - Confirm all `FamilyActivitySelection` tokens remain strictly device-local and are never transmitted off-device.
2. **Enable `Family Controls (Distribution)` on Portal After Apple Approval:**
   - Once Apple sends approval confirmation emails, open each approved App ID in `Certificates, Identifiers & Profiles -> Identifiers -> Additional Capabilities` and check **`Family Controls (Distribution)`**.
3. **Regenerate Distribution Provisioning Profiles:**
   - Regenerate App Store / TestFlight distribution profiles signed with `<DISTRIBUTION_SIGNING_IDENTITY>` for all 7 targets and verify `com.apple.developer.family-controls` is embedded in the 4 Screen Time targets' distribution profiles.
4. **App Store Connect & CloudKit Production Promotion:**
   - Create the App Store Connect record for `dev.sadhana.focus.ios`.
   - Deploy the CloudKit Development schema to **Production** in CloudKit Dashboard prior to TestFlight/App Store validation.
   - Include clear App Review Notes explaining the personal `.individual` self-restriction purpose and how reviewers can grant Screen Time authorization and test blocking a selected app on a physical iPhone.

---

## 6. Repository State vs. This Matrix (Milestone 0 cross-reference)

| Item | State today |
| :--- | :--- |
| `Applications/iOS/App/Focus-iOS.entitlements` | Exists: `com.apple.developer.family-controls` + `group.dev.sadhana.focus` (matches §3.1 M1–M6 block). Built with `CODE_SIGNING_ALLOWED=NO`; **no signed build has been made**. |
| Entitlement files for the 3 Screen Time extensions, Widgets, Watch, WatchWidgets | Do not exist (targets not created yet: M1 remainder / M5 / M8 Watch / M9 widgets). |
| Portal App IDs, App Groups, iCloud container, profiles | **None exist** (Phase A not done). Simulator builds work without them; the App Group then falls back to `Application Support/FocusFallback/` and reports `.localFallback` truthfully — a fallback run is **not** evidence that the App Group works. |
| Family Controls Distribution | 0 approvals (Phase B not started). |

## 7. Networking & App Transport Security (Study OS)

- No entitlement is required for outbound HTTPS. The only outbound hosts are `www.youtube.com` (oEmbed, M3) and `i.ytimg.com` (thumbnails). Both are standard HTTPS; **no `NSAppTransportSecurity` keys (`NSAllowsArbitraryLoads`, `NSExceptionDomains`, etc.) are to be added to any target.** A pull request that adds one fails the M11 audit ([SECURITY.md](SECURITY.md) §8.1).
- Screen Time extensions, widgets, and the Watch app make **no network requests**; only `Focus-iOS` does.
- Push (`aps-environment`) is optional and only for CloudKit silent notifications in M7; its absence must not break sync (polling on foreground remains).

## 8. Milestone Cross-Reference

| Milestone | Entitlement/Portal work it needs |
| :--- | :--- |
| M1 (remaining) | Phase A for `Focus-iOS` + `Focus-ActivityMonitor` + `Focus-ShieldConfiguration` + `Focus-ShieldAction` (family-controls Development + App Group); device registration; device online |
| M2–M4, M6 | None beyond M1's (local data only) |
| M5 | Same as M1; physical gate must already have passed |
| M7 | iCloud container + CloudKit capability on `Focus-iOS`; optional push |
| M8 | Watch App IDs + `group.dev.sadhana.focus.watch`; Watch UDID; watchOS runtime |
| M9 | Widget App IDs (`…ios.widgets` with iOS App Group, `…watchkitapp.widgets` with watchOS App Group); no Screen Time or iCloud entitlement on widgets |
| M10 | None (UI polish only) |
| M11 | Phase B (Distribution approval), distribution profiles, CloudKit schema promoted to Production, App Store Connect record |
