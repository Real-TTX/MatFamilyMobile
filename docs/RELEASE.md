# Releasing MatFamily for iOS

The steps are the same for every app of the family (MatPhotoMobile, MatFamilyMobile, MatDoMobile …); the commands run in `ios/`.

**On TestFlight since 2026-12-29** (0.1.0, builds 20261229.1741, with the sign-in at MatCloud 20261229.2013 and, with the filled button of the sign-in, 20261230.812; App Store Connect 6853760319, group "Intern"). The identifiers, the app group and the app of the steps 2 and 3
exist; every upload only on the owner's word.

## Once: the account (the person, nobody else)

1. **Apple Developer Program** (99 € a year): fastest in the app "Apple Developer" on the iPhone; the Apple ID needs two-factor authentication.
   As a person the store names that person as the seller; a company needs a D-U-N-S number. Apple confirms within about two days.
2. **Identifiers** (developer.apple.com → Certificates, Identifiers & Profiles, the team chosen at the top right – an Apple ID may be in several):
   - the App ID `info.schmoldt.matfamily` (Identifiers → "+" → App IDs → App, explicit). Since the widgets: capability App Groups;
   - the App ID `info.schmoldt.matfamily.widgets` (the widgets), also with App Groups;
   - the app group `group.info.schmoldt.matfamily` (Identifiers → App Groups), assigned to **both** App IDs (Configure): the API cannot do that, only the website;
   - **a device**: automatic signing archives for development first and wants a device of the team ("Your team has no devices"). The Mac mini
     itself is one (Devices → "+", platform macOS, its Provisioning UDID from `system_profiler SPHardwareDataType`): an Apple silicon Mac counts for
     iOS profiles. (`CODE_SIGN_IDENTITY="Apple Distribution"` with automatic signing is refused as "conflicting provisioning settings".)
3. **The app in App Store Connect** (the API cannot make an app, only the website): Apps → "+" → New App: iOS, the name (unique in the whole store – when "MatFamily" is taken, e.g.
   "MatFamily – Familienplaner"; the home screen still says MatFamily), primary language German, bundle ID `info.schmoldt.matfamily`, SKU e.g. `matfamily-ios`,
   full access. The maker is **Matthias Schmoldt** (Settings › *Über* and `NSHumanReadableCopyright` say so, the version's Copyright is
   `2026 Matthias Schmoldt`). The pages the store asks for are on matthix.de, the same ones *Über* links to (`AboutView`): the privacy policy
   https://matthix.de/datenschutz, support https://matthix.de/app-support, the imprint https://matthix.de/impressum. TestFlight → Test
   Information keeps feedback `hi@matthix.de` and marketing URL `https://matthix.de` (once set it cannot be empty; only the testers see it). The
   seller of an individual's account is the person's legal name.
4. **A team key of the App Store Connect API**: Users and Access → Integrations → App Store Connect API (the first time: request access, agreeing to
   its terms) → Team Keys → "+", role **Admin** (it makes the certificates and the profiles). The `.p8` downloads only once (Brave keeps it as
   an unconfirmed `….tmp` in Downloads until "Keep" is clicked: that file is the key). It goes onto the Mac and nowhere else (not into the repo, a
   log or a chat), from the PC:

   ```powershell
   scp $HOME\Downloads\AuthKey_XXXXXXXXXX.p8 mac-mini:.appstoreconnect/private_keys/
   ```

5. **`~/.appstoreconnect/matmobile.env` on the Mac** – ids, no secret (the Team ID: developer.apple.com → Account → Membership; the Issuer ID: above the
   list of keys):

   ```
   TEAM_ID=XXXXXXXXXX
   ASC_ISSUER_ID=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx
   ASC_KEY_ID=XXXXXXXXXX
   ```

6. **TestFlight** on the iPhone (App Store). The holder of the account is an internal tester of every build; others: App Store Connect → the app →
   TestFlight → Internal Testing (people of the team) or External Testing (anybody with a link, after a short Beta App Review).

## Every upload

```bash
scripts/mac.sh archive      # MatFamily as it ships, unsigned: compiles in Release, checks the bundle – no account needed
scripts/mac.sh testflight   # the same signed and uploaded
```

`scripts/testflight.sh` (through `build.sh`) archives in Release with automatic signing through the key (`-allowProvisioningUpdates`), exports with
`scripts/ExportOptions.plist` (app-store-connect, upload) and checks what ships: the app with its `PrivacyInfo.xcprivacy`, one build number,
none of the DEBUG hooks of the tests (`MATFAMILY_*`). The build number is the time in UTC (`20261209.1530`; `BUILD_NUMBER` sets another), the version
`MARKETING_VERSION` of `project.yml` – raise it for a release with new features. Logs: `build/archive.log`, `build/upload.log` on the Mac.

Over SSH the login keychain of the Mac is locked (nobody is signed in there), and Xcode keeps the certificates it makes in the default keychain: the script
makes a keychain of its own (`matmobile-build.keychain`, its password in `~/.appstoreconnect/keychain-password`, made by the script – never the Mac's),
unlocks it and makes it the default while it runs; the default and the search list of before come back at the end.

App Store Connect processes a build for some 5–15 minutes; then it is in TestFlight. A build of TestFlight runs out after 90 days.

## The privacy manifest

`ios/Resources/PrivacyInfo.xcprivacy`: no tracking, no data collected (the app talks only to the server the person connects, never to the maker), and the reasons of
the APIs with a required reason the app uses. `scripts/check-release.sh` compares them with the code: a new use of such an API goes in there, else App Store Connect
warns or refuses.

## Later: the App Store

- The privacy policy URL and the support URL: the pages on matthix.de above.
- App Privacy in App Store Connect: "Data Not Collected" (as the manifest says); the age rating; the trader status of the EU (DSA).
- Texts and screenshots in German and English (6.9" iPhone: the iPhone 18 Pro Max of `scripts/mac.sh screenshots`). The app is for iPhone and iPad
  (`TARGETED_DEVICE_FAMILY` 1,2): the iPad needs screenshots of its own and is reviewed too – or the first release is for the iPhone alone.
- **A demo for App Review**: the app does nothing without a server. A MatFamily reachable from the internet with a sample family and an account for the reviewers, with
  the steps of the sign-in in the browser in the notes for the review.
