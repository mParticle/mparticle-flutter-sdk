# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Add `MParticleGoRouterListener` to track GoRouter tab switches, `context.replace`, in-place path parameter changes, and returns to shell routes without adding a `go_router` dependency
- Add `MParticleNavigatorObserver` for automatic screen tracking and `Rokt.selectPlacements` route correlation across Dart, Android, iOS, and Web (no-op)

### Changed

- Require mParticle Android core SDK (`com.mparticle:android-core`) 6.3.0 (and bump `compileOnly` `android-rokt-kit` to 6.3.0 for keyed placements) and mParticle Apple SDK 9.11.0 via Swift Package Manager; CocoaPods stays at 9.7.6 with route reporting as a no-op

### Fixed

- Report this SDK's version to mParticle on Android instead of an empty string, so kits receive it

## [2.3.3] - 2026-12-16

### Fixed

- Require mParticle Apple SDK 9.9.0 and Android SDK 6.2.0

## [2.3.2] - 2026-12-16

### Fixed

- Migrate web plugin to js_interop for WASM
- Report the wrapper SDK version on Android
- Report the package version as the iOS wrapper SDK version

### Changed

- Bump com.mparticle:android-core in /android
- Bump the minor-and-patch group across 1 directory with 5 updates
- Remove Dependabot config from the private-source public mirrors
- Bump org.jetbrains.kotlin:kotlin-gradle-plugin in /android
- Bump com.mparticle:android-rokt-kit in /android
- Bump org.jetbrains.kotlin.android in /example/android
- Bump the minor-and-patch group across 2 directories with 2 updates
- Bump the minor-and-patch group across 2 directories with 4 updates
- Remove agent instruction files

## [2.3.1] - 2026-12-07

### Fixed

