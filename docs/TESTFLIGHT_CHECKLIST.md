# TestFlight checklist

State on 30 December 2026, checked with Xcode 27.3. The project signs with a personal team, which cannot upload to TestFlight. A paid Apple Developer Program account is needed.

## Ready now

- Release archive builds (unsigned). The only warnings are about the future Swift 6 language mode, plus one notice that no App Intents metadata was found.
- App, widgets and monitor extension are all version 1.0, build 1.
- Export compliance is answered in `Info.plist` (`ITSAppUsesNonExemptEncryption` is false).
- Microphone and speech recognition permission texts are present.
- Privacy manifests are in the app and widgets. The only required-reason API found in the code is UserDefaults, which both declare. The monitor extension uses none.
- The app makes no network calls of its own. It links to the privacy policy (the page loads).
- Minimum iOS and iPadOS is 26.0, the first version with the on-device model framework (FoundationModels).

## Steps after moving to the paid account, in order

1. **Ask Apple for Family Controls (Distribution) first.** It can take days or weeks. Request it for both `dev.Mohith.Litmus` and `dev.Mohith.Litmus.LitmusShieldMonitor`; each bundle ID is approved separately. The text to paste is in [APP_BLOCKING_APPROVAL.md](APP_BLOCKING_APPROVAL.md).
2. In Xcode, set the new team on all three targets (Litmus, LitmusWidgets, LitmusShieldMonitorExtension). If Xcode says a bundle ID or the App Group `group.dev.Mohith.Litmus` is not available, the personal team may still hold it.
3. **iCloud:** add the iCloud capability to the Litmus target and tick **Key-value storage** only. The app does not use CloudKit, so there is no container or schema to set up or deploy.
4. **Screen Time**, once approved: add Family Controls to the Litmus target and to LitmusShieldMonitorExtension. The monitor extension has no entitlements file today, so without this step apps stay blocked after a timer ends until Litmus is opened again. `Litmus.release.entitlements` and `LitmusShieldMonitor.release.entitlements` show the expected keys; the project does not use them.
5. Raise the build number on all three targets for every upload.
6. In App Store Connect: privacy answers (no data collected by the developer), age rating, test information, and Beta App Review before external testers.

**If Family Controls is not approved yet**, upload without it. Everything else works, and the App Blocking screen says blocking is not available. Decide whether to keep that row visible for testers.

## Tell testers

- Checking answers in their own words needs Apple Intelligence: a supported device (iPhone 15 Pro or newer, or an iPad with M1 / A17 Pro or newer), switched on and downloaded.
- Without it no answer in the student's own words passes. On the keyword path, none of 173 correct test answers passed. Aarushi now says so on screen.

## Worth doing, not blocking

- **App size:** about 290 MB before App Store thinning (was 690). 547 images without transparency are stored as JPEG (quality 92); images with transparency and 17 that lost too much detail stay as PNG. Keep the asset catalog's own "lossy" switch off: it drops to 15-bit colour.
- The app registers for remote notifications without the Push Notifications entitlement. App Store Connect may send a warning email. Add the capability, or ignore it.

## Not verified

- Signing, upload and App Store Connect processing (needs the paid account).
- Screen Time blocking and iCloud backup on a real device. The code was checked against Apple's documentation only.

## Test these first on a real device

- Block an app and a category, start a short timer, close Litmus: the shield should lift when the time is up (this is the monitor extension).
- Strict Mode: close and reopen during a timer; apps stay blocked until the time is up.
- Strict Mode: remove Litmus's Screen Time access during a timer; the hold should release (within about 10 seconds of reopening).
- A child's account in Family Sharing: see whether Allow Screen Time Access works. If not, the screen shows a message pointing to a parent.
- A chosen category is also blocked in Safari.
- Reset App lifts any shield.
- iCloud: back up, delete the app, reinstall, restore. The restore offer can arrive a little after first launch.
- iCloud Backup shows Off when iCloud Drive is off, even if signed in.
- iCloud here is backup and restore. A second device does not update by itself; use Restore. A learner deleted on one device can return from another device's backup.
- Speech recognition and grading speed on real hardware.
