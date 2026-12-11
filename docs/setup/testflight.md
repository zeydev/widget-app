# TestFlight uploads from GitHub Actions

The workflow in `.github/workflows/testflight.yml` builds the app on a Mac runner, signs it with automatic signing, and uploads it to TestFlight. It runs only when you start it by hand. It needs four secrets, an app record in App Store Connect, and an App Group with the right identifier.

## Create the App Store Connect API key

1. Open App Store Connect, then Users and Access, then Integrations, then the App Store Connect API tab.
2. Choose Add, name the key (for example `Sill CI`), and set the role to App Manager.
3. Download the `.p8` file. Apple shows the download link once, so keep the file somewhere safe outside the repo.
4. Note three values on that page: the Key ID, the Issuer ID, and your Team ID. The Team ID also sits at the top right of the Apple Developer account page.

The App Manager role can manage builds and sign with automatic provisioning. A narrower role cannot.

## Set the four secrets

Set each secret on the GitHub repo with `gh secret set`. The workflow stops with a clear error if any one is empty.

```powershell
gh secret set ASC_KEY_ID
gh secret set ASC_ISSUER_ID
gh secret set APPLE_TEAM_ID
```

Each command prompts for the value, so the value stays out of your shell history and out of chat logs.

For the key file itself, encode the `.p8` as base64 first (next section), then set it the same way:

```powershell
gh secret set ASC_KEY_P8_BASE64
```

## Encode the .p8 file on Windows

In PowerShell, in the folder that holds the downloaded key:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("AuthKey_X.p8"))
```

Replace `AuthKey_X.p8` with the real file name. Copy the one long line it prints and paste it when `gh secret set ASC_KEY_P8_BASE64` prompts. Do not commit the file or the base64 text. The workflow decodes the secret into the runner temp folder, uses it to sign, and deletes it at the end of the run.

## Create the app record once

Automatic signing can create a bundle ID and a provisioning profile. It cannot create the app record in App Store Connect, and the upload fails without one. The preflight step in the workflow checks for the record and stops with the same instructions below if it is missing.

1. Open https://appstoreconnect.apple.com/apps and choose + then New App.
2. Platform: iOS. Name: Sill - AI Widget Studio. The plain name Sill is already taken in App Store Connect. Primary language: English (U.S.).
3. Bundle ID: `com.zeydev.sill`. SKU: `com.zeydev.sill`.
4. Save. You do not need screenshots, pricing, or review details yet. TestFlight only needs the record to exist.

## Enable the App Group

The app and the widget both claim `group.com.zeydev.sill` in their entitlements, so the group must exist and both identifiers must use it.

1. Open https://developer.apple.com/account/resources/identifiers/list/bundleId
2. Under App Groups, create `group.com.zeydev.sill` if it is absent.
3. Open the app identifier `com.zeydev.sill`, tick App Groups, select the group, and save.
4. Open the widget identifier `com.zeydev.sill.widget`, tick App Groups, select the same group, and save.

If either identifier does not exist yet, create it with that bundle ID and tick App Groups on it. The archive step can create missing identifiers during automatic signing, but the group itself still has to exist first.

## Run the workflow

From the repo root, start the workflow by hand:

```powershell
gh workflow run testflight.yml
```

Or open the Actions tab in GitHub, pick TestFlight, choose Run workflow, and confirm. The job uses the run number as the build number, so each run uploads a new build under the same marketing version. Watch the run until it finishes. A green run means the build reached App Store Connect. The build still needs processing time there before it shows in TestFlight.

To check the setup without uploading, run the same checks the workflow runs:

```powershell
py tools/testflight_preflight.py --self-test
```

That command runs offline assertions and makes no network calls. The full preflight with real secrets runs as a step in the workflow.

## Install the build on the iPhone

1. Open App Store Connect, open Sill, then TestFlight. Wait until the build finishes processing and shows as usable.
2. Create an internal test group if you have none, add the build, and add your Apple ID as a tester.
3. On the iPhone, install TestFlight from the App Store, open the invite or the TestFlight app, and install Sill from there.

## Troubleshooting

### No app record

The preflight step fails and prints the manual step. Create the record as described in "Create the app record once" above, then run the workflow again. No code change fixes this, because the API rejects the idea of creating an app record.

### Missing App Group

Signing fails with a message about `group.com.zeydev.sill`, or the preflight step reports the group is not enabled on one identifier. Enable the group on both identifiers as described above. Check the identifier spelling first: the app is `com.zeydev.sill` and the widget is `com.zeydev.sill.widget`.

### Duplicate build number

App Store Connect rejects a build number it has seen for that marketing version. The workflow sets the build number from the GitHub run number, which always rises, so a duplicate means a manual upload used the same number or the run was retried under an old number. Cancel that run, start a fresh run, and let the new run number win. If you ever upload by hand from Xcode, pick a build number far above the run numbers.

### Export compliance

App Store Connect asks whether the app uses encryption. This app answers no in `App/Info.generated.plist` through `ITSAppUsesNonExemptEncryption: false`, which `project.yml` sets for you. If TestFlight still shows the question, open the build in App Store Connect, answer that the app uses no proprietary encryption, and save. [Export compliance](../launch/export-compliance.md) records why the answer is no for this stack. Recheck that answer if the app ever adds its own encryption.

### A secret is empty or wrong

The first step checks all four secrets and names the empty one. If the key fails to sign, re-encode the `.p8` file and set `ASC_KEY_P8_BASE64` again. Common causes are a wrapped or truncated paste and a key with a role below App Manager. Set the secret again rather than editing workflow files to carry values.
