// This file implements the public facing API for the Flutter plugin

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:mparticle_flutter_sdk/events/commerce_event.dart';
import 'package:mparticle_flutter_sdk/events/event_type.dart';
import 'package:mparticle_flutter_sdk/events/product_action_type.dart';
import 'package:mparticle_flutter_sdk/events/promotion_action_type.dart';
import 'package:mparticle_flutter_sdk/identity/identity_type.dart';
import 'package:mparticle_flutter_sdk/apple/authorization_status.dart';
import 'package:mparticle_flutter_sdk/kits/widget_controller.dart';
import 'package:mparticle_flutter_sdk/src/commerce/commerce_helpers.dart';
import 'package:mparticle_flutter_sdk/src/identity/identity_helpers.dart';
import 'package:mparticle_flutter_sdk/src/user.dart';

import 'events/mp_event.dart';
import 'events/screen_event.dart';
import 'identity/alias_request.dart';
import 'identity/identity_api_result.dart';

part './kits/rokt_layout.dart';
part './mparticle_navigator_observer.dart';

/// The interface that implements the mParticle Dart SDK.
class MparticleFlutterSdk {
  static MparticleFlutterSdk? _instance;

  /// Returns an active instance of MparticleFlutterSDK if the underlying platform SDK has been initialized.
  ///
  /// The most common reason that this method returns null is if an API Key and
  /// secret have not been provided properly to the underlying platform SDK.
  static Future<MparticleFlutterSdk?> getInstance() async {
    try {
      if (_instance == null) {
        if (await _channel.invokeMethod('isInitialized') == true) {
          _instance = new MparticleFlutterSdk();
          _instance!._setSdkVersion();
        }
      }
      return _instance;
    } catch (e) {
      print(e);
      return null;
    }
  }

  static const MethodChannel _channel =
      const MethodChannel('mparticle_flutter_sdk');

  /// The identity request object required to pass into Identity calls.
  static IdentityRequest identityRequest = new IdentityRequest();

  /// The identity API to make identity calls.
  Identity identity = new Identity._();

  /// The Rokt API to make Rokt-specific calls.
  Rokt rokt = new Rokt._();

  static final Map<int, String> _placeholders = {};
  static String? _activeRouteKey;
  static Object? _activeRouteOwner;
  static _RememberedRoute? _standaloneRememberedRoute;
  static final Expando<_RememberedRoute> _latestReportedRoutes =
      Expando<_RememberedRoute>('mparticle_latest_reported_route');
  static int _activeRouteGeneration = 0;
  static final Map<Object, void Function()> _pendingWrapperRouteActions =
      <Object, void Function()>{};
  static bool _pendingWrapperRouteScheduled = false;
  static Completer<void>? _pendingWrapperRouteCompleter;
  static final _WrapperRouteLifecycleObserver _wrapperRouteLifecycleObserver =
      _WrapperRouteLifecycleObserver();

  static void _setActiveRouteKey(String? routeKey) {
    _activeRouteGeneration++;
    _activeRouteKey =
        (routeKey != null && routeKey.trim().isNotEmpty) ? routeKey : null;
    if (_activeRouteKey == null) {
      _wrapperRouteLifecycleObserver.detach();
    }
  }

  static void _clearActiveRouteKey() {
    _activeRouteGeneration++;
    _cancelPendingWrapperRoute();
    _activeRouteKey = null;
    _activeRouteOwner = null;
    _standaloneRememberedRoute = null;
    _wrapperRouteLifecycleObserver.detach();
  }

  static void _cancelPendingWrapperRoute() {
    _pendingWrapperRouteActions.clear();
    _completePendingWrapperRouteWaiter();
  }

