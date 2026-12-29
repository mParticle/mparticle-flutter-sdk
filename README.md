# mparticle_flutter_sdk

Flutter allows developers to use a single code base to deploy to multiple platforms.  Now, with the mParticle Flutter Plugin, you can leverage a single API to deploy your data to hundreds of integrations from your iOS, Android, and Web apps.

See the table below to see what features are currently supported

### Supported Features
| Method | Android | iOS | Web | Notes |
|---|---|---|---| --- |
| Custom Events | X | X | X |  |
| Page Views | X | X | X |  |
| Identity | X | X | X |  |
| eCommerce | X | X | X |  |
| Consent | X | X | X |  |

## Installation

1. Add the Flutter SDK as a dependency to your Flutter application:

```bash
flutter pub add mparticle_flutter_sdk
```

Specifying this dependency adds a line like the following to your package's `pubspec.yaml`:

```bash
dependencies:
    mparticle_flutter_sdk: ^2.3.0
```

2.  Import the package into your Dart code:

```bash
import 'package:mparticle_flutter_sdk/mparticle_flutter_sdk.dart'
```

Now that you have the mParticle Dart plugin, install mParticle on your native/web platforms.  Be sure to include an API Key and Secret where required or you will see errors in your logs when launching your app.

### <a name="Android"></a>Android

To install mParticle on an Android platform:

1. Add the following dependencies to your app's `build.gradle`:

```groovy
dependencies {
    implementation 'com.mparticle:android-core:6.3.0'

    // Required if you use Rokt APIs or RoktLayout from Flutter.
    // RoktEmbeddedView and related types live in android-rokt-kit, not android-core.
    implementation 'com.mparticle:android-rokt-kit:6.3.0'

    // Required for gathering Android Advertising ID (see below)
    implementation 'com.google.android.gms:play-services-ads-identifier:16.0.0'

    // Recommended to query the Google Play install referrer
    implementation 'com.android.installreferrer:installreferrer:1.0'
}
```

> **Note:** The Flutter plugin compiles against `android-rokt-kit` but does not force it as a transitive dependency. Apps that use Rokt must add `android-rokt-kit` explicitly, matching the version of `android-core`. Without it, non-Rokt mParticle APIs continue to work, but Rokt method channel calls return an error.

> **Embedded Rokt offers on Android:** `RoktLayout` requires your Android host `Activity` to extend `FlutterFragmentActivity` (or another `ComponentActivity`, such as `FragmentActivity` or a Compose add-to-app host), because embedded Rokt views need the lifecycle, saved-state, and view-model owners that `ComponentActivity` provides. In any other `Activity` (such as the default `FlutterActivity`), the plugin logs an error and skips the embedded offer instead of crashing.

```kotlin
import io.flutter.embedding.android.FlutterFragmentActivity

class MainActivity : FlutterFragmentActivity()
```

