# KernalScan by Kernalscape

An offline barcode and QR scanner for iPhone, built with Flutter. It has no account, backend, analytics or network lookups.

| | Proposal (verify availability before use) |
|---|---|
| App Store title | KernalScan – Barcode Scanner |
| Home Screen name | KernalScan |
| Bundle ID | `com.kernalscape.kernalscan` |
| Target | iPhone, iOS 17+, version 1.0.0 (1) |

## Status

| Step | State |
|---|---|
| Code, analysis, unit and widget tests | Done on Windows. Details under [Checks](#checks-windows). |
| iOS compilation | **Not run yet.** It needs a macOS host. See Route A, step 1. |
| Signing | **Not done.** It needs your Apple team. |
| Installation | **Not done.** |
| Camera on a real iPhone | **Not verified.** Follow `docs/iphone-checklist.md`. |

## Layout

```
lib/main.dart                  shipping entry point (always the real camera)
lib/preview/main_preview.dart  preview entry point: simulated camera, "PREVIEW" banner
lib/app/                       app shell, tabs, dependency scope
lib/core/                      theme, database (versioned migrations), platform services, widgets
lib/features/<feature>/        domain / data / ui for scanner, result, history, batch,
                               export, catalog, generator, settings
test/                          unit, data (SQLite via FFI), widget and preview tests
assets/brand/                  editable SVGs (mark, app icon) and the source logo
tool/                          trace_logo.py (icon/launch assets), make_test_sheet.dart
docs/                          iphone-checklist.md, test-sheet/
codemagic.yaml                 manual-only CI workflows
```

## Checks (Windows)

```powershell
flutter pub get --enforce-lockfile
dart format lib test tool
flutter analyze
flutter test
# Layout previews (simulated camera) rendered to build\previews\*.png:
$env:KS_PREVIEWS = "1"; flutter test test/previews; Remove-Item Env:KS_PREVIEWS
```

`lib/preview/main_preview.dart` is an interactive preview with a fake camera and a PREVIEW banner. This project only has the iOS platform. To run the preview on Windows you would first need `flutter create --platforms=windows .`, which adds a `windows/` folder; that path is untested.

The previews are layout checks only, not camera tests. They render with Segoe UI in place of San Francisco.

If a check fails:
- `flutter analyze` prints file:line. Fix and re-run.
- `flutter test --plain-name "<test name>"` re-runs a single test.
- For a lockfile error, run `flutter pub get` once and review the `pubspec.lock` diff.

## Costs

| Item | Cost |
|---|---|
| xcross | Free, AGPL-3.0 |
| Apple ID / Personal Team | Free. Apps expire after **7 days**, only works on your own devices, no ad hoc or TestFlight. |
| Apple Developer Program | Paid yearly membership. Needed for ad hoc IPAs (Route A), TestFlight and the App Store. |
| Codemagic | macOS build minutes beyond the free allowance are billed. The ad hoc route is not free unless you stay within it. Check current pricing. |

## Apple SDK licence and the two routes

Apple's Xcode and SDK licence allows using the SDK only on Apple-branded computers. That splits the work:

- **Route A (Windows PC):** a macOS cloud host builds and signs. Windows only installs the finished, signed IPA over USB. **No Apple credentials and no SDK on Windows.**
- **Route B (direct xcross):** build, sign and hot reload with xcross itself. Use this **only on a host where the licence permits SDK use**, for example Linux running on Apple hardware. It is not for this Windows PC.

## Route A: Codemagic build, USB install from Windows

### 1. Unsigned compile check (no credentials)

Connect this repo to Codemagic and start **iOS compile check** by hand. It runs analyze, tests and `flutter build ios --release --no-codesign`. **Its output is unsigned and cannot be installed.**

### 2. Apple setup (paid membership, done by you in the Apple Developer site)

1. Find the iPhone UDID by running `xcross inspect devices` (step 4). Keep it private.
2. Register the device under Certificates, Identifiers & Profiles → Devices.
3. Create the App ID `com.kernalscape.kernalscan`, or your own if it is taken.
4. Create an **Apple Distribution** certificate.
5. Create an **Ad Hoc** provisioning profile for that App ID that includes the device.
6. In Codemagic → Team settings → codemagic.yaml settings → Code signing identities, upload the certificate (.p12 with its password) and the profile.
   - Alternatively, connect an App Store Connect API key there and let Codemagic fetch them.

Secrets live only in Codemagic's encrypted storage, never in this repo or chat. Never paste passwords, keys or 2FA codes into chat.

### 3. Signed ad hoc IPA (manual)

Start **Signed ad hoc IPA** by hand. When it finishes, download `KernalScan.ipa` (or `kernalscan.ipa`) from the build's **Artifacts** list (path `build/ios/ipa/`). Save it in a folder such as `C:\KernalScan\`.

### 4. Install over USB on Windows

```powershell
# Install xcross. Review install.ps1 first: this pipes a remote script into PowerShell.
irm https://raw.githubusercontent.com/arxdeus/xcross/main/install.ps1 | iex
# Open a NEW terminal so PATH updates, then:
xcross --version
xcross --help
xcross install --help
```

1. Connect the iPhone with a cable.
2. Tap **Trust This Computer**.
3. Turn on Settings → Privacy & Security → **Developer Mode**, then restart when asked.

```powershell
cd C:\KernalScan
xcross inspect devices                 # iPhone listed (redact the UDID in any report)
xcross inspect ".\KernalScan.ipa"      # signing identity, provisioning profile, entitlements
xcross install ".\KernalScan.ipa" --no-resign --no-launch --usb
```

- `--no-resign` installs the IPA exactly as Codemagic signed it, so no Apple sign-in is needed on Windows.
- Before installing, confirm in `xcross inspect` that the profile is **Ad Hoc** for `com.kernalscape.kernalscan`. If inspect does not list device UDIDs, check the profile in the Apple Developer site includes this iPhone.
- Then tap the **KernalScan** icon on the Home Screen.

An IPA built remotely and installed by USB has **no hot reload**.

Never install an unsigned build or an App Store export this way: neither runs on a personal device.

## Route B: direct xcross workflow (permitted hosts only)

Read this before any sign-in. xcross warns: *"Use a secondary Apple ID, not your primary one. Apple may treat sign-ins from non-Mac hosts as unusual activity and lock the account."*

On a permitted host (example: Linux on an Apple-branded Mac):

```bash
xcross setup                                   # Swift, LLVM, Python, device tools
xcross sdk install ~/Downloads/Xcode_26.xip    # path to the Xcode.xip you downloaded from Apple
xcross flutter doctor
xcross flutter build --release --ipa           # unsigned compile check (not installable)
xcross auth --apple-id <secondary-apple-id>    # interactive; enter credentials only in the terminal
```

- On first run `xcross auth` asks which bundle ID to use. Keep `com.kernalscape.kernalscan` if your team can register it. A free Personal Team may need a unique variant.
- A free Personal Team build expires after 7 days. After that, rebuild and reinstall.
- An App Store Connect API key (`xcross auth --issuer-id … --key-id … --private-key …`) avoids an Apple ID sign-in on that host.

```bash
sudo xcross tunnel            # terminal 1, elevated; once per reconnect (Windows hosts: Administrator PowerShell)
xcross flutter run            # terminal 2: debug build with hot reload (press r / R)
xcross flutter install        # install a release build
```

## Troubleshooting

| Symptom | Fix |
|---|---|
| `xcross inspect devices` shows nothing | Use a data cable. Unlock the phone and tap Trust. Check the xcross requirements page for Windows USB drivers. |
| Install fails with a profile or signing error | The device is not in the Ad Hoc profile. Add the UDID, regenerate the profile, rebuild in Codemagic. |
| App icon greys out, or "Untrusted Developer" | Personal Team builds need Settings → General → VPN & Device Management → trust. Ad hoc builds do not. |
| App stops opening after 7 days | Personal Team profile expired. Rebuild. |
| Camera stays black | Check Settings → KernalScan → Camera. Close other camera apps. |
| `xcross tunnel` refuses to run | Use an Administrator PowerShell (Windows) or sudo (Linux). |
| Codemagic says "No matching profiles" | `bundle_identifier` in `codemagic.yaml` must match the App ID in the profile. |

## Behaviour notes

- **Formats:** EAN-13, EAN-8, UPC-A, UPC-E, Code 128, Code 39, QR, Data Matrix and PDF417.
  - iOS (Apple Vision) reports UPC-A as EAN-13 with a leading `0`. KernalScan keeps that exact value and shows the 12-digit UPC-A form separately.
- **Batch counting:** a code held still counts once. iOS sends nothing while no code is visible, so "it left" means no detection for 2 s while the camera was running. Time paused behind sheets never counts. **+1** adds a unit explicitly. A cooldown alone never re-counts a code that stays in view.
- **Export:**
  - CSV is UTF-8 with BOM and CRLF, following RFC 4180. Fields containing `,` `"` or line breaks are quoted, with `"` doubled.
  - With Spreadsheet-safe CSV on (the default), values starting with `= + - @`, Tab or CR get a leading `'` so spreadsheets don't run them as formulas. Turn it off in Settings for systems that need exact values.
  - KernalScan keeps raw values internally. Escaping happens only in the file.
  - When importing into Excel or Numbers, set the **value** column to **Text** to keep leading zeros. The `.xlsx` export already stores codes as text.
  - JSON keeps raw values.
  - The bundled PDF font is Noto Sans (OFL), which covers Latin, Greek and Cyrillic. Other scripts may not render in PDF, so use CSV, XLSX or JSON for those.
- **Privacy:**
  - Scan contents are never logged and camera frames are never saved.
  - Photo import uses the system picker with no library access.
  - With History off, new scans and batches aren't saved, and existing records stay until you clear them. Favorite and Export still work.
  - Wi-Fi passwords and one-time-password secrets are masked and not saved by default.
#   k e r n a l s c a n  
 