  static void _completePendingWrapperRouteWaiter() {
    final Completer<void>? completer = _pendingWrapperRouteCompleter;
    _pendingWrapperRouteCompleter = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete();
    }
  }

  static void _scheduleWrapperRouteAction(
    Object scope,
    void Function() action,
  ) {
    _pendingWrapperRouteActions.remove(scope);
    _pendingWrapperRouteActions[scope] = action;
    if (_pendingWrapperRouteCompleter == null) {
      _pendingWrapperRouteCompleter = Completer<void>();
    }
    if (_pendingWrapperRouteScheduled) {
      return;
    }
    _pendingWrapperRouteScheduled = true;
    scheduleMicrotask(() {
      _pendingWrapperRouteScheduled = false;
      final List<void Function()> actions =
          _pendingWrapperRouteActions.values.toList();
      _pendingWrapperRouteActions.clear();
      try {
        for (final void Function() pending in actions) {
          try {
            pending();
          } catch (error) {
            debugPrint(
              '[mParticle] Failed to process pending wrapper route '
              '(${error.runtimeType}).',
            );
          }
        }
      } finally {
        if (_pendingWrapperRouteActions.isEmpty) {
          _completePendingWrapperRouteWaiter();
        }
      }
    });
  }

  Future<void> _clearWrapperRoute() async {
    await _channel.invokeMethod<bool>('clearWrapperRoute');
  }

  Future<bool> _replayPendingWrapperRoute() async {
    final bool? settled =
        await _channel.invokeMethod<bool>('replayPendingWrapperRoute');
    return settled ?? true;
  }

  /// Returns the appName set in your web SDK.  There is no iOS or Android equivalent.
  Future<String?> get getAppName async {
    final String? appName = await _channel.invokeMethod('getAppName');
    return appName;
  }

  /// Returns the opt out status.
  Future<bool> get getOptOut async {
    final bool optOutStatus = await _channel.invokeMethod('getOptOut');
    return optOutStatus;
  }

  /// Returns if a kit is active given a [kitId].
  Future<bool> isKitActive({
    required int kit,
  }) async {
    return await _channel.invokeMethod('isKitActive', {'kitId': kit});
  }

  static void _registerPlaceholder({required int id, required String name}) {
    // Prevent duplicate placeholders with same name
    _placeholders.removeWhere((key, value) => value == name);
    _placeholders[id] = name;
  }

    /// Placeholders are attached to be passed to Rokt Execute
  void attachPlaceholder({required int id, required String name}) {
    _registerPlaceholder(id: id, name: name);
  }

  /// Clears all placeholders. Used for testing.
  @visibleForTesting
  void clearPlaceholders() {
    _placeholders.clear();
  }

  /// Logs a product commerce event with an [productActionType], a promotion commerce event with a [eventType], and an impression commerce event if neither of the prior are implemented.
  Future<void> logCommerceEvent(CommerceEvent commerceEvent) async {
    var commerceEventMessage = {
      'products': commerceEvent.products.map((e) => e.toJson()).toList(),
      'promotions': commerceEvent.promotions.map((e) => e.toJson()).toList(),
      'impressions': commerceEvent.impressions.map((e) => e.toJson()).toList(),
      'transactionAttributes': commerceEvent.transactionAttributes?.toJson(),
      'checkoutOptions': commerceEvent.checkoutOptions,
      'currency': commerceEvent.currency,
      'productListName': commerceEvent.productListName,
      'productListSource': commerceEvent.productListSource,
      'screenName': commerceEvent.screenName,
      'checkoutStep': commerceEvent.checkoutStep,
      'nonInteractive': commerceEvent.nonInteractive,
      'shouldUploadEvent': commerceEvent.shouldUploadEvent,
      'customAttributes': commerceEvent.customAttributes,
      'customFlags': commerceEvent.customFlags
    };
    ProductActionType? productActionType = commerceEvent.productActionType;
    PromotionActionType? promotionActionType =
        commerceEvent.promotionActionType;
    if (productActionType != null) {
      commerceEventMessage['productActionType'] =
          ProductActionType.values.indexOf(productActionType);
      commerceEventMessage['androidProductActionType'] =
          getAndroidSDKProductActionTypeString(productActionType);
      commerceEventMessage['jsProductActionType'] =
          getWebSDKProductActionType(productActionType);
    } else if (promotionActionType != null) {
      commerceEventMessage['promotionActionType'] =
          PromotionActionType.values.indexOf(promotionActionType);
      commerceEventMessage['androidPromotionActionType'] =
          getAndroidSDKPromotionActionTypeString(promotionActionType);
      commerceEventMessage['jsPromotionActionType'] =
          getWebSDKPromotionActionType(promotionActionType);
    }
    return await _channel.invokeMethod(
        'logCommerceEvent', {"commerceEvent": commerceEventMessage});
  }

  /// Logs an error event with an [eventName] and [customAttributes].
  Future<void> logError({
    required String eventName,
    Map<String, String?>? customAttributes,
  }) async {
    return await _channel.invokeMethod('logError', {
      'eventName': eventName,
      'customAttributes': customAttributes,
    });
  }

  /// Logs an MPEvent
  Future<void> logEvent(MPEvent event) async {
    return await _channel.invokeMethod('logEvent', {
      'eventName': event.eventName,
      'eventType': EventType.values.indexOf(event.eventType as EventType),
      'customAttributes': event.customAttributes,
      'customFlags': event.customFlags,
      'shouldUploadEvent': event.shouldUploadEvent
    });
  }

  /// Logs a push registration with a [pushToken] and [senderId].
  ///
  /// For iOS, only [pushToken] is required.  Pass null as [senderId].
  /// This is iOS/Android only.
  Future<void> logPushRegistration({
    required String pushToken,
    String? senderId,
  }) async {
    return await _channel.invokeMethod(
        'logPushRegistration', {'pushToken': pushToken, 'senderId': senderId});
  }

  /// Logs a screen event (in web parlance, a 'page view') with an [eventName], [customAttributes], and [customFlags]
  Future<void> logScreenEvent(ScreenEvent screenEvent) async {
    _clearActiveRouteKey();
    return await _channel.invokeMethod('logScreenEvent', {
      'eventName': screenEvent.eventName,
      'customAttributes': screenEvent.customAttributes,
      'customFlags': screenEvent.customFlags
    });
  }

  /// Reports the currently visible screen for widget-based navigation such as
  /// tabs without tripping the manual [logScreenEvent] latch.
  ///
  /// Repeated calls with the same [screenName] on the same page are ignored.
  /// When a route opened over this page closes, the last reported screen name
  /// and attributes are reported again instead of the container route.
  ///
  /// Returns `true` when the native SDK accepts the route, or `false` when
  /// [screenName] is blank, repeats the current screen on the same page, or
  /// the native SDK rejects the report.
  Future<bool> reportRoute(
    String screenName, {
    Map<String, String?>? attributes,
  }) async {
    if (screenName.trim().isEmpty) {
      return false;
    }
    final Map<String, String?>? copiedAttributes =
        attributes == null ? null : Map<String, String?>.from(attributes);
    final Object? owner = _activeRouteOwner;
    if (owner is MParticleGoRouterListener &&
        !owner._disposed &&
        identical(MParticleGoRouterListener._active, owner)) {
      final _RememberedRoute? existing = owner._rememberedForCurrentVisit();
      if (existing != null &&
          existing.screenName == screenName &&
          _activeRouteKey == existing.routeKey) {
        return false;
      }
      final String routeKey = MParticleNavigatorObserver._nextRouteKey();
      final _RememberedRoute remembered = _RememberedRoute(
        screenName: screenName,
        routeKey: routeKey,
        attributes: copiedAttributes,
      );
      owner._rememberTab(remembered);
      _standaloneRememberedRoute = null;
      _setActiveRouteKey(routeKey);
      _cancelPendingWrapperRoute();
      return _reportWrapperRoute(
        screenName: screenName,
        routeKey: routeKey,
        attributes: copiedAttributes,
        updateActiveRoute: false,
      );
    }
    final Route<dynamic>? ownerRoute =
        owner is WeakReference<Route<dynamic>> ? owner.target : null;
    if (ownerRoute != null) {
      final _RememberedRoute? existing =
          MParticleNavigatorObserver._rememberedRoutes[ownerRoute];
      final _RememberedRoute? latest = _latestReportedRoutes[ownerRoute];
      if (<_RememberedRoute?>[existing, latest].any(
        (_RememberedRoute? r) =>
            r != null &&
            r.screenName == screenName &&
            _activeRouteKey == r.routeKey,
      )) {
        return false;
      }
      final String routeKey = MParticleNavigatorObserver._nextRouteKey();
      final _RememberedRoute remembered = _RememberedRoute(
        screenName: screenName,
        routeKey: routeKey,
        attributes: copiedAttributes,
        leafRoute: WeakReference<Route<dynamic>>(ownerRoute),
      );
      MParticleNavigatorObserver._rememberedRoutes[ownerRoute] = remembered;
      _latestReportedRoutes[ownerRoute] = remembered;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final NavigatorState? nav = ownerRoute.navigator;
        if (MParticleNavigatorObserver._hidden(nav) &&
            (ModalRoute.of(nav!.context)?.isCurrent ?? true) &&
            identical(
              MParticleNavigatorObserver._rememberedRoutes[ownerRoute],
              _latestReportedRoutes[ownerRoute],
            )) {
          MParticleNavigatorObserver._rememberedRoutes[ownerRoute] = existing;
        }
      });
      WidgetsBinding.instance.scheduleFrame();
      _standaloneRememberedRoute = null;
      MParticleNavigatorObserver._updateEnclosingRemembered(
        ownerRoute.navigator,
        remembered,
      );
      _setActiveRouteKey(routeKey);
      _cancelPendingWrapperRoute();
      return _reportWrapperRoute(
        screenName: screenName,
        routeKey: routeKey,
        attributes: copiedAttributes,
        updateActiveRoute: false,
      );
    }
    final _RememberedRoute? existing = _standaloneRememberedRoute;
    if (existing != null &&
        existing.screenName == screenName &&
        _activeRouteKey == existing.routeKey) {
      return false;
    }
    final String routeKey = MParticleNavigatorObserver._nextRouteKey();
    _standaloneRememberedRoute = _RememberedRoute(
      screenName: screenName,
      routeKey: routeKey,
      attributes: copiedAttributes,
    );
    _setActiveRouteKey(routeKey);
    _cancelPendingWrapperRoute();
    return _reportWrapperRoute(
      screenName: screenName,
      routeKey: routeKey,
      attributes: copiedAttributes,
      updateActiveRoute: false,
    );
  }

  Future<bool> _reportWrapperRoute({
    required String screenName,
    String? routeKey,
    Map<String, String?>? attributes,
    bool updateActiveRoute = true,
  }) async {
    if (screenName.trim().isEmpty) {
      return false;
    }
    final String? normalizedRouteKey =
        (routeKey != null && routeKey.trim().isNotEmpty) ? routeKey : null;
    if (updateActiveRoute) {
      _setActiveRouteKey(normalizedRouteKey);
    }
    final int generation = _activeRouteGeneration;
    if (_activeRouteKey == normalizedRouteKey && normalizedRouteKey != null) {
      _wrapperRouteLifecycleObserver.attach();
    }
    try {
      final bool? reported =
          await _channel.invokeMethod<bool>('reportWrapperRoute', {
        'screenName': screenName,
        'routeKey': normalizedRouteKey,
        'attributes': attributes,
      });
      final bool accepted = reported ?? false;
      if (!accepted &&
          _activeRouteGeneration == generation &&
          _activeRouteKey == normalizedRouteKey) {
        _activeRouteKey = null;
        _wrapperRouteLifecycleObserver.detach();
      }
      return accepted;
    } catch (_) {
      if (_activeRouteGeneration == generation &&
          _activeRouteKey == normalizedRouteKey) {
        _activeRouteKey = null;
        _wrapperRouteLifecycleObserver.detach();
      }
      rethrow;
    }
  }

  /// Sets the [attStatus] with a [timestampInMillis] for iOS
  Future<void> setATTStatus({
    required MPATTAuthorizationStatus attStatus,
    int? timestampInMillis,
  }) async {
    return await _channel.invokeMethod('setATTStatus', {
      'attStatus': MPATTAuthorizationStatus.values.indexOf(attStatus),
      'timestampInMillis': timestampInMillis,
    });
  }

  /// Sets the opt out status with an [optOutBoolean]
  Future<void> setOptOut(
    bool optOutBoolean,
  ) async {
    return await _channel
        .invokeMethod('setOptOut', {'optOutBoolean': optOutBoolean});
  }

  /// Forces a manual upload of the batch.
  ///
  /// Uploading occurs at different intervals, or after certain events are fired.
  /// You can call this manually when you want to force a manual upload.
  /// On web, this is only enabled if you are configured for batching. To
  /// determine if you are configured for batching, see [here](https://docs.mparticle.com/developers/sdk/web/getting-started/#upload-interval--batching
  Future<void> upload() async {
    return await _channel.invokeMethod('upload');
  }

  Future<User?> getCurrentUser() async {
    String? mpid = await _channel.invokeMethod('getMPID');
    if (mpid != null && mpid.isNotEmpty) {
      return new User(mpid);
    }
    return null;
  }

  Future<Map> getAttributions() async {
    String attributionsString = await _channel.invokeMethod('getAttributions');
    Map attributionsMap = jsonDecode(attributionsString);
    return attributionsMap;
  }

  Future<void> _setSdkVersion() async {
    return await _channel.invokeMethod('setSdkVersion');
  }
}

