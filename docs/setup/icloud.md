# iCloud sync

Sill can keep widgets, their versions, chats, unfinished chats and picked photos in the person's own iCloud Drive (#51, #99). There is no Sill account and nothing goes to our server.

**It is off until you do the steps below.** Without them Sill works as before, on one device. The code never asks iCloud for anything while `SillCloudSync` is missing from the app's Info.plist.

## What the owner does

1. In the Apple Developer portal, open Identifiers, then the app's App ID (`com.zeydev.sill`). Turn on iCloud with "Include CloudKit support", create one iCloud container and assign it. `iCloud.com.zeydev.sill` is only a suggestion. A container can never be deleted or renamed.
2. Do this for the app only. The widget and share extensions never open the folder.
3. Make a new provisioning profile for the app and replace the one the TestFlight workflow uses ([testflight.md](testflight.md)). The old profile stops matching as soon as the entitlement is added.
4. In `project.yml`, add to the **App** target's `entitlements: properties:` (with your container id):

   ```yaml
   com.apple.developer.icloud-container-identifiers: [iCloud.com.zeydev.sill]
   com.apple.developer.icloud-services: [CloudDocuments]
   com.apple.developer.ubiquity-container-identifiers: [iCloud.com.zeydev.sill]
   ```

5. In the same target's `info: properties:`, add `SillCloudSync: true`.
6. Before anyone outside the test group gets it, update the privacy policy with the text below and publish it, and check the App Store privacy answers.

Do steps 3 to 5 together. The entitlement without a matching profile fails to sign. The flag without the entitlement shows iCloud as off.

iPad needs nothing extra: XcodeGen builds the app for iPhone and iPad by default.

### Privacy policy text for when it is on

> **iCloud.** If you are signed in to iCloud and iCloud Drive is on for Sill, your widgets, chats and the photos in them are also saved in your own iCloud Drive, so your other devices can show them. We cannot see them. Permissions, keys that Sill recognises in web addresses, and what widgets read from Health, Calendar and other apps are not included. You can turn this off in iPhone Settings, under your name, iCloud.

## How it is stored

Hidden from the Files app, in the container, outside `Documents`:

```
SillLibrary/v1/libraries/<mark>.json              which part of a device's library belongs here
SillLibrary/v1/savedWidgets/<id>/<device>.json    a widget with its newest 50 versions
SillLibrary/v1/chatDrafts/<id>/<device>.json      an unfinished chat
SillLibrary/v1/assets/<id>.jpg                    a photo someone picked
```

A device writes only its own file per record, so iCloud never has two versions of one file to choose between. The record format and the rules are in the [DataKit README](../../Packages/DataKit/README.md#shared-folder).

Not synced: permissions, live values and their caches, previews, button state, build counts, the plan, and credentials in web addresses. A widget with a key in its address asks for it again on the other device. Sill recognises connected-app links, address parameters named like a secret (such as `key`, `token` or `password`) and `user:password@`. A key typed into a chat as plain text is part of the chat and does sync.

## Check on real devices

None of this can be tested without the container and two devices.

1. iPhone and iPad with one iCloud account. Start a chat on the iPhone and do not save. It shows up on the iPad with its messages, photo and size.
2. Send a change on the iPad. The iPhone shows it once, and only the iPad's build count went up.
3. Turn on airplane mode on both. Send a different change on each and type something unsent on each. Reconnect. Both devices show both changes and all unsent text; what does not fit is a second chat.
4. Save on one device while the other is offline with the chat open. Then delete a widget on one while editing it on the other. The edit stays.
5. Discard a chat on one device, then open Sill on a device that was offline for that. It stays gone.
6. Add a large photo and open the chat on the other device right away. A placeholder shows until it arrives.
7. Force quit during a build and during a sync. Nothing is doubled or lost.
8. Turn off iCloud Drive for Sill. Everything still works on the device. Turn it on again and it catches up.
9. Sign in to a second iCloud account. The first account's widgets are not shown and not in the second account's folder. Sign back in and they return. Do it once more with Sill left open and no internet: the first account's widgets disappear from Sill and the Home Screen right away. Repeat it with the paywall open on a widget, with Settings open, and right after tapping a paused widget while a sheet is open: every screen that shows the first account's widget closes, and none comes back.
10. Restore a backup to another device and open Sill, first offline and then online.
