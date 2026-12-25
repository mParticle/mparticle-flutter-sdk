part of 'mparticle_flutter_sdk.dart';

/// Signature for extracting a screen name from a route's [RouteSettings].
typedef MParticleScreenNameExtractor = String? Function(RouteSettings settings);

/// Signature for deciding whether a [Route] should be tracked automatically.
typedef MParticleRouteFilter = bool Function(Route<dynamic>? route);

final RegExp _numericSegmentPattern = RegExp(r'^\d+$');
final RegExp _uuidSegmentPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

/// Default screen name extractor returning [RouteSettings.name] with any
/// query string or fragment stripped and numeric or UUID path segments
/// replaced with `:id`.
String? defaultMParticleScreenNameExtractor(RouteSettings settings) {
  final String? name = settings.name;
  if (name == null) {
    return null;
  }
  final int cut = name.indexOf(RegExp(r'[?#]'));
  final String path = cut >= 0 ? name.substring(0, cut) : name;
  if (path.isEmpty) {
    return path;
  }
  return path.split('/').map((String segment) {
    if (_numericSegmentPattern.hasMatch(segment) ||
        _uuidSegmentPattern.hasMatch(segment)) {
      return ':id';
    }
    return segment;
  }).join('/');
}

/// Default route filter matching [PageRoute] instances.
bool defaultMParticleRouteFilter(Route<dynamic>? route) => route is PageRoute;

/// A [NavigatorObserver] that reports Flutter route transitions to the native
/// mParticle automatic screen tracker.
///
/// Each [Route] instance is assigned an opaque, per-instance `routeKey`
/// generated from a random per-isolate prefix and monotonic counter (never
/// derived from `hashCode` and containing no PII). The same `routeKey` is
/// reused when returning to an existing route instance and is forwarded on
/// [Rokt.selectPlacements] calls so placements correlate with the active route.
///
/// Attach a separate instance to each nested [Navigator] or `ShellRoute`.
/// By default, [nameExtractor] reads [RouteSettings.name] with query strings
/// and fragments stripped and numeric or UUID path segments replaced with
/// `:id`. Other dynamic segments (such as emails, phone numbers, or opaque
/// IDs) are not masked; supply a custom [nameExtractor] if route names can
/// contain them.
class MParticleNavigatorObserver extends NavigatorObserver {
  MParticleNavigatorObserver({
    this.nameExtractor = defaultMParticleScreenNameExtractor,
    this.routeFilter = defaultMParticleRouteFilter,
    this.attributesExtractor,
  });

  /// Extracts the screen name to report for a tracked route.
  ///
  /// Returning `null` or a blank string skips reporting that route and clears
  /// the active route key.
  final MParticleScreenNameExtractor nameExtractor;

  /// Determines whether a route should be tracked.
  final MParticleRouteFilter routeFilter;

  /// Optional callback supplying string attributes for a tracked route.
  final Map<String, String?>? Function(Route<dynamic> route)?
      attributesExtractor;

  static final String _instancePrefix = _generateRouteKeyPrefix();
  static int _nextRouteSequence = 0;
  static bool _loggedUnnamedPageRouteWarning = false;
  static final Expando<String> _routeKeys =
      Expando<String>('mparticle_route_key');
  static final Expando<WeakReference<Route<dynamic>>> _currentRoutes =
      Expando<WeakReference<Route<dynamic>>>('mparticle_current_route');

  WeakReference<Route<dynamic>>? _fallbackCurrentRoute;

  Route<dynamic>? _getCurrentRoute() {
    final NavigatorState? nav = navigator;
    if (nav != null) {
      return _currentRoutes[nav]?.target;
    }
    return _fallbackCurrentRoute?.target;
  }

  void _setCurrentRoute(Route<dynamic>? route) {
    final WeakReference<Route<dynamic>>? ref =
        route != null ? WeakReference<Route<dynamic>>(route) : null;
    final NavigatorState? nav = navigator;
    if (nav != null) {
      _currentRoutes[nav] = ref;
    } else {
      _fallbackCurrentRoute = ref;
    }
  }