2. Grab your mParticle key and secret from [your workspace's dashboard](https://app.mparticle.com/setup/inputs/apps) and construct an `MParticleOptions` object.

3. Call `start` from the `onCreate` method of your app's `Application` class. It's crucial that the SDK be started here for proper session management. If you don't already have an `Application` class, create it and then specify its fully-qualified name in the `<application>` tag of your app's `AndroidManifest.xml`.

```java
package com.example.myapp;

import android.app.Application;
import com.mparticle.MParticle;
import com.mparticle.MParticleOptions;

public class MyApplication extends Application {
    @Override
    public void onCreate() {
        super.onCreate();
        MParticleOptions options = MParticleOptions.builder(this)
            .credentials("REPLACE ME WITH KEY","REPLACE ME WITH SECRET")
            .setLogLevel(MParticle.LogLevel.VERBOSE)
            .identify(identifyRequest)
            .identifyTask(
                new BaseIdentityTask()
                        .addFailureListener(this)
                        .addSuccessListener(this)
                    )
            .attributionListener(this)
            .build();

        MParticle.start(options);
    }
}
```

```kotlin
import com.mparticle.MParticle
import com.mparticle.MParticleOptions

class ExampleApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        val options = MParticleOptions.builder(this)
            .credentials("REPLACE ME WITH KEY", "REPLACE ME WITH SECRET")
            .build()
        MParticle.start(options)
    }
}
```

Optional: if your team uses a custom CNAME endpoint, configure `NetworkOptions` separately (when certificate pinning is enabled, which is the default, also supply certificates for the CNAME domain via `DomainMapping` or configure pinning accordingly):

```java
import com.mparticle.networking.DomainMapping;
import com.mparticle.networking.NetworkOptions;

MParticleOptions options = MParticleOptions.builder(this)
    .credentials("REPLACE ME WITH KEY", "REPLACE ME WITH SECRET")
    .networkOptions(
        NetworkOptions.builder()
            .setCustomBaseURL("https://rkt.example.com")
            // Supply your CNAME host's certificate when pinning is enabled (default).
            // Certificates from all DomainMapping entries join the shared pinned keystore.
            // Use .setPinningDisabledInDevelopment(true) only for dev; it keeps pinning on in production.
            .addDomainMapping(
                DomainMapping.configMapping("rkt.example.com")
                    .addCertificate("REPLACE_ME_ALIAS", "REPLACE_ME_PEM_CERT")
                    .build()
            )
            .build()
    )
    .build();
```

```kotlin
import com.mparticle.networking.DomainMapping
import com.mparticle.networking.NetworkOptions

val options = MParticleOptions.builder(this)
    .credentials("REPLACE ME WITH KEY", "REPLACE ME WITH SECRET")
    .networkOptions(
        NetworkOptions.builder()
            .setCustomBaseURL("https://rkt.example.com")
            // Supply your CNAME host's certificate when pinning is enabled (default).
            // Certificates from all DomainMapping entries join the shared pinned keystore.
            // Use .setPinningDisabledInDevelopment(true) only for dev; it keeps pinning on in production.
            .addDomainMapping(
                DomainMapping.configMapping("rkt.example.com")
                    .addCertificate("REPLACE_ME_ALIAS", "REPLACE_ME_PEM_CERT")
                    .build()
            )
            .build()
    )
    .build()
```

> **Warning:** Don't log events in your `Application.onCreate()`. Android may instantiate your `Application` class for a lot of reasons, in the background, while the user isn't even using their device. 
For more help, see [the Android set up docs](https://docs.mparticle.com/developers/sdk/android/getting-started/#create-an-input).

### <a name="iOS"></a>iOS

Configuring iOS:

To install mParticle on an iOS platform:


1. Copy your mParticle key and secret** from [your app's dashboard][1].

[1]: https://app.mparticle.com/apps

2. Install the native SDKs. The plugin brings in the mParticle Apple SDK: 9.11.0 or later with Swift Package Manager, 9.7.6 or later with CocoaPods. Add the kits your app uses, such as the Rokt kit for Rokt APIs and `RoktLayout`, with the dependency manager Flutter uses for your app.

#### Swift Package Manager

Flutter uses Swift Package Manager by default from 3.44, and you can turn it on from 3.41. The plugin's Swift package brings in the mParticle Apple SDK, so don't add any mParticle or Rokt pods to `ios/Podfile`.

Add each kit to the Runner target in Xcode: open `ios/Runner.xcworkspace`, choose **File > Add Package Dependencies…**, enter the package URL, and add the product to the **Runner** target.

| Kit | Package URL | Product |
| --- | --- | --- |
| Rokt (required for Rokt APIs and `RoktLayout`) | `https://github.com/mparticle-integrations/mp-apple-integration-rokt` | `mParticle-Rokt` |
| Rokt payment extension (shoppable ads payments) | `https://github.com/ROKT/rokt-payment-extension-ios` | `RoktPaymentExtension` |

Use kit version 9.11.0 or a later 9.x. Other kits are listed in the [mParticle Apple SDK README](https://github.com/mParticle/mparticle-apple-sdk#currently-supported-kits); use the Swift package of their 9.x version. If you use `RoktSDKPlus`, it already includes the Rokt kit and the payment extension, so don't add those separately. Commit the Xcode project change and `ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved`.

> **Warning:** Get each mParticle and Rokt SDK from only one dependency manager. If a pod and a Swift package both bring in the SDK, the app still builds, but it contains two copies and kits register with the wrong one. The plugin logs `[mParticle] The mParticle SDK is loaded more than once` at launch when this happens. See [Moving iOS from CocoaPods to Swift Package Manager](MIGRATING.md#ios-moving-from-cocoapods-to-swift-package-manager).

Flutter versions before 3.41 can't build the plugin with Swift Package Manager. Keep it turned off there and use CocoaPods.

#### CocoaPods (deprecated)

CocoaPods trunk became read-only on 2 December 2026, so CocoaPods has the mParticle Apple SDK up to 9.7.6. Later versions, including the latest security fixes, are only available with Swift Package Manager. If Swift Package Manager is turned off for your app, add the kits to `ios/Podfile`. A Podfile can have only one `post_install` block, so replace the one Flutter generated with this one:

```ruby
platform :ios, '15.0'

target 'Runner' do
  use_frameworks!

  # Required for Rokt APIs and RoktLayout.
  pod 'mParticle-Rokt', '>= 9.7.6', '< 10.0'

  flutter_install_all_ios_pods File.dirname(File.realpath(__FILE__))
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    flutter_additional_ios_build_settings(target)
  end
end
```

Then run `pod install`.

#### Troubleshooting

- `Rokt is unavailable. Add the mParticle Rokt kit (mParticle-Rokt) to your iOS app.`: the Rokt kit isn't linked into the app. Add it as shown above.
- `[mParticle] The mParticle SDK is loaded more than once`: the SDK comes from both CocoaPods and Swift Package Manager. Remove the mParticle and Rokt pods from `ios/Podfile`.
- `Compiling for iOS 15.0, but module 'RoktContracts' has a minimum deployment target of iOS 15.6` with CocoaPods: the Podfile's `platform` is higher than the pod's own target, so set `platform :ios, '15.0'`, or the lowest iOS version your app supports, as shown above.
- Package resolution fails, for example `no versions of '…' match the requirement`, or the build uses an old minimum iOS version: run `flutter clean`, then in Xcode choose **File > Packages > Reset Package Caches**.

The mParticle SDK is initialized by calling the `startWithOptions` method within the `application:didFinishLaunchingWithOptions:` delegate call. Preferably the location of the initialization method call should be one of the last statements in the `application:didFinishLaunchingWithOptions:`. The `startWithOptions` method requires an options argument containing your key and secret and an initial Identity request.

> Note that you must initialize the SDK in the `application:didFinishLaunchingWithOptions:` method. Other parts of the SDK rely on the `UIApplicationDidBecomeActiveNotification` notification to function properly. Failing to start the SDK as indicated will impair it. Also, please do **not** use _GCD_'s `dispatch_async` to start the SDK.
For more help, see [the full iOS set up docs](https://docs.mparticle.com/developers/sdk/ios/getting-started/#create-an-input).

3. Import and start the mParticle Apple SDK into Swift or Objective-C.
#### Swift Example

```swift
import mParticle_Apple_SDK

func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplicationLaunchOptionsKey: Any]?) -> Bool {
        
       // Override point for customization after application launch.
        let mParticleOptions = MParticleOptions(key: "<<<App Key Here>>>", secret: "<<<App Secret Here>>>")
        
       //Please see the Identity page for more information on building this object
        let request = MPIdentityApiRequest()
        request.email = "email@example.com"
        mParticleOptions.identifyRequest = request
        mParticleOptions.onIdentifyComplete = { (apiResult, error) in
            NSLog("Identify complete. userId = %@ error = %@", apiResult?.user.userId.stringValue ?? "Null User ID", error?.localizedDescription ?? "No Error Available")
        }
        mParticleOptions.onAttributionComplete = { (attributionResult, error) in
            NSLog("Attribution Complete. attributionResults = %@", attributionResult?.linkInfo ?? "Null attributionResults")
        }
        
       //Start the SDK
        MParticle.sharedInstance().start(with: mParticleOptions)
        
       return true
}
```

#### Objective-C Example

Import the SDK headers:

```objective-c
#if defined(__has_include) && __has_include(<mParticle_Apple_SDK_ObjC/mParticle.h>)
    #import <mParticle_Apple_SDK_ObjC/mParticle.h>
#else
    #import "mParticle.h"
#endif
```

Apple SDK 9 moved the Objective-C headers into the `mParticle_Apple_SDK_ObjC` module. The umbrella `mParticle-Apple-SDK` package ships no `mParticle.h`.

Next, you'll need to start the SDK:

```objective-c
- (BOOL)application:(UIApplication *)application
        didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {

    MParticleOptions *mParticleOptions = [MParticleOptions optionsWithKey:@"REPLACE ME"
                                                                   secret:@"REPLACE ME"];
    
    //Please see the Identity page for more information on building this object
    MPIdentityApiRequest *request = [MPIdentityApiRequest requestWithEmptyUser];
    request.email = @"email@example.com";
    mParticleOptions.identifyRequest = request;
    mParticleOptions.onIdentifyComplete = ^(MPIdentityApiResult * _Nullable apiResult, NSError * _Nullable error) {
        NSLog(@"Identify complete. userId = %@ error = %@", apiResult.user.userId, error);
    };
    mParticleOptions.onAttributionComplete = ^(MPAttributionResult * _Nullable attributionResult, NSError * _Nullable error) {
        if (error) {
            NSLog(@"Attribution failed: domain = %@ code = %ld", error.domain, (long)error.code);
            return;
        }
        NSLog(@"Attribution complete.");
    };
    
    [[MParticle sharedInstance] startWithOptions:mParticleOptions];
    
    return YES;
}
```

Optional: if your team uses a custom CNAME endpoint, configure `MPNetworkOptions` separately:

```swift
let networkOptions = MPNetworkOptions()
networkOptions.customBaseURL = URL(string: "https://rkt.example.com")
mParticleOptions.networkOptions = networkOptions
```

```objective-c
MPNetworkOptions *networkOptions = [MPNetworkOptions new];
networkOptions.customBaseURL = [NSURL URLWithString:@"https://rkt.example.com"];
mParticleOptions.networkOptions = networkOptions;
```

See [Identity](https://docs.mparticle.com/developers/sdk/ios/idsync/) for more information on supplying an `MPIdentityApiRequest` object during SDK initialization.


### <a name="Web"></a>Web


Add the mParticle snippet to your `web/index.html` file as high as possible on the page within the <head> tag, per our [Web Docs](https://docs.mparticle.com/developers/sdk/web/getting-started/).
```html
<script type="text/javascript">
  //configure the SDK
  window.mParticle = {
      config: {
          isDevelopmentMode: true,
          identifyRequest: {
              userIdentities: {
                  email: 'email@example.com',
                  customerid: '123456',
              },
          },
          identityCallback: (response) {
              console.log(response);
          },
          dataPlan: {
            planId: 'my_plan_id',
            planVersion: 2
          }
      },
  };

  //load the SDK
  (
  function(t){window.mParticle=window.mParticle||{};window.mParticle.EventType={Unknown:0,Navigation:1,Location:2,Search:3,Transaction:4,UserContent:5,UserPreference:6,Social:7,Other:8};window.mParticle.eCommerce={Cart:{}};window.mParticle.Identity={};window.mParticle.config=window.mParticle.config||{};window.mParticle.config.rq=[];window.mParticle.config.snippetVersion=2.3;window.mParticle.ready=function(t){window.mParticle.config.rq.push(t)};var e=["endSession","logError","logBaseEvent","logEvent","logForm","logLink","logPageView","setSessionAttribute","setAppName","setAppVersion","setOptOut","setPosition","startNewSession","startTrackingLocation","stopTrackingLocation"];var o=["setCurrencyCode","logCheckout"];var i=["identify","login","logout","modify"];e.forEach(function(t){window.mParticle[t]=n(t)});o.forEach(function(t){window.mParticle.eCommerce[t]=n(t,"eCommerce")});i.forEach(function(t){window.mParticle.Identity[t]=n(t,"Identity")});function n(e,o){return function(){if(o){e=o+"."+e}var t=Array.prototype.slice.call(arguments);t.unshift(e);window.mParticle.config.rq.push(t)}}var dpId,dpV,config=window.mParticle.config,env=config.isDevelopmentMode?1:0,dbUrl="?env="+env,dataPlan=window.mParticle.config.dataPlan;dataPlan&&(dpId=dataPlan.planId,dpV=dataPlan.planVersion,dpId&&(dpV&&(dpV<1||dpV>1e3)&&(dpV=null),dbUrl+="&plan_id="+dpId+(dpV?"&plan_version="+dpV:"")));var mp=document.createElement("script");mp.type="text/javascript";mp.async=true;mp.src=("https:"==document.location.protocol?"https://jssdkcdns":"http://jssdkcdn")+".mparticle.com/js/v2/"+t+"/mparticle.js" + dbUrl;var c=document.getElementsByTagName("script")[0];c.parentNode.insertBefore(mp,c)}
  )("REPLACE WITH API KEY");
</script>
```
For more help, see the [full Web set up docs](https://docs.mparticle.com/developers/sdk/web/getting-started/#create-an-input).

## Usage

Each of our Dart methods is mapped to an underlying mParticle SDK at the platform level. Note that per Dart's [documentation](https://flutter.dev/docs/development/platform-integration/platform-channels#architecture), calling into platform specific code is asynchronous to ensure the user interface remains responsive.  In your code, you can swap usage between `async` and `then` in accordance to your app's requirements.

For a full description of all classes, methods, and properties, see the [mParticle Flutter SDK API Reference](https://pub.dev/documentation/mparticle_flutter_sdk/latest/).

### Import

**Importing** the module:
```dart
import 'package:mparticle_flutter_sdk/mparticle_flutter_sdk.dart';
```

You must first call `getInstance` on `MparticleFlutterSdk` before each method is called.  This ensures the underlying mParticle SDK has been initialized.  Per Flutter's [plugin documentation](https://flutter.dev/docs/development/platform-integration/platform-channels),  messages between the Dart plugin and underlying platforms must be passed asynchronously to ensure the user interface remains responsive. Therefore, to ensure code is performant to your team's requirements, you may refactor instances of `await` with `then` and vice versa in the examples below.

```dart
MparticleFlutterSdk? mpInstance = await MparticleFlutterSdk.getInstance();
```

### Rokt

`Rokt` is exposed under `mpInstance?.rokt` and supports:

- `events(String identifier, void Function(dynamic event) onEvent)`
- `selectPlacements(...)`
- `selectShoppableAds(...)` (iOS implementation; Android no-op for parity; web unsupported)
- `purchaseFinalized(...)` (iOS)

Subscribe to events for a placement identifier before selecting placements (on Android, embedded `RoktLayout` offers require `FlutterFragmentActivity` or another `ComponentActivity`; see [Android](#Android)):

```dart
mpInstance?.rokt.events('MSDKEmbeddedLayout', (event) {
  print('Rokt event: $event');
});

await mpInstance?.rokt.selectPlacements(
  identifier: 'MSDKEmbeddedLayout',
  attributes: {'email': 'user@example.com'},
);
```

Request offers when the app is active again, not while it is in the background: on iOS, the automatic page view ID may be missing on background requests and the sheet can fail to display when returning to the foreground.

For iOS shoppable ads:

```dart
mpInstance?.rokt.events('StgRoktShoppableAds', (event) {
  print('Rokt shoppable event: $event');
});

await mpInstance?.rokt.selectShoppableAds(
  identifier: 'StgRoktShoppableAds',
  attributes: {'email': 'user@example.com'},
);
```

To enable iOS payment flows for shoppable ads, add the Rokt payment extension to your app (with Swift Package Manager, the `RoktPaymentExtension` product from `https://github.com/ROKT/rokt-payment-extension-ios`; with CocoaPods, `pod 'RoktPaymentExtension'`) and register it natively after `MParticle.sharedInstance().start(with:)`:

```swift
import RoktPaymentExtension

if let paymentExtension = RoktPaymentExtension(
  applePayMerchantId: "merchant.com.example.app",
  urlScheme: nil
) {
  MParticle.sharedInstance().rokt.registerPaymentExtension(paymentExtension)
}
```

### Custom Events

To log events, import mParticle `EventTypes` and `MPEvent` to write proper event logging calls:

```dart
import 'package:mparticle_flutter_sdk/events/event_type.dart';
import 'package:mparticle_flutter_sdk/events/mp_event.dart';

MPEvent event = MPEvent(
    eventName: 'Test event logged',
    eventType: EventType.Navigation)
  ..customAttributes = { 'key1': 'value1' }
  ..customFlags = { 'flag1': 'value1' };
mpInstance?.logEvent(event);
```

If you have a high-volume event that you would like to forward to client side kits but exclude from uploading to mParticle, set a boolean flag per event.

```dart
import 'package:mparticle_flutter_sdk/events/event_type.dart';
import 'package:mparticle_flutter_sdk/events/mp_event.dart';

MPEvent event = MPEvent(
    eventName: 'Test event logged',
    eventType: EventType.Navigation)
    ..customAttributes = {'key1': 'value1'}
    ..customFlags = {'flag1': 'flagValue1'}
    ..shouldUploadEvent = false;
mpInstance?.logEvent(event);
```

By default, all events upload to the mParticle server unless explicitly set not to.  This is also available on Commerce Events when calling `logCommerceEvent`.  Support for `logScreenEvent` will be coming in the future.

To log screen events, import mParticle `ScreenEvent`:

```dart
import 'package:mparticle_flutter_sdk/events/screen_event.dart';

ScreenEvent screenEvent =
    ScreenEvent(eventName: 'Screen event logged')
    ..customAttributes = {'key1': 'value1'}
    ..customFlags = {'flag1': 'flagValue1'};
mpInstance?.logScreenEvent(screenEvent);
```

#### Automatic Screen Tracking

Attaching `MParticleNavigatorObserver` (or `MParticleGoRouterListener` for GoRouter) is required for automatic screen tracking in Flutter. Native SDKs cannot observe Dart routes, so without one nothing is logged even when automatic screen logging is enabled.

Each `Route` instance receives an opaque, per-instance `routeKey` (never derived from `hashCode` and free of PII), which is forwarded on `rokt.selectPlacements(...)` calls so placements correlate with the active route.

**Enable in your workspace:** Tracking starts once the workspace's iOS or Android input has **Automatically Log Screen Views** enabled (`Setup → Inputs → Platforms → Advanced Settings`).

**Setup:**

```dart
import 'package:mparticle_flutter_sdk/mparticle_flutter_sdk.dart';

// MaterialApp
MaterialApp(
  navigatorObservers: [MParticleNavigatorObserver()],
  // ...
);

// CupertinoApp
CupertinoApp(
  navigatorObservers: [MParticleNavigatorObserver()],
  // ...
);

// GoRouter
final router = GoRouter(
  observers: [MParticleNavigatorObserver()],
  routes: [
    // ...
  ],
);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // Create in main() before runApp() or in your root widget's initState();
  // an unread top-level final is lazy in Dart and never runs.
  // Hold the returned listener if you need to call dispose() later.
  MParticleGoRouterListener(
    routerDelegate: router.routerDelegate,
    name: () => router.state.fullPath,
    visit: () => (router.state.pageKey, router.state.matchedLocation),
  );
  runApp(const MyApp());
}
```

Attach a separate `MParticleNavigatorObserver` instance to each nested `Navigator`, GoRouter `ShellRoute(observers: [...])`, or `StatefulShellBranch(observers: [...])`. Leave the container route of a nested `Navigator` unnamed, or opening it logs an extra page view; returning from a route pushed over the container re-reports the last page shown inside the nested `Navigator`.

**Widget tabs (`reportRoute`):** `MParticleNavigatorObserver` does not observe tabs that swap widgets (such as `BottomNavigationBar`). Call `mpInstance?.reportRoute(screenName, attributes: ...)` instead of `logScreenEvent`, which turns automatic tracking off. Leave the tab container's route unnamed, or opening it logs an extra page view. With `MaterialApp(home: Tabs())`, Flutter always names that route `/`, so the app logs an extra page view called `/` at launch; return `null` for `/` from `nameExtractor` to skip it.
- `reportRoute` ignores repeated calls with the same `screenName` on the same page.
- When a route opened over the tabs closes, the last reported tab name and attributes are reported again instead of the container route.
- `reportRoute` also works for tabs inside a GoRouter page.
- `reportRoute` is for tabs on a page, not inside a dialog or bottom sheet; after the sheet closes, offers keep the sheet tab's ID.

```dart
mpInstance?.reportRoute(
  '/home-tab',
  attributes: {'section': 'home'},
);
```

**GoRouter helper:** `MParticleNavigatorObserver` alone does not track `StatefulShellRoute.indexedStack` tab switches after a tab's first visit, returning to GoRouter tabs or a `ShellRoute` after closing a full-screen GoRouter page, `context.replace`, or in-place path parameter changes (`context.go('/product/42')` to `/product/43`). `MParticleGoRouterListener` observes `router.routerDelegate` without adding a `go_router` dependency and covers all four cases.
- Only one listener is active at a time; creating a new `MParticleGoRouterListener` detaches the previous one so pages are not logged twice.
- Pass `name: () => router.state.fullPath` so the route pattern (for example `/product/:id`) is logged directly with no masking applied.
- Pass `visit: () => (router.state.pageKey, router.state.matchedLocation)` so pushing the same route twice and changing path parameters directly each log a new visit, while `refresh` and query-only updates with unchanged values do not.
- Pass `shouldTrack` returning `false` for GoRouter dialog or sheet `Page` routes pushed over the current tracked page so they are skipped without clearing or replacing the underlying page's key (and closing the overlay does not re-log the page underneath). Returning `false` should only be used when the previous tracked page remains beneath the overlay; if `shouldTrack` throws, the previous native route is cleared. Returning `null` or a blank string from `name` still clears the previous native route unless a tab was recorded for that visit with `reportRoute`.
- While a listener is active, `MParticleNavigatorObserver` skips routes whose `RouteSettings` is a `Page` so GoRouter pages are reported once. Imperative `Navigator.push` routes are still reported by the observer, and closing one back to a `Page` route re-reports the active GoRouter page. Open pages with `context.push` when you use GoRouter (an imperative `Navigator.push` left open inside a tab is logged as the tab after switching tabs or returning from a GoRouter page). Avoid combining `MParticleGoRouterListener` with a separate non-GoRouter `Navigator(pages: ...)` that relies on `MParticleNavigatorObserver`.
- If `name` or `visit` throws (for example `router.state` before the first route or on an unknown URL), or `name` returns `null` or a blank string (when no tab was recorded for that visit with `reportRoute`), no page view is logged, the previous native route is cleared, and a unique opaque key is sent on subsequent placements.
- Call `dispose()` when tearing down the router to remove the listener and clear its active route key if it is still current.

**Unnamed routes are skipped:** `Navigator.push(context, MaterialPageRoute(builder: ...))` logs nothing unless the route has a `RouteSettings.name` or a custom `nameExtractor` returns a non-blank name (for example from `RouteSettings.arguments` or caller state). Because `nameExtractor` receives only `RouteSettings` — not the `Route` or widget — it cannot determine which unnamed route was pushed on its own. In debug builds, the observer logs a one-time warning when an unnamed `PageRoute` is skipped.

```dart
// Option 1: set RouteSettings.name on each pushed route
Navigator.push(
  context,
  MaterialPageRoute<void>(
    settings: const RouteSettings(name: '/product'),
    builder: (_) => const ProductScreen(),
  ),
);

// Option 2: supply a custom nameExtractor
MParticleNavigatorObserver(
  nameExtractor: (RouteSettings settings) {
    final String? name = defaultMParticleScreenNameExtractor(settings);
    if (name == null || name.isEmpty) {
      return null;
    }
    return name.replaceAll(RegExp(r'[^/@]+@[^/]+'), ':email');
  },
);
```

**GoRouter names:** When a `GoRoute` uses `builder`, GoRouter sets `RouteSettings.name` to the route's `name`, or its `path` pattern when `name` is omitted. With `MParticleNavigatorObserver` alone, if you use `pageBuilder`, pass `name:` explicitly on the returned `Page` or the route will be skipped as unnamed. When using `MParticleGoRouterListener`, a nonblank `name` callback result (such as `router.state.fullPath`) is sufficient.

**What is sent:**
- By default, `nameExtractor` reads `RouteSettings.name`, strips query strings and fragments, and replaces numeric and UUID path segments with `:id`.
- Emails, phone numbers, and other dynamic IDs are **not** masked automatically; provide a custom `nameExtractor` if route names can contain them.
- `attributesExtractor` (or `attributes` on `reportRoute`) sends screen attributes.
- Custom `nameExtractor` and `attributesExtractor` callbacks must not throw. If one throws, the observer logs the error type with `debugPrint`, clears the active route key, and lets navigation continue.

**Manual logging:** Calling `logScreenEvent(...)` manually clears the active route key and turns automatic screen views off for that app version. Native logs one debug warning.

**Platform requirements:**
- Android: mParticle Android core SDK (`com.mparticle:android-core`) 6.3.0+. `android-rokt-kit` is `compileOnly`; version 6.3.0+ is needed for keyed placement forwarding (older Rokt kits fall back to unkeyed placements).
- iOS: mParticle Apple SDK 9.11.0+ via Swift Package Manager.
- CocoaPods (9.7.6) and Flutter Web treat route reporting as a no-op.

**Add-to-app and cached engines:**
- On Android, a cached engine re-attached to a new `Activity` (or re-attached after configuration changes) re-reports its last active route automatically.
- On iOS, a pre-warmed engine's first route is cached and replayed when the Flutter view resumes (`AppLifecycleState.resumed` from `FlutterViewController.viewDidAppear`, with one post-frame retry if still pending), or on that engine's next eligible SDK call or navigation once a host view controller is available. There is no background polling timer.
- Both platforms clear the cached route when the observer clears its active route (unnamed page, or pop/remove/replace to a filtered or null route), on manual `logScreenEvent(...)`, or on opt-out.

**Troubleshooting (nothing is logged):**
- **Automatically Log Screen Views** is turned off (configuration is cached, so reinstall the app after enabling it).
- Neither `MParticleNavigatorObserver` nor `MParticleGoRouterListener` is attached to the `Navigator` or `GoRouter` (or a nested `Navigator` / `ShellRoute`).
- Routes are unnamed and no custom `nameExtractor` is supplied.
- A manual `logScreenEvent(...)` call tripped the manual screen-logging latch for the current app version.
- The iOS app installs mParticle via CocoaPods instead of Swift Package Manager.

### Commerce Events

To log product commerce events, import `CommerceEvent`, `Product` and `ProductActionType` (optionally `TransactionAttributes`)

```dart
import 'package:mparticle_flutter_sdk/events/commerce_event.dart';
import 'package:mparticle_flutter_sdk/events/product.dart';
import 'package:mparticle_flutter_sdk/events/product_action_type.dart';
import 'package:mparticle_flutter_sdk/events/transaction_attributes.dart';

final Product product1 = Product(name: 'Orange', sku: '123abc', price: 2.4);
final Product product2 = Product(
    name: 'Apple',
    sku: '456abc',
    price: 4.1,
    quantity: 2,
    variant: 'variant',
    category: 'category',
    brand: 'brand',
    position: 1,
    couponCode: 'couponCode',
    attributes: {'key1': 'value1'});
final TransactionAttributes transactionAttributes =
    TransactionAttributes(
        transactionId: '123456',
        affiliation: 'affiliation',
        couponCode: '12412342',
        shipping: 1.34,
        tax: 43.23,
        revenue: 242.23);
CommerceEvent commerceEvent = CommerceEvent.withProduct(
    productActionType: ProductActionType.Purchase,
    product: product1)
..products.add(product2)
..transactionAttributes = transactionAttributes
..currency = 'US'
..screenName = 'One Click Purchase'
..customAttributes = {"foo": "bar", "fuzz": "baz"}
..customFlags = {
    "flag1": "val1",
    "flag2": ["val2", "val3"]
};
mpInstance?.logCommerceEvent(commerceEvent);
```

To log promotion commerce events, import `CommerceEvent`, `Promotion` and `PromotionActionType`:

```dart
import 'package:mparticle_flutter_sdk/events/commerce_event.dart';
import 'package:mparticle_flutter_sdk/events/promotion.dart';
import 'package:mparticle_flutter_sdk/events/promotion_action_type.dart';

final Promotion promotion1 = Promotion(
    promotionId: '12312',
    creative: 'Jennifer Slater',
    name: 'BOGO Bonanza',
    position: 'top');
final Promotion promotion2 = Promotion(
    promotionId: '15632',
    creative: 'Gregor Roman',
    name: 'Eco Living',
    position: 'mid');

CommerceEvent commerceEvent = CommerceEvent.withPromotion(
    promotionActionType: PromotionActionType.View,
    promotion: promotion1)
..promotions.add(promotion2)
..currency = 'US'
..screenName = 'PromotionScreen'
..customAttributes = {"foo": "bar", "fuzz": "baz"}
..customFlags = {
    "flag1": "val1",
    "flag2": ["val2", "val3"]
};
mpInstance?.logCommerceEvent(commerceEvent);
```

To log impression commerce events, import `CommerceEvent`, `Impression` and `Product`

```dart
import 'package:mparticle_flutter_sdk/events/commerce_event.dart';
import 'package:mparticle_flutter_sdk/events/impression.dart';
import 'package:mparticle_flutter_sdk/events/product.dart';

final Product product1 = Product(
    name: 'Orange', sku: '123abc', price: 2.4, quantity: 1);
final Product product2 = Product(
    name: 'Apple',
    sku: '456abc',
    price: 4.1,
    quantity: 2,
    variant: 'variant',
    category: 'category',
    brand: 'brand',
    position: 1,
    couponCode: 'couponCode',
    attributes: {'key1': 'value1'});
final Impression impression1 = Impression(
    impressionListName: 'produce',
    products: [product1, product2]);
final Impression impression2 = Impression(
    impressionListName: 'citrus', products: [product1]);
CommerceEvent commerceEvent =
    CommerceEvent.withImpression(impression: impression1)
    ..impressions.add(impression2)
    ..currency = 'US'
    ..screenName = 'ImpressionScreen'
    ..customAttributes = {"foo": "bar", "fuzz": "baz"}
    ..customFlags = {
        "flag1": "val1",
        "flag2": ["val2", "val3"]
    };
mpInstance?.logCommerceEvent(commerceEvent);
```

### User
Get the current user in order to apply and remove attributes, tags, etc.

```dart
var user = await mpInstance?.getCurrentUser();
```

User Attributes:

```dart
user?.setUserAttribute(key: 'points', value: '1');
```

```dart
user?.setUserAttributeArray(
    key: 'arrayOfStrings', value: ['a', 'b', 'c']);
```

```dart
user?.setUserTag(tag: 'tag1');
```

```dart
user?.getUserAttributes();
```


```dart
user?.removeUserAttribute(key: 'points');
```

```dart
user?.getUserIdentities().then((identities) {
    print(identities); // Map<IdentityType, String>
});
```


### IDSync
IDSync is mParticle’s identity framework, enabling our customers to create a unified view of the customer. To read more about IDSync, see [here](https://docs.mparticle.com/guides/idsync/introduction).

IDSync calls accept an optional `Identity Request`. If no request is provided, an empty identity request is used, which mirrors the behavior of the native iOS and Android SDKs.

#### IdentityRequest

```dart
import 'package:mparticle_flutter_sdk/identity/identity_type.dart';

var identityRequest = MparticleFlutterSdk.identityRequest;
identityRequest
    .setIdentity(
        identityType: IdentityType.CustomerId,
        value: 'customerid')
    .setIdentity(
        identityType: IdentityType.Email,
        value: 'email@gmail.com');
```

After an IdentityRequest is passed to one of the following IDSync methods -  `identify`, `login`, `logout`, or `modify`.

Import the `SuccessResponse` and `FailureResponse` classes to write proper callbacks for Identity methods.  For brevity, we included an example of full error handling in only the `identify` example below, but this error handling can be used for any of the Identity calls.

#### Identify

You can call `identify` without any parameters to identify with the current user's identities:

```dart
mpInstance?.identity
    .identify()
    .then(
        (IdentityApiResult successResponse) =>
            print("Success Response: $successResponse"),
        onError: (error) {
            var failureResponse = error as IdentityAPIErrorResponse;
            print("Failure Response: $failureResponse");
        }
    );
```

Or with an identity request. The following is a full example with error and success handling. You can adapt the following example with `login`, `modify`, and `logout`.

```dart
import 'package:mparticle_flutter_sdk/identity/identity_api_result.dart';
import 'package:mparticle_flutter_sdk/identity/identity_api_error_response.dart';

var identityRequest = MparticleFlutterSdk.identityRequest;

mpInstance?.identity
    .identify(identityRequest: identityRequest)
    .then(
        (IdentityApiResult successResponse) =>
            print("Success Response: $successResponse"),
        onError: (error) {
            var failureResponse = error as IdentityAPIErrorResponse;
            print("Failure Response: $failureResponse");

            // It is possible for either a client error or a server error to occur during identity calls.
            // First check for the client side error, then you can check the http code for the server error.
            // More details can be found in the platform specific IDSync error handling:
                // iOS - https://docs.mparticle.com/developers/sdk/ios/idsync/#error-handling
                // Web - https://docs.mparticle.com/developers/sdk/web/idsync/#error-handling
                // Android - https://docs.mparticle.com/developers/sdk/android/idsync/#idsync-status-codes
            if (failureResponse.clientErrorCode != null) {
                switch (failureResponse.clientErrorCode) {
                case IdentityClientErrorCodes.RequestInProgress:
                    // there is an Identity request in progress, wait for it to complete before attempting another
                case IdentityClientErrorCodes.ClientSideTimeout:
                case IdentityClientErrorCodes.ClientNoConnection:
                    // retry the IDSync request
                case IdentityClientErrorCodes.SSLError:
                    // SSL configuration issue. 
                case IdentityClientErrorCodes.OptOut:
                    // The user has opted out of data collection
                case IdentityClientErrorCodes.Unknown:
                    // 
                case IdentityClientErrorCodes.ActiveSession:
                case IdentityClientErrorCodes.ValidationIssue:
                    // A web error that should never arise due to Dart's stronger typing
                case IdentityClientErrorCodes.NativeIdentityRequest:
                default:
                    print(failureResponse.clientErrorCode);
                }
            }
            int? httpCode = failureResponse.httpCode;
            if (httpCode != null && httpCode >= 400) {
                switch (httpCode) {
                case 400:
                case 401:
                case 429:
                case 529:
                default:
                    failureResponse.errors.forEach(
                        (error) => print('${error.code}\n${error.message}'));
                }
            }
        }
    );
```

#### Login

You can call `login` without any parameters:

```dart
mpInstance?.identity
    .login()
    .then(
        (IdentityApiResult successResponse) =>
            print("Success Response: $successResponse"),
        onError: (error) {
            var failureResponse = error as IdentityAPIErrorResponse;
            print("Failure Response: $failureResponse");
        }
    );
```

Or with an identity request:

```dart
var identityRequest = MparticleFlutterSdk.identityRequest;
identityRequest
    .setIdentity(
        identityType: IdentityType.CustomerId,
        value: 'customerid2')
    .setIdentity(
        identityType: IdentityType.Email,
        value: 'email2@gmail.com');

mpInstance?.identity.login(identityRequest: identityRequest).then(
    (IdentityApiResult successResponse) =>
        print("Success Response: $successResponse"),
    onError: (error) {
        var failureResponse = error as IdentityAPIErrorResponse;
        print("Failure Response: $failureResponse");
    });
```

#### Modify

Partial example - you can adapt the `identify` example above with `login`, `modify`, and `logout`.

```dart
var identityRequest = MparticleFlutterSdk.identityRequest;
identityRequest
    .setIdentity(
        identityType: IdentityType.CustomerId,
        value: 'customerid3')
    .setIdentity(
        identityType: IdentityType.Email,
        value: 'email3@gmail.com');

mpInstance?.identity
    .modify(identityRequest: identityRequest)
    .then(
        (IdentityApiResult successResponse) =>
            print("Success Response: $successResponse"),
        onError: (error) {
            var failureResponse = error as IdentityAPIErrorResponse;
            print("Failure Response: $failureResponse");
        }
    );
```

#### Logout

You can call `logout` without any parameters, which is the most common usage:

```dart
mpInstance?.identity
    .logout()
    .then(
        (IdentityApiResult successResponse) =>
            print("Success Response: $successResponse"),
        onError: (error) {
            var failureResponse = error as IdentityAPIErrorResponse;
            print("Failure Response: $failureResponse");
        }
    );
```

Or with an identity request if needed:

```dart 
var identityRequest = MparticleFlutterSdk.identityRequest;
identityRequest
    .setIdentity(
        identityType: IdentityType.CustomerId,
        value: 'customerid');

mpInstance?.identity
    .logout(identityRequest: identityRequest)
    .then(
        (IdentityApiResult successResponse) =>
            print("Success Response: $successResponse"),
        onError: (error) {
            var failureResponse = error as IdentityAPIErrorResponse;
            print("Failure Response: $failureResponse");
        }
    );
```

#### Aliasing Users
This is a feature to transition data from "anonymous" users to "known" users.  To learn more about user aliasing, see [here](https://docs.mparticle.com/guides/idsync/aliasing/).
```dart
mpInstance?.identity
    .login(identityRequest: identityRequest)
    .then((IdentityApiResult successResponse) {
    String? previousMPID =
        successResponse.previousUser?.getMPID();
    if (previousMPID != null) {
        var userAliasRequest = AliasRequest(
            sourceMpid: previousMPID,
            destinationMpid: successResponse.user.getMPID());
        mpInstance?.identity
            .aliasUsers(aliasRequest: userAliasRequest);
        }
    }
);
```

### Consent
To learn more about Consent on mParticle, see [here](https://docs.mparticle.com/guides/consent-management/);

#### GDPR

GDPR Consent requires a user to add it do:
```dart
var user = await mpInstance?.getCurrentUser();
```

To set a GDPR Consent State:

```dart
Consent gdprConsent = Consent(
    consented: false,
    document: 'document test',
    hardwareId: 'hardwareID',
    location: 'loction test',
    timestamp: DateTime.now().millisecondsSinceEpoch);

user?.addGDPRConsentState(consent: gdprConsent, purpose: 'test');
```

To get a GDPR Consent State:

```dart
Map<String, Consent>? gdprConsent = await user?.getGDPRConsentState(); // String is the purpose set above
```

#### CCPA

To set a CCPA Consent State:

```dart
Consent ccpaConsent = Consent(
    consented: false,
    document: 'document test',
    hardwareId: 'hardwareID',
    location: 'loction test',
    timestamp: DateTime.now().millisecondsSinceEpoch);
user?.addCCPAConsentState(consent: ccpaConsent);
```

To get a CCPA Consent State:

```dart
Consent? ccpaConsent = await user?.getCCPAConsentState();
```

### Native-only Methods
A few methods are currently supported only on iOS/Android SDKs:

* Get the SDK's opt out status

    ```dart
    var isOptedOut = await mpInstance?.getOptOut;
    mpInstance?.setOptOut(optOutBoolean: !isOptedOut!);
    ```

* Check if a kit is active

    ```dart
    import 'package:mparticle_flutter_sdk/kits/kits.dart';

    mpInstance?.isKitActive(kit: Kits['Braze']!).then((isActive) {
        print(isActive);
    });
    ```

* Push Registration

    The method `mpInstance.logPushRegistration()` accepts two parameters. For Android, provide both `pushToken` and `senderId`. For iOS, provide the push token in the first parameter, and simply pass `null` for the second parameter

    #### Android

    ```dart
    mpInstance?.logPushRegistration(pushToken: 'pushToken123', senderId: 'senderId123');
    ```

    #### iOS

    ```dart
    mpInstance?.logPushRegistration(pushToken: 'pushToken123', senderId: null);
    ```

* Set App Tracking Transparency (ATT) Status

    For iOS, you can set a user's ATT status as follows:
    import 'package:mparticle_flutter_sdk/apple/authorization_status.dart';

    ```dart
    
    mpInstance?.setATTStatus(
          attStatus: MPATTAuthorizationStatus.Authorized,
          timestampInMillis: DateTime.now().millisecondsSinceEpoch);
    ```


# License

Apache 2.0
