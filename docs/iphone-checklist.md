# iPhone hardware checklist

Run this on a real iPhone (iOS 17+). The automated tests use a simulated camera, so they cannot cover anything below. Record pass/fail, the iPhone model and the iOS version. Leave the UDID and Apple ID out of any shared copy.

Use `docs/test-sheet/` for the codes.

| # | Check | Expected |
|---|---|---|
| 1 | First launch | Opens straight on the scanner and shows "Scan with your camera". **Continue** shows the iOS prompt with: "KernalScan uses your camera to read barcodes and QR codes on this device." |
| 2 | Deny camera, then enable it in Settings and return | First shows "Camera access is off" and History still works. After returning from Settings the camera starts. |
| 3 | EAN-13 sheet code | Exactly `4006381333931`. One light haptic and the brackets pulse. |
| 4 | UPC-A sheet code | `0012345678905` with "UPC-A form 012345678905" listed separately. |
| 5 | QR link | Host `example.com`. Nothing opens until you tap **Open in Browser…** and confirm. |
| 6 | Copy, then Scan Next | The clipboard holds the exact value. Scanning resumes once, with no double sheet. |
| 7 | Swipe the sheet down | Scanning resumes. |
| 8 | Two-code sheet | **Choose** appears. Tapping either outline gives that code. |
| 9 | Rapid scans: 10 different items in a row | Each one opens a sheet. No stale sheets and no crash. |
| 10 | Low light | Torch toggles. Pinch zoom works and the zoom chip shows the level. |
| 11 | Batch: hold one code still for 5 s | Exactly 1 unit. |
| 12 | Batch: move it out for 2 s or more, then back | 2 units. **+1** adds one more, **Undo** removes it. |
| 13 | Batch: alternate two different items quickly | Each one counts with no delay. |
| 14 | Batch: open Export, cancel the share sheet | The batch is still there. Discard asks for confirmation. |
| 15 | Export CSV to Files and open it in Numbers or Excel | UTF-8 text, leading zeros kept when the value column is imported as Text, `=` values prefixed with `'`. |
| 16 | Background the app while scanning, then return | The green camera indicator turns off in the background, and the camera resumes only on the Scan tab. |
| 17 | Switch to History or Settings | The camera indicator turns off. |
| 18 | Phone call or Control Center during scanning | The camera stops, then recovers afterwards. |
| 19 | Gallery import: one code, several codes, no code, Cancel | The result sheet, the picker, a "No code found" message, and no change, in that order. No Photos permission prompt appears. |
| 20 | Airplane Mode | Everything works. |
| 21 | Turn History off, then scan | Nothing is saved. **Favorite** saves the scan. |
| 22 | Wi-Fi QR | Password masked. It is not saved unless you turn on "Save codes with passwords". |
| 23 | Settings: Larger Text at maximum, VoiceOver on | Controls reachable, buttons labelled, quantity adjustable by swiping up and down. |
| 24 | Light and dark appearance | Every screen is readable. |
| 25 | Disconnect USB, quit the app, reopen from the Home Screen | The app launches. History persists. |