  static String _generateRouteKeyPrefix() {
    final Random random = Random.secure();
    final StringBuffer buffer = StringBuffer();
    // Use 4x16-bit chunks so Random.nextInt bounds stay valid on Web/JS.
    for (int i = 0; i < 4; i++) {
      buffer.write(random.nextInt(0x10000).toRadixString(16).padLeft(4, '0'));
    }
    return buffer.toString();
  }

  static String _nextRouteKey() => 'r-$_instancePrefix-${++_nextRouteSequence}';

  static String _routeKeyFor(Route<dynamic> route) {
    final String? existing = _routeKeys[route];
    if (existing != null) {
      return existing;
    }
    final String created = _nextRouteKey();
    _routeKeys[route] = created;
    return created;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    if (MParticleGoRouterListener._owns(route)) {
      if (navigator == null ||
          route.isCurrent ||
          !_hasTrackedCurrentAbove(previousRoute)) {
        _setCurrentRoute(route);
      }
      return;
    }
    if (!routeFilter(route)) {
      return;
    }
    // Multi-route flushes (e.g. initialRoute: '/a/b' or go_router go('/a/b'))
    // notify observers bottom-first after installing the full stack. Defer
    // non-current routes so a later topmost tracked route replaces them, while
    // keeping the top eligible page when only filtered overlays sit above it.
    // Skip non-current pushes inserted below an already active tracked route
    // (e.g. pages: [if (loggedIn) HomePage, OnboardingPage]).
    // Unattached observers in direct unit tests have navigator == null, and
    // unattached routes always report isCurrent == false.
    final bool isNonCurrentAttached = navigator != null && !route.isCurrent;
    if (isNonCurrentAttached && _hasTrackedCurrentAbove(previousRoute)) {
      return;
    }
    _reportRoute(route, defer: isNonCurrentAttached);
  }

