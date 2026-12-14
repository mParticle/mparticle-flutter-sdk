<!-- markdownlint-disable MD024 -->

# Migration Guides

This document describes upgrade steps for breaking changes in the mParticle Flutter SDK. It only covers changes that require action on the Flutter side (`ios/Podfile`, Xcode project settings, Dart code, or the `MPRoktEvents` event channel).

For changes in the underlying native iOS SDK (database migration, deprecated `UIApplicationDelegate` methods, removed `AppDelegateProxy`, regional routing / ATS, Rokt event class renames at the Swift/Objective-C level, etc.), refer to the [mParticle Apple SDK 9 migration guide](https://github.com/mParticle/mparticle-apple-sdk/blob/main/MIGRATING.md#migrating-from-versions--900).

## Migrating to 2.4.0: minimum Dart 3.3 and Flutter 3.19

Starting in 2.4.0, to support Flutter web WebAssembly compilation with `dart:js_interop`, the plugin requires Dart `>=3.3.0 <4.0.0` and Flutter `>=3.19.0`. This package-wide constraint applies to every consumer of `mparticle_flutter_sdk`, including Android-only and iOS-only apps. Upgrade your project toolchain to Dart 3.3 and Flutter 3.19 or newer before updating to 2.4.0.

## iOS: moving from CocoaPods to Swift Package Manager

CocoaPods trunk becomes read-only on 2 December 2026, and Flutter uses Swift Package Manager by default from 3.44. The plugin supports both. With Swift Package Manager on, the plugin brings in the mParticle Apple SDK as a Swift package, so any mParticle or Rokt pod left in `ios/Podfile` links a second copy of the SDK. That app builds, but kits register with the wrong copy.

1. Use Flutter 3.44 or later, or Flutter 3.41 or later with `flutter config --enable-swift-package-manager`.
2. Remove every mParticle and Rokt pod from `ios/Podfile`, for example `mParticle-Apple-SDK`, `mParticle-Rokt`, `RoktPaymentExtension` and `RoktSDKPlus`.
   - If nothing else is left in the Podfile, run `pod deintegrate` in `ios/`, delete `Podfile` and `Podfile.lock`, and remove the `Pods-Runner` includes from `ios/Flutter/Debug.xcconfig` and `ios/Flutter/Release.xcconfig`.
   - Otherwise, run `pod install`.
3. Add the kits as Swift packages to the Runner target, as described in the iOS section of the [README](README.md#ios).
4. Run a Debug build once and check the console for `[mParticle] The mParticle SDK is loaded more than once`. If it appears, a pod still brings in the SDK.
5. Commit the Xcode project change and `ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved`.

To stay on CocoaPods for now, turn Swift Package Manager off for your app by adding `enable-swift-package-manager: false` under `flutter: config:` in your app's `pubspec.yaml`. Flutter plans to remove this option in a future release.

## Migrating from versions < 2.0.0

Version 2.0.0 wraps the mParticle Apple SDK 9 on iOS. No Dart source changes are required for existing `selectPlacements`, `purchaseFinalized`, or `MPRoktEvents` integrations, but the iOS build configuration must be updated.

### iOS deployment target raised to 15.6

> Later versions lower the iOS minimum back to 15.0, so these steps apply only to versions 2.0.0 through 2.3.0.

The plugin now requires iOS 15.6+. Update the following in your app:

- `ios/Podfile`:

  ```ruby
  platform :ios, '15.6'
  ```

- `ios/Flutter/AppFrameworkInfo.plist` — set `MinimumOSVersion` to `15.6`.
- In Xcode, raise the Runner target's **iOS Deployment Target** to `15.6`.

After updating, run:

```sh
cd ios
pod deintegrate
pod install
cd ..
```

### Updated CocoaPods dependencies

The plugin now depends on mParticle Apple SDK 9. In SDK 9 the podspec was restructured and subspecs are gone, so the `/mParticle` suffix is no longer valid:

| Before (1.x)                           | After (2.0.0)                |
| -------------------------------------- | ---------------------------- |
| `mParticle-Apple-SDK/mParticle ~> 8.5` | `mParticle-Apple-SDK ~> 9.0` |

If your app's `Podfile` pins a subspec (for example `pod 'mParticle-Apple-SDK/mParticle', ...`), update it to the new form above.

### Rokt event channel — new event types

Consumers of the `EventChannel('MPRoktEvents')` stream will receive four additional `event` values. The string values for **previously existing** event types are unchanged (`FirstPositiveEngagement`, `OfferEngagement`, `PlacementReady`, `PlacementClosed`, `PlacementCompleted`, `PlacementFailure`, `PlacementInteractive`, `PositiveEngagement`, `OpenUrl`, `CartItemInstantPurchase`, `InitComplete`), so existing listeners continue to work.

New event types and their payload keys:

| `event`                            | Additional keys                                  |
| ---------------------------------- | ------------------------------------------------ |
| `CartItemInstantPurchaseInitiated` | `cartItemId`, `catalogItemId`                    |
| `CartItemInstantPurchaseFailure`   | `cartItemId`, `catalogItemId`, `error`           |
| `InstantPurchaseDismissal`         | —                                                |
| `CartItemDevicePay`                | `cartItemId`, `catalogItemId`, `paymentProvider` |

Any `switch (event['event'])` that did not have a `default` branch should be extended to handle (or explicitly ignore) the new types. Example:

```dart
roktEventChannel.receiveBroadcastStream().listen((dynamic event) {
  final Map<String, dynamic> payload = Map<String, dynamic>.from(event);
  switch (payload['event']) {
    case 'PlacementReady':
      // ...
      break;
    case 'CartItemInstantPurchase':
      // ...
      break;
    case 'CartItemInstantPurchaseInitiated':
    case 'CartItemInstantPurchaseFailure':
    case 'InstantPurchaseDismissal':
    case 'CartItemDevicePay':
      // New in 2.0.0 — handle or ignore as needed.
      break;
    default:
      break;
  }
});
```

### New Rokt API: `selectShoppableAds` (iOS only)

```dart
await MparticleFlutterSdk.getInstance().then((mp) => mp?.rokt.selectShoppableAds(
      identifier: 'shoppable-ads-placement',
      attributes: {'email': 'user@example.com'},
    ));
```

- **iOS**: proxies to `MParticle.sharedInstance().rokt.selectShoppableAds(...)`.
- **Android**: the method is exposed for API parity but is a no-op (logs a warning).
- **Web**: not implemented — calls will throw `MissingPluginException`.

Rokt event delivery now uses explicit subscription by identifier through `Rokt.events(...)`. Call `events(identifier, ...)` before `selectPlacements(...)` or `selectShoppableAds(...)` for that identifier.

The Rokt payment extension (for example `RoktPaymentExtension`) is **not** proxied through Dart. Integrators must add the pod and register it directly from native Swift/Objective-C in the host app (for example `ios/Runner/AppDelegate.swift`), after `MParticle.sharedInstance().start(with:)`.

## Migrating Android apps to mParticle Android SDK 6.0.0

The Dart API is unchanged. Existing calls to `Rokt.selectPlacements`, `Rokt.events`, and `Rokt.purchaseFinalized` continue to use the same Flutter signatures and event channel names.

### Android dependencies

Android apps must include matching 6.x mParticle artifacts:

```gradle
implementation "com.mparticle:android-core:6.0.0"
implementation "com.mparticle:android-rokt-kit:6.0.0"
```

`RoktEmbeddedView` and other Rokt bridge types moved out of `android-core` in SDK 6.0. They now live in `android-rokt-kit` under `com.mparticle.kits`. Apps that only add `android-core` will compile for non-Rokt usage, but Rokt method channel calls and `RoktLayout` platform views require `android-rokt-kit` on the app classpath.

The Flutter plugin uses `compileOnly` for `android-rokt-kit` and registers Rokt platform views only when `com.mparticle.kits.RoktEmbeddedView` is present at runtime.

Apps that include `android-rokt-kit` `6.0.0` should build with `compileSdk` 35+ and Android Gradle Plugin 8.6+.

### Android Rokt API changes handled by the plugin

| SDK 5.x | SDK 6.0 |
| --- | --- |
| `com.mparticle.rokt.RoktEmbeddedView` | `com.mparticle.kits.RoktEmbeddedView` |
| `MParticle.getInstance()?.Rokt()` | `MParticle.getInstance()?.rokt` |
| `com.mparticle.rokt.RoktConfig` | `com.rokt.roktsdk.RoktConfig` |
| `com.mparticle.RoktEvent` | `com.rokt.roktsdk.RoktEvent` |
| `UserAttributeListener` | `TypedUserAttributeListener` |

`selectShoppableAds` remains a no-op on Android in this release.