- Repair changelog and release comparison links ([#152](https://github.com/mParticle/mparticle-flutter-sdk/pull/152))
- Lower the iOS minimum deployment target to 15.0 ([#188](https://github.com/mParticle/mparticle-flutter-sdk/pull/188))

### Changed

- Fix the CocoaPods iOS setup and Android versions in the README ([#151](https://github.com/mParticle/mparticle-flutter-sdk/pull/151))
- Bump zizmorcore/zizmor-action from 0.7.1 to 0.8.0 ([#154](https://github.com/mParticle/mparticle-flutter-sdk/pull/154))
- Keep the CocoaPods iOS build from blocking merges and releases ([#155](https://github.com/mParticle/mparticle-flutter-sdk/pull/155))
- Use a GitHub App token for release PRs and tags ([#178](https://github.com/mParticle/mparticle-flutter-sdk/pull/178))
- Remove unused cupertino_icons from the example app ([#189](https://github.com/mParticle/mparticle-flutter-sdk/pull/189))
- Add a version bump script for releases
- Require an approval before publishing to pub.dev

## [2.3.0] - 2026-10-27

### Added

- iOS: log a warning at launch when the mParticle SDK is linked more than once, for example from both CocoaPods and Swift Package Manager.
- Document Swift Package Manager setup for iOS, including how to add kits, and add a CocoaPods to Swift Package Manager migration guide.

### Changed

- iOS: Rokt methods now return an error when the Rokt kit is not in the app, matching Android. Previously they reported success and did nothing.
- iOS: the CocoaPods spec reads the mParticle Apple SDK version from `Package.swift` (now `>= 9.3.1, < 10.0`), and the Swift package uses the same `mparticle-apple-sdk` package URL as the mParticle kits.
- The example app uses Swift Package Manager on iOS.

## [2.2.1] - 2026-09-15

### Fixed

- Fix Swift Package Manager builds failing with "contains mixed language source files" by making the iOS plugin Swift-only (remove the Objective-C registrar shim).

## [2.2.0] - 2026-07-27

### Added

- Add Swift Package Manager support for the iOS plugin (`ios/mparticle_flutter_sdk/Package.swift`).

### Changed

- Make `android-rokt-kit` a `compileOnly` plugin dependency and guard Android Rokt registration behind a runtime classpath check, matching the optional Rokt kit pattern used in react-native-mparticle.
- Bump iOS CocoaPods dependency from `mParticle-Apple-SDK ~> 9.2` to `~> 9.3`.
- Bump Android Gradle dependencies to `android-core:6.0.0` and `android-rokt-kit:6.0.0`.
- **BREAKING**: Android `minSdkVersion` raised from `16` to `23` (required by Rokt SDK 6.x transitive dependencies).
- Migrate Android Rokt bridge code to Android SDK 6.0 APIs (`com.mparticle.kits`, `com.rokt.roktsdk`, `MParticle.rokt`).
- Replace deprecated `UserAttributeListener` with `TypedUserAttributeListener` on Android.

### Removed

- Android Rokt layout padding callbacks (`onMarginChanged`) — removed upstream in Android SDK 6.0.

## [2.1.0] - 2026-05-19

### Added

- Add support for Apple SDK `MPNetworkOptions.customBaseURL` configuration in iOS initialization examples for CNAME routing.
- Add Android initialization examples for CNAME routing via `NetworkOptions.withNetworkOptions(...)`.

### Changed

- Bump iOS CocoaPods dependency from `mParticle-Apple-SDK ~> 9.1` to `~> 9.2`.
- Pin Android Gradle dependencies in plugin/example docs to `android-core:5.79.0` and `android-rokt-kit:5.79.0`.

## [2.0.0] - 2026-04-17

### Added

- Support for mParticle Apple SDK 9 and the shared `RoktContracts` event types (#68).
- iOS-only `Rokt.selectShoppableAds` Dart API. Android provides a no-op bridge; web is unsupported (#69).
- New Rokt events emitted on the `MPRoktEvents` `EventChannel`: `CartItemInstantPurchaseInitiated`, `CartItemInstantPurchaseFailure`, `InstantPurchaseDismissal`, `CartItemDevicePay`.

### Changed

- **BREAKING**: iOS minimum deployment target raised from `8.0` to `15.6`.
- **BREAKING**: iOS CocoaPods dependency replaced — `mParticle-Apple-SDK/mParticle ~> 8.5` → `mParticle-Apple-SDK ~> 9.0` (subspecs were removed in Apple SDK 9).

See [MIGRATING.md](./MIGRATING.md) for the full 1.x → 2.0 upgrade guide.

## [1.1.2] - 2026-04-02

- fix: Make identityRequest optional for identify, login, and logout (#61)
- fix: Improve pub.dev scores for license detection and static analysis (#63)
- chore: Add release workflows for automated pub.dev publishing (#62)
- chore: Remove semantic branch name and target branch checks (#65)

## [1.1.1] - 2025-11-21

- fix: SDKE-627 Return true immediately for isInitialized on iOS (#57)

## [1.1.0] - 2025-06-26

- feat: Add support for Rokt
  - feat: Add support for Rokt embedded layout in the Flutter SDK (#50)
  - feat: Passthrough SDK wrapper type to native SDKs (#51)
  - feat: Add RoktConfig support for selectPlacements in Flutter SDK (#52)
  - feat: Add support for Rokt event channel subscription (#53)
  - feat: Add Rokt purchaseFinalized method (#54)
  - refactor: Update selectPlacements parameter from placementId to identifier (#55)

## [1.0.6] - 2025-01-07

- fix: Resolve linting issues (#48)

## 1.0.5 - 2024-07-10

- fix: type 'Null' is not a subtype of type 'String' in getCurrentUser (#46)

## [1.0.4] - 2024-03-15

- chore: Update Android project to Android Gradle Plugin 8.2, update dependencies (#43)

## [1.0.3] - 2022-12-15

- fix: Update mparticle_flutter_sdk.podspec (#37)

## [1.0.2] - 2022-11-10

- fix: migrate from jcenter to mavenCentral, update misc files for Android 13, update Github Actions (#34)
- fix: Update license and static analysis issues (#36)

## [1.0.1] - 2022-07-12

- fix: resolve iOS mapping product attributes

## [1.0.0-beta.1] - 2021-10-20

- feat: Add support for Consent across iOS, Android, and Web
- BREAKING CHANGE: From 0.2.0-alpha.1 to 1.0.0-beta - Migrated public APIs from using positional parameters to named parameters to ensure more developer-friendly APIs. See README.md for new implementation.

## [0.2.0-alpha.1] - 2021-09-22

- feat: Add support for eCommerce across iOS, Android, and Web
- BREAKING CHANGE: From 0.1.0 to 0.2.0 - The API for custom events and screenviews has been modified to be more developer friendly. See README.md for new implementation.

## [0.1.0-alpha.2] - 2021-08-25

- docs: Update README.md

## [0.1.0-alpha.1] - 2021-08-25

- Initial commit for open sourcing mParticle Flutter SDK
  - Custom event and screen event logging
  - Identity API (identify, login, logout, and alias)
  - Github Actions - semantic PR title check; plugin building

[unreleased]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.3.3...HEAD
[2.3.3]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.3.2...v2.3.3
[2.3.2]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.3.1...v2.3.2
[2.3.1]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.3.0...v2.3.1
[2.3.0]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.2.1...v2.3.0
[2.2.1]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.2.0...v2.2.1
[2.2.0]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.1.0...v2.2.0
[2.1.0]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v2.0.0...v2.1.0
[2.0.0]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.1.2...v2.0.0
[1.1.2]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.1.1...v1.1.2
[1.1.1]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.1.0...v1.1.1
[1.1.0]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.0.6...v1.1.0
[1.0.6]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.0.4...v1.0.6
[1.0.4]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.0.3...v1.0.4
[1.0.3]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.0.2...v1.0.3
[1.0.2]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v1.0.0-beta.1...v1.0.1
[1.0.0-beta.1]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v0.2.0-alpha.1...v1.0.0-beta.1
[0.2.0-alpha.1]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v0.1.0-alpha.2...v0.2.0-alpha.1
[0.1.0-alpha.2]: https://github.com/mParticle/mparticle-flutter-sdk/compare/v0.1.0-alpha.1...v0.1.0-alpha.2
[0.1.0-alpha.1]: https://github.com/mParticle/mparticle-flutter-sdk/tree/v0.1.0-alpha.1