  bool _hasTrackedCurrentAbove(Route<dynamic>? previousRoute) {
    final Route<dynamic>? current = _getCurrentRoute();
    if (current == null || !current.isActive || !routeFilter(current)) {
      return false;
    }
    if (current.isCurrent) {
      return true;
    }
    return !identical(previousRoute, current) &&
        (previousRoute == null || routeFilter(previousRoute));
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    final Route<dynamic>? current = _getCurrentRoute();
    final bool replacesActive = oldRoute == null ||
        current == null ||
        identical(oldRoute, current) ||
        (newRoute != null && routeFilter(newRoute) && newRoute.isCurrent);
    if (MParticleGoRouterListener._owns(newRoute)) {
      if (replacesActive) {
        _setCurrentRoute(newRoute);
        if (oldRoute != null &&
            oldRoute.settings is! Page &&
            identical(oldRoute, current)) {
          MParticleGoRouterListener._active!._reReportIfNotActive();
        }
      }
      return;
    }
    if (!replacesActive) {
      return;
    }
    if (newRoute != null && routeFilter(newRoute)) {
      _reportRoute(newRoute, defer: false);
    } else {
      _setCurrentRoute(newRoute);
      _clearActiveRoute(defer: false);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _handlePopOrRemove(route, previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _handlePopOrRemove(route, previousRoute);
  }

  void _handlePopOrRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (!identical(route, _getCurrentRoute())) {
      return;
    }
    if (MParticleGoRouterListener._owns(previousRoute)) {
      _setCurrentRoute(previousRoute);
      if (route.settings is! Page) {
        MParticleGoRouterListener._active!._reReportIfNotActive();
      }
      return;
    }
    if (previousRoute == null && MParticleGoRouterListener._owns(route)) {
      _setCurrentRoute(null);
      return;
    }
    if (previousRoute != null && routeFilter(previousRoute)) {
      _reportRoute(previousRoute, defer: true);
    } else {
      _setCurrentRoute(previousRoute);
      _clearActiveRoute(defer: true);
    }
  }

  Object get _pendingScope => navigator ?? this;

  void _clearActiveRoute({required bool defer}) {
    MparticleFlutterSdk._setActiveRouteKey(null);
    final int generation = MparticleFlutterSdk._activeRouteGeneration;
    if (defer) {
      MparticleFlutterSdk._scheduleWrapperRouteAction(
        _pendingScope,
        () {
          if (MparticleFlutterSdk._activeRouteGeneration == generation) {
            _sendClearWrapperRoute();
          }
        },
      );
    } else {
      MparticleFlutterSdk._cancelPendingWrapperRoute();
      _sendClearWrapperRoute();
    }
  }

  void _reportRoute(Route<dynamic> route, {required bool defer}) {
    _setCurrentRoute(route);
    final int preExtractGeneration = MparticleFlutterSdk._activeRouteGeneration;
    final String screenName;
    final Map<String, String?>? attributes;
    try {
      final String? extractedName = nameExtractor(route.settings);
      if (extractedName == null || extractedName.trim().isEmpty) {
        final String? rawName = route.settings.name;
        if (route is PageRoute && (rawName == null || rawName.trim().isEmpty)) {
          assert(() {
            if (!_loggedUnnamedPageRouteWarning) {
              _loggedUnnamedPageRouteWarning = true;
              debugPrint(
                '[mParticle] Automatic screen tracking skipped an unnamed '
                'PageRoute. Set RouteSettings(name: ...) on the route or pass '
                'a custom nameExtractor to MParticleNavigatorObserver.',
              );
            }
            return true;
          }());
        }
        if (MparticleFlutterSdk._activeRouteGeneration ==
            preExtractGeneration) {
          _clearActiveRoute(defer: defer);
        }
        return;
      }
      screenName = extractedName;
      attributes = attributesExtractor?.call(route);
    } catch (error) {
      debugPrint(
        '[mParticle] Failed to extract route metadata '
        '(${error.runtimeType}).',
      );
      if (MparticleFlutterSdk._activeRouteGeneration == preExtractGeneration) {
        _clearActiveRoute(defer: defer);
      }
      return;
    }
    if (MparticleFlutterSdk._activeRouteGeneration != preExtractGeneration) {
      return;
    }
    final String routeKey = _routeKeyFor(route);
    MparticleFlutterSdk._setActiveRouteKey(routeKey);
    if (defer) {
      MparticleFlutterSdk._scheduleWrapperRouteAction(
        _pendingScope,
        () {
          if (route.navigator != null && !route.isActive) {
            return;
          }
          _sendReportWrapperRoute(
            screenName: screenName,
            routeKey: routeKey,
            attributes: attributes,
          );
        },
      );
    } else {
      MparticleFlutterSdk._cancelPendingWrapperRoute();
      _sendReportWrapperRoute(
        screenName: screenName,
        routeKey: routeKey,
        attributes: attributes,
      );
    }
  }

  static void _sendClearWrapperRoute() {
    final MparticleFlutterSdk sdk =
        MparticleFlutterSdk._instance ?? MparticleFlutterSdk();
    unawaited(
      sdk._clearWrapperRoute().catchError((Object error, StackTrace stackTrace) {
        debugPrint(
          '[mParticle] Failed to clear wrapper route (${error.runtimeType}).',
        );
      }),
    );
  }

  static void _sendReportWrapperRoute({
    required String screenName,
    required String routeKey,
    Map<String, String?>? attributes,
  }) {
    final MparticleFlutterSdk sdk =
        MparticleFlutterSdk._instance ?? MparticleFlutterSdk();
    unawaited(
      sdk
          ._reportWrapperRoute(
            screenName: screenName,
            routeKey: routeKey,
            attributes: attributes,
            updateActiveRoute: false,
          )
          .catchError((Object error, StackTrace stackTrace) {
        debugPrint(
          '[mParticle] Failed to report wrapper route (${error.runtimeType}).',
        );
        return false;
      }),
    );
  }
}

/// Reports GoRouter pages. Pass `router.routerDelegate`,
/// `() => router.state.fullPath`, and
/// `() => (router.state.pageKey, router.state.matchedLocation)`.
///
/// Pass [shouldTrack] returning `false` for dialog or sheet [Page] routes
/// pushed over the current tracked page so they are skipped without clearing
/// the underlying page's active route key.
///
/// While a listener is active, [MParticleNavigatorObserver] leaves routes whose
/// settings are a [Page] to it and reports only imperative `Navigator.push`
/// routes. Call [dispose] when tearing down the router.
class MParticleGoRouterListener {
  MParticleGoRouterListener({
    required this.routerDelegate,
    required this.name,
    required this.visit,
    this.attributesExtractor,
    this.shouldTrack,
  }) {
    routerDelegate.addListener(_onChange);
    _active = this;
    _onChange();
  }