/// An object that contains identities that are passed to [identity] calls
class IdentityRequest {
  Map<IdentityType, String> identities = new Map();

  IdentityRequest setIdentity(
      {required IdentityType identityType, required String value}) {
    this.identities[identityType] = value;
    return this;
  }

  String? getIdentity({required IdentityType identityType}) {
    if (this.identities[identityType] != null) {
      return this.identities[identityType];
    }
    return null;
  }

  Map<IdentityType, String> getIdentities() {
    return this.identities;
  }
}

/// The Identity API
class Identity {
  Identity._();

  static const MethodChannel _channel =
      const MethodChannel('mparticle_flutter_sdk');

  Future<IdentityApiResult> identify({
    IdentityRequest? identityRequest,
  }) async {
    return await sendIdentityRequest(
        (identityRequest ?? IdentityRequest()).identities, _channel, 'identify');
  }

  Future<IdentityApiResult> login({
    IdentityRequest? identityRequest,
  }) async {
    return await sendIdentityRequest(
        (identityRequest ?? IdentityRequest()).identities, _channel, 'login');
  }

  Future<IdentityApiResult> logout({
    IdentityRequest? identityRequest,
  }) async {
    return await sendIdentityRequest(
        (identityRequest ?? IdentityRequest()).identities, _channel, 'logout');
  }

