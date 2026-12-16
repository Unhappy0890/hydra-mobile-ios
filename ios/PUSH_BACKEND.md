# What the backend needs for iOS push

Android receives pushes through Firebase. The iOS app uses APNs directly, with no Firebase, so the
API has to learn to send to Apple. Nothing changes for Android.

## 1. Registration: `PUT profile/push-token`

iOS sends the same body as Android, plus two fields:

| Field | iOS value |
|---|---|
| `installationId` | stable lowercase UUID per install (kept across launches, reset on reinstall) |
| `platform` | `"ios"` |
| `language` | bare language code, e.g. `pt` |
| `token` | **new**: the APNs device token, lowercase hex |
| `apnsEnvironment` | **new**: `development` or `production` |

Upsert by `installationId` and bind it to the signed-in user, as for Android. Treat a new token for
the same `installationId` as a replacement. Tokens rotate.

## 2. Sending

- APNs over HTTP/2 with token auth: an APNs key (`.p8`) from the Apple Developer account, its key ID and
  the team ID.
- Topic `gg.hydralauncher.mobile`.
- Host `api.sandbox.push.apple.com` when `apnsEnvironment` is `development`, else `api.push.apple.com`.
- On `410 Unregistered` or `400 BadDeviceToken`, drop the token.

## 3. Payload

Send **alert** pushes. iOS shows the notification without running the app, so the server writes the
final text. Use Android's fallbacks:

| `kind` | `aps.alert.title` | `aps.alert.body` |
|---|---|---|
| `chat_message` | title, else the sender's display name | body, else "Sent you a message" / "Sent you an image" |
| `official_message` | title, else "Hydra" | body, else preview, else "You have a new message from Hydra" |
| `notification` | the localized notification title | the localized notification text |

- `apns-collapse-id`: Android's notification tag (`chat:<senderId>`, `notification:<id>`,
  `official:<messageId>`).
- `aps.thread-id`: the same value, so iOS groups them.
- No badge.
- Data keys go at the top level next to `aps`, with the same names as the FCM data: `kind`,
  `recipientId`, `notificationId`, `type`, `variables`, `url`, `pictureUrl`, `senderId`,
  `senderDisplayName`, `hasAttachments`, `messageId`, `title`, `body`, `preview`. Values may be strings,
  numbers, booleans or JSON objects. `kind` takes the FCM values exactly (`chat_message`,
  `official_message`, `notification`): the app opens nothing for any other kind.
- Always send `recipientId`. The app opens nothing for a push without one, as Android never shows one.

Example:

```json
{
  "aps": { "alert": { "title": "Ana", "body": "gg" }, "sound": "default", "thread-id": "chat:k3j2h1g0" },
  "kind": "chat_message",
  "recipientId": "a1b2c3d4",
  "senderId": "k3j2h1g0",
  "senderDisplayName": "Ana",
  "hasAttachments": false
}
```

The app checks `recipientId` when the notification is tapped and ignores pushes meant for another account.
