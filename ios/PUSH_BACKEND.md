# The iOS push contract

Android receives pushes through Firebase. The iOS app uses APNs directly, with no Firebase, so the
API sends to Apple itself. This is what the app and the API expect from each other.

## 1. Registration: `PUT profile/push-token`

iOS sends the same body as Android, plus two fields:

| Field | iOS value |
|---|---|
| `installationId` | stable lowercase UUID per install (kept across launches, reset on reinstall) |
| `platform` | `"ios"` |
| `language` | bare language code, e.g. `pt` |
| `token` | the APNs device token, lowercase hex, at most 512 characters |
| `apnsEnvironment` | `development` or `production` |

- The API upserts by `installationId` and binds it to the signed-in user and session, as for Android.
- Tokens rotate: a new `token` replaces the installation's previous one, and any other installation
  with the same `token` is removed.
- Without a `token`, the previous one and its environment are kept. An installation that never sent
  one gets no pushes.
- `apnsEnvironment` belongs to `token`: ignored without one, `production` when left out with one.
- A malformed `token` or an unknown `apnsEnvironment` is a `400`, and nothing is saved.

## 2. Sending

- APNs over HTTP/2 with token auth: an APNs key (`.p8`) from the Apple Developer account, its key ID and
  the team ID.
- Topic `gg.hydralauncher.mobile`, push type `alert`, priority 10. Chat messages expire after 1 hour,
  the rest after 24 hours.
- Host `api.sandbox.push.apple.com` when `apnsEnvironment` is `development`, else `api.push.apple.com`.
- On any `410` or a `BadDeviceToken`, the API removes the installation, unless it registered again
  after Apple stopped accepting the token. It gets no pushes until the app registers again.

## 3. Payload

The API sends **alert** pushes. iOS shows the notification without running the app, so the API writes
the final text, in the installation's language:

| `kind` | `aps.alert.title` | `aps.alert.body` |
|---|---|---|
| `chat_message` | the sender's display name | the message, up to 500 characters, else "Sent you a message" / "Sent an image" |
| `official_message` | "Message from Hydra" for a personal message, "Hydra" for an announcement | the first 200 characters, else "You have a new message from Hydra" |
| `notification` | the localized notification title, else "Hydra" | the localized notification text, else "New notification" |

A chat message with text and images has both in the body: the text, then "Sent an image" on its own line.

| `kind` | `apns-collapse-id` | `aps.thread-id` |
|---|---|---|
| `chat_message` | `chat:<senderId>:<seq>` | `chat:<senderId>` |
| `official_message` | `official:<messageId>` | `official:<messageId>` |
| `notification` | `notification:<id>` | `notification:<id>` |

- Every chat message stays its own notification, and iOS stacks them by friend. Opening the friend's
  chat removes them all: the app finds them by `kind` and `senderId`.
- A collapse ID over Apple's 64 bytes is sent as its SHA-256 in hex.
- `aps.sound` is `default` and `aps.mutable-content` is `1`. No badge.
- Data keys go at the top level next to `aps`, with the same names and string values as the FCM data.
  `kind` takes the FCM values exactly: the app opens nothing for any other kind.

| `kind` | Always | When there is one |
|---|---|---|
| all | `kind`, `recipientId`, `createdAt` | `title`, `body` |
| `chat_message` | `senderId`, `senderDisplayName`, `seq`, `hasAttachments` | `messageText`, `attachmentCount`, `senderProfileImageUrl` |
| `official_message` | `messageId` | |
| `notification` | `notificationId`, `type`, `variables` (JSON text) | `url`, `pictureUrl`, `friendRequestId` |

- In a chat message, the `body` key is always the "Sent you a message" / "Sent an image" text, even when
  the alert shows the message.
- Apple takes 4,096 bytes. Over that, the API leaves out `messageText`, `title`, `body`,
  `senderProfileImageUrl`, `pictureUrl`, `url` and `variables`, in that order and only as far as needed,
  then shortens the alert.
- Always send `recipientId`. The app opens nothing for a push without one, as Android never shows one.

Example:

```json
{
  "aps": {
    "alert": { "title": "Ana", "body": "gg" },
    "sound": "default",
    "mutable-content": 1,
    "thread-id": "chat:k3j2h1g0"
  },
  "kind": "chat_message",
  "recipientId": "a1b2c3d4",
  "senderId": "k3j2h1g0",
  "senderDisplayName": "Ana",
  "seq": "42",
  "hasAttachments": "false",
  "attachmentCount": "0",
  "messageText": "gg",
  "title": "Ana",
  "body": "Sent you a message",
  "createdAt": "2026-12-22T19:00:00.000Z"
}
```

The app checks `recipientId` when the notification is tapped and ignores pushes meant for another account.