  Future<IdentityApiResult> modify({
    required IdentityRequest identityRequest,
  }) async {
    return await sendIdentityRequest(
        identityRequest.identities, _channel, 'modify');
  }

  /// Transitions anonymous user to known user inside an `aliasRequest`
  ///
  /// See https://docs.mparticle.com/guides/idsync/aliasing/ for more information
  Future<void> aliasUsers({required AliasRequest aliasRequest}) async {
    var aliasRequestObj = {
      "sourceMpid": aliasRequest.sourceMpid,
      "destinationMpid": aliasRequest.destinationMpid,
      "startTime": aliasRequest.startTime,
      "endTime": aliasRequest.endTime
    };

    return await _channel
        .invokeMethod('aliasUsers', {'aliasRequest': aliasRequestObj});
  }
}

/// The Rokt API
class Rokt {
  Rokt._();

  static const MethodChannel _channel =
      const MethodChannel('mparticle_flutter_sdk');
  static const EventChannel _eventChannel = EventChannel('MPRoktEvents');

  /// Subscribes to Rokt events for a specific [identifier].
  void events(String identifier, void Function(dynamic event) onEvent) {
    _channel.invokeMethod('roktSubscribeToEvents', {'identifier': identifier});
    _eventChannel.receiveBroadcastStream().listen(onEvent);
  }