  final Listenable routerDelegate;
  final String? Function() name;
  final Object? Function() visit;
  final Map<String, String?>? Function()? attributesExtractor;
  final bool Function()? shouldTrack;

  static MParticleGoRouterListener? _active;
  static final Object _readFailed = Object();
  static bool _owns(Route<dynamic>? route) =>
      _active != null && route?.settings is Page;

  Object? _visit;
  String? _routeKey;
  String? _screenName;
  Map<String, String?>? _attributes;

  void _onChange() {
    final Object? rawVisit = _tryRead(visit);
    final bool visitFailed = identical(rawVisit, _readFailed);
    final Object? current = visitFailed ? null : rawVisit;
    if (current != null && current == _visit) {
      return;
    }
    if (!visitFailed && shouldTrack != null) {
      final Object? track = _tryRead(shouldTrack!);
      if (track == false) {
        return;
      }
      if (identical(track, _readFailed)) {
        _visit = null;
        _routeKey = MParticleNavigatorObserver._nextRouteKey();
        _screenName = null;
        _attributes = null;
        _sendCurrent();
        return;
      }
    }
    _visit = current;
    _routeKey = MParticleNavigatorObserver._nextRouteKey();
    final String? screenName = _read(name);
    _screenName = screenName;
    final bool hasName = screenName != null && screenName.trim().isNotEmpty;
    final Map<String, String?>? attrs =
        (hasName && attributesExtractor != null)
            ? _read(attributesExtractor!)
            : null;
    _attributes = attrs == null ? null : Map<String, String?>.from(attrs);
    _sendCurrent();
  }

  void _reReportIfNotActive() {
    final String? routeKey = _routeKey;
    if (routeKey == null || MparticleFlutterSdk._activeRouteKey == routeKey) {
      return;
    }
    _sendCurrent();
  }

  void _sendCurrent() {
    final String? routeKey = _routeKey;
    if (routeKey == null) {
      return;
    }
    MparticleFlutterSdk._setActiveRouteKey(routeKey);
    MparticleFlutterSdk._cancelPendingWrapperRoute();
    final String? screenName = _screenName;
    if (screenName == null || screenName.trim().isEmpty) {
      MParticleNavigatorObserver._sendClearWrapperRoute();
      return;
    }
    MParticleNavigatorObserver._sendReportWrapperRoute(
      screenName: screenName,
      routeKey: routeKey,
      attributes: _attributes,
    );
  }

  static Object? _tryRead(Object? Function() callback) {
    try {
      return callback();
    } catch (_) {
      return _readFailed;
    }
  }

  // `router.state` throws before the first route and for an unknown URL.
  static T? _read<T>(T? Function() callback) {
    final Object? value = _tryRead(callback);
    return identical(value, _readFailed) ? null : value as T?;
  }

  void dispose() {
    routerDelegate.removeListener(_onChange);
    if (identical(_active, this)) {
      _active = null;
    }
    if (_routeKey != null && MparticleFlutterSdk._activeRouteKey == _routeKey) {
      MparticleFlutterSdk._setActiveRouteKey(null);
      MParticleNavigatorObserver._sendClearWrapperRoute();
    }
  }
}
