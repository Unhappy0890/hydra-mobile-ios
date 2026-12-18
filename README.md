# Hydra Mobile

Native Android companion for [Hydra Launcher](https://github.com/hydralauncher/hydra): library, catalogue, profiles and friends. Kotlin + Jetpack Compose, Material 3 chrome dressed in Hydra's desktop design tokens.

> MVP status: everything comes from the official Hydra API. Signed in, your library, friends, profile and settings are your real account's; signed out, the app browses anonymously and account areas and actions ask you to sign in. There is no mock data; features the API can't back yet (reporting, profile editing, notifications) aren't in the app.

## Data sources

| Area | Source |
| --- | --- |
| Featured game, Hot now / Top of the week / Games to beat, search, similar games | Hydra API `/catalogue/*` |
| Game page: artwork, stats, HowLongToBeat, achievements, reviews | Hydra API `/games/{shop}/{objectId}/*` |
| Game page: description, developer, release date, screenshots, trailers | Steam store `appdetails` (same as desktop) |
| Profiles (yours and others'), stats, recent games, reviews, souvenirs | Hydra API `/users/{id}/*`, with your session when signed in, so friends-only profiles open for friends |
| Sign-in / sign-up | Hydra's hosted page (`auth.hydralauncher.gg`) in a web view, like the desktop's auth window. Its `hydralauncher://auth?payload=…` redirect is caught. Tokens are sealed with an Android Keystore key (`core/data/auth`), refreshed through `/auth/refresh` before they expire, and revoked with `/auth/logout` on sign-out, the same contract as desktop |
| Your account, library, collections, favourites | `/profile/me`, `/profile/games` (steam + epic, then launchbox in its own call, as desktop does), `/profile/games/collections` |
| Friends, requests, blocking | `/profile/friends`, `/profile/friend-requests`, `/users/{id}/block`. Your friend code is your user id, which is case-sensitive |
| Settings | Profile visibility via `PATCH /profile`; Hydra Cloud status from `/profile/me` |
| Posting reviews | `POST /games/{shop}/{objectId}/reviews` (1–5 stars) |
| Review threads: replies, voting, replying, deleting your replies | `/games/{shop}/{objectId}/reviews/{id}/answers` (oldest first, 20 a page), `PUT …/{id}/upvote` and `…/downvote` on reviews and replies, `POST …/answers`, `DELETE …/answers/{answerId}`. Replying needs an hour of playtime, as on desktop |
| Review languages | Reviews and replies written in another language show the API's machine translation for the device language, with desktop's "Show original (translated from …)" toggle. Base languages are compared, so pt-BR reads pt reviews as written; your own always read as written |
| App languages | English, Brazilian Portuguese, Russian and Spanish, following the device or Android's per-app language setting. A new string goes in `values` and in `values-pt-rBR`, `values-ru` and `values-es`; `:<module>:lintDebug` reports the ones left out |
| Onboarding covers | Hydra API `/catalogue/hot`, plus `/catalogue/search` for the classics |
| Your achievement unlocks | `/users/{your id}/games/achievements` (without Hydra Cloud the API only reports the current session's unlocks) |
| Recent searches | On the device (`hydra_search` preferences) |

Signed out, reads follow the desktop's logged-out behaviour: FRIENDS-only profiles look private. Achievement rarity isn't public, so the app shows Hydra achievement points instead. Test fixtures in `core/*/src/test/resources` are anonymised captures of real responses, except `answers.json`, which follows the API's reply format with the ids of `reviews.json`.

## Build

Requirements: JDK 17+ (Android Studio's bundled JBR works), Android SDK with platform 37.

```sh
./gradlew :app:assembleDebug          # APK in app/build/outputs/apk/debug
./gradlew :core:data:testDebugUnitTest
```

Locally, `./gradlew :app:assembleRelease` signs with the debug key unless `SIGNING_STORE_FILE`, `SIGNING_STORE_PASSWORD` and `SIGNING_KEY_ALIAS` point at the release keystore.

Builds use the production API (`hydra-api-us-east-1.losbroxas.org`) and sign-in page (`auth.hydralauncher.gg`). Add `-Phydra.env=staging` to build against staging (`api-staging.hydralauncher.gg`, `auth-staging.hydralauncher.gg`). Accounts and sessions don't carry over between the two.

A staging build is a separate app: its ID is `gg.hydralauncher.mobile.staging` and it's called "Hydra Staging", so it installs next to the normal one. Push and Crashlytics need `app/google-services.json` (gitignored) from the matching Firebase project: the main one, or `hydra-launcher-staging` for staging. A file from the wrong project fails the build with "No matching client found". Without the file the app builds, but has no push.

## QA builds

`.github/workflows/release-apk.yml` runs on every push to any branch, on fork pull requests and on demand from the Actions tab. It runs the unit tests, then builds a minified release APK signed with the release key and uploads two artifacts, kept for 7 days:

- `hydra-mobile-<versionName>.apk`, uploaded unzipped so it installs straight from the phone
- `hydra-mobile-<versionName>-mapping`, the R8 mapping for deobfuscating crash stack traces

Only main builds the real app. Every other branch, and every fork PR, builds the staging app:

| | main | any other branch, fork PR |
| --- | --- | --- |
| App | Hydra, `gg.hydralauncher.mobile` | Hydra Staging, `gg.hydralauncher.mobile.staging` |
| API and sign-in | production | staging |
| Firebase config | `GOOGLE_SERVICES_JSON_BASE64` | `STAGING_GOOGLE_SERVICES_JSON_BASE64`, or a placeholder without push on fork PRs |

The version lives in `VERSION`, and every build's name starts with it:

| Build | `versionName` | `versionCode` |
| --- | --- | --- |
| release from main | `0.1.9` | workflow run number |
| main between releases, any other branch, fork PR | `0.1.9-<branch>-<sha>` | workflow run number |
| local | `0.1.9-local` | `1` |

Settings > App > About Hydra shows the version and the build, and Crashlytics reads both from the installed app.

## Releases

To release, change `VERSION` in a PR: `0.1.8` to `0.1.9`, then `0.2.0`. When it reaches main, CI uploads that build to the Google Play internal testing track and tags the commit `v0.1.9`. While the version in `VERSION` already has a tag, merges to main only build an APK. If a release fails or is cancelled before the upload, there is no tag, so the next merge to main releases it. A version lower than the latest release fails the build on main.

If a merge lands while a release is still uploading, its APK is also named like a release (`hydra-mobile-0.1.9.apk`), but it isn't uploaded or tagged. The tag shows which commit was released.

Every build shares one signing key, so a newer build installs over an older one of the same app without losing data. Fork PRs can't read secrets: their APK is signed with a throwaway debug key and suffixed `-debug-signed`, and it only installs after uninstalling Hydra Staging.

The keystore (PKCS12, alias `hydra-mobile`) lives in the `production` Pulumi stack of `hydra-api/infra` as `hydra:androidReleaseKeystoreBase64` and `hydra:androidReleaseKeystorePassword`. Pulumi writes the `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` and `ANDROID_KEY_ALIAS` repository secrets. Never regenerate it: a new key breaks upgrades for every installed build, and once the app is on Google Play it becomes the upload key.

## TestFlight

`.github/workflows/release-testflight.yml` uploads the iOS app to TestFlight on every push to main that touches `ios/`, `VERSION` or the workflow, and on demand from the Actions tab (main only). Unlike Play, it doesn't wait for `VERSION` to change. It runs the HydraKit tests first; the feature package tests and UI tests need a simulator and aren't part of it.

Builds use the production API. The version is `VERSION` and the build number is `<workflow run>.<attempt>`. dSYMs are kept as an artifact for 90 days.

Apple holds the distribution certificate (cloud signing), so there is no certificate or profile to store or renew. CI only needs an App Store Connect API key: a team key from Users and Access > Integrations, with the Admin role (lower roles can upload, but cloud signing refuses them). It lives in the `production` Pulumi stack of `hydra-api/infra`, and Pulumi writes the repository secrets:

| Stack config | Repository secret | Value |
| --- | --- | --- |
| `hydra:appStoreConnectKeyId` | `APP_STORE_CONNECT_KEY_ID` | the key's ID |
| `hydra:appStoreConnectIssuerId` | `APP_STORE_CONNECT_ISSUER_ID` | the issuer ID above the list of keys |
| `hydra:appStoreConnectApiKeyBase64` | `APP_STORE_CONNECT_API_KEY_BASE64` | the `.p8` file, base64-encoded |

## Stack

| Concern | Choice |
| --- | --- |
| UI | Jetpack Compose, Material 3 (BOM 2026.09.00) |
| Architecture | Single activity, MVVM with unidirectional data flow (`StateFlow` UI state per screen) |
| DI | Hilt |
| Navigation | Navigation Compose with type-safe `@Serializable` routes, multi-back-stack bottom navigation |
| Images | Coil 3 (OkHttp) |
| Artwork accent | AndroidX Palette, contrast-checked against WCAG 4.5:1 |
| Build | AGP 9.4 (built-in Kotlin), Kotlin 2.4, KSP, version catalog |

## Modules

```
app                    Activity, theme host, NavHost, bottom navigation bar
core/model             Pure Kotlin domain models
core/network           Retrofit clients for the Hydra API and Steam store, DTOs
core/data              Repositories, session, mappers, LoadState, Hilt bindings
core/designsystem      Hydra tokens, typography (Noto Sans), icons, reusable components
core/ui                Model-aware UI (avatars, game cards, review/souvenir cards, formatters)
feature/onboarding     First entrance: animated splash, three swipeable steps, web-view sign-in
feature/home           Home: featured game, recently played, friends playing, catalogue
feature/search         Full-screen catalogue search with recent searches
feature/library        Library grid/list, filters, sort, collections, game actions sheet
feature/friends        Requests + collapsible online/offline lists, add friend, friend actions
feature/settings       Account, Hydra Cloud, profile visibility, app info, sign in/out
feature/profile        Own and visited profiles: library, reviews, souvenirs
feature/game           Game page (media carousel, stats, HowLongToBeat, previews) plus the All achievements and All reviews pages
```

Feature modules depend on `core/*` only, never on each other. Each exposes its route and a `NavGraphBuilder` extension from its `navigation` package; `app` wires them together. Onboarding is the exception: it sits outside the NavHost, and `app` shows `OnboardingRoute` instead of the tabs until the onboarding flag is set. To see it again, clear the app's data.

## Design system

Hydra's desktop tokens (`src/renderer/src/scss/globals.scss`) map onto Material 3 colour roles in `core/designsystem/theme`. Hydra-owned components (buttons, chips, search field, game card, tags) follow the desktop look. Android-only chrome keeps Material 3 structure, tinted with Hydra colours: navigation bar, top app bar, bottom sheets, dialogs, switches, snackbars and FAB.

Details worth knowing:

- Avatars are square with 4dp corners, like desktop. Presence uses the desktop status orb (`#1C9749` online, `#6D6D6D` offline).
- Hydra Cloud subscribers get an animated sweep-gradient ring around identity avatars. It turns static when system animations are off.
- Icons are Lucide-style strokes built from SVG path strings (`HydraIcons`).
- The app icon has five color variants, each an `activity-alias` of `HydraActivity` in `app/src/main/AndroidManifest.xml`. Keep the `.MainActivity` alias name: icons already on people's home screens point to it. The choice is saved at once and the launcher entry changes when the app is left, because Android closes an app whose entry is disabled. The two Cloud colors are for Hydra Cloud members: the icon goes back to Default on sign-out, or once the server says the membership is over.

## Account data

`core/data/di/DataModule.kt` binds each repository interface to its network implementation. `HydraApi` requests carry the session's Bearer token (`HydraAuthInterceptor`). The account repositories reload when the session starts and empty when it ends. Edits show at once and roll back if the API refuses them.