  /// Selects placements with a [identifier], optional [attributes], optional [roktConfig], and optional [fontFilePathMap].
  ///
  /// This method calls the Rokt selectPlacements API on each platform:
  /// - Web: mParticle.Rokt.selectPlacements()
  /// - Android: MParticle.getInstance()?.rokt.selectPlacements()
  /// - iOS: MParticle.sharedInstance().rokt.selectPlacements()
  Future<void> selectPlacements({
    required String identifier,
    Map<String, dynamic>? attributes,
    RoktConfig? roktConfig,
    Map<String, String>? fontFilePathMap,
  }) async {
    final String? routeKey = MparticleFlutterSdk._activeRouteKey;
    final Future<void>? pending =
        MparticleFlutterSdk._pendingWrapperRouteCompleter?.future;
    if (pending != null) {
      await pending;
    }
    var params = {
      'placementId': identifier,
      'attributes': attributes,
      'config': _roktConfigToMap(config: roktConfig),
      'fontFilePathMap': fontFilePathMap,
    };

    if (MparticleFlutterSdk._placeholders.isNotEmpty) {
      params['placeholders'] = MparticleFlutterSdk._placeholders;
    }
    if (routeKey != null) {
      params['routeKey'] = routeKey;
    }
    return await _channel.invokeMethod('roktSelectPlacements', params);
  }

  /// Selects shoppable ads with a [identifier], optional [attributes], and optional [roktConfig].
  ///
  /// This method is currently implemented only on iOS.
  ///
  /// Android keeps a no-op bridge for API compatibility, and web does not
  /// implement this method yet.
  Future<void> selectShoppableAds({
    required String identifier,
    Map<String, dynamic>? attributes,
    RoktConfig? roktConfig,
  }) async {
    return await _channel.invokeMethod('roktSelectShoppableAds', {
      'identifier': identifier,
      'attributes': attributes,
      'config': _roktConfigToMap(config: roktConfig),
    });
  }

  /// Notifies Rokt that a purchase has been finalized
  ///
  /// Use this method to inform Rokt that a purchase has been completed or failed
  /// - Parameters:
  ///   - placementId: The placement ID associated with the purchase
  ///   - catalogItemId: The catalog item ID that was purchased
  ///   - success: Whether the purchase was successful
  ///
  /// Note: This method requires iOS 15+.
  Future<void> purchaseFinalized({
    required String placementId,
    required String catalogItemId,
    required bool success,
  }) async {
    return await _channel.invokeMethod('roktPurchaseFinalized', {
      'placementId': placementId,
      'catalogItemId': catalogItemId,
      'success': success,
    });
  }

  Map<String, dynamic>? _roktConfigToMap({required RoktConfig? config}) {
    if (config == null) {
      return null;
    }
    return {
      'colorMode': config.colorMode.name,
      'cacheConfig': config.cacheConfig != null
          ? {
        'cacheDurationInSeconds': config.cacheConfig?.cacheDurationInSeconds,
        'cacheAttributes': config.cacheConfig?.cacheAttributes
      }
          : null
    };
  }
}

/// Cache configuration for the Rokt SDK
///
/// - Attributes
///  - [int] cacheDurationInSeconds: duration in seconds for which the Rokt SDK should cache the experience. Default is 90 minutes
///  - [Map<String, String>]? cacheAttributes: optional attributes to be used as cache key. If null, all the attributes will be used as the cache key
@immutable
class CacheConfig {
  /// Duration in seconds for which the Rokt SDK should cache the experience
  final int cacheDurationInSeconds;
  /// Optional attributes to be used as cache key
  final Map<String, String>? cacheAttributes;

  /// Constructor
  ///
  /// - Parameters
  ///  - [int] cacheDurationInSeconds: duration in seconds for which the Rokt SDK should cache the experience. Default is 90 minutes
  ///  - [Map<String, String>]? cacheAttributes: optional attributes to be used as cache key. If null, all the attributes will be used as the cache key
  const CacheConfig(
      {this.cacheDurationInSeconds = 0, this.cacheAttributes = null});
}

/// Configuration settings for the Rokt SDK <br>
///
/// - Attributes
///   - [ColorMode]? colorMode: preferred device color mode configuration
///   - [CacheConfig]? cacheConfig: cache configuration for the Rokt SDK
@immutable
class RoktConfig {
  /// The device color mode your application is using
  final ColorMode colorMode;
  /// The cache configuration for the Rokt SDK
  final CacheConfig? cacheConfig;

  /// Constructor
  ///
  /// - Parameters
  ///   - [ColorMode]? colorMode: preferred device color mode configuration
  ///   - [CacheConfig]? cacheConfig: cache configuration for the Rokt SDK
  const RoktConfig({this.colorMode = ColorMode.system, this.cacheConfig = null});
}

/// Enum representing device color modes
enum ColorMode {
  /// Request Light mode configuration
  light,

  /// Request Dark mode configuration
  dark,

  /// Request System's current configuration
  system
}

class _WrapperRouteLifecycleObserver with WidgetsBindingObserver {
  bool _attached = false;

  void attach() {
    if (_attached ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.iOS) {
      return;
    }
    WidgetsBinding.instance.addObserver(this);
    _attached = true;
  }

  void detach() {
    if (!_attached) {
      return;
    }
    WidgetsBinding.instance.removeObserver(this);
    _attached = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed ||
        MparticleFlutterSdk._activeRouteKey == null) {
      return;
    }
    final int generation = MparticleFlutterSdk._activeRouteGeneration;
    unawaited(_replayAndMaybeRetry(generation, allowPostFrameRetry: true));
  }

  Future<void> _replayAndMaybeRetry(
    int generation, {
    required bool allowPostFrameRetry,
  }) async {
    final MparticleFlutterSdk sdk =
        MparticleFlutterSdk._instance ?? MparticleFlutterSdk();
    final bool settled;
    try {
      settled = await sdk._replayPendingWrapperRoute();
    } on MissingPluginException {
      detach();
      return;
    } catch (error) {
      debugPrint(
        '[mParticle] Failed to replay pending wrapper route '
        '(${error.runtimeType}).',
      );
      return;
    }
    if (settled) {
      if (MparticleFlutterSdk._activeRouteGeneration == generation) {
        detach();
      }
      return;
    }
    if (!allowPostFrameRetry ||
        !_attached ||
        MparticleFlutterSdk._activeRouteGeneration != generation) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_attached ||
          MparticleFlutterSdk._activeRouteGeneration != generation ||
          MparticleFlutterSdk._activeRouteKey == null) {
        return;
      }
      unawaited(_replayAndMaybeRetry(generation, allowPostFrameRetry: false));
    });
    WidgetsBinding.instance.scheduleFrame();
  }
}
