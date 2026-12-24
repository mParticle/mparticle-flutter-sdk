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

  static String _routeKeyFor(Route<dynamic> route) {
    final String? existing = _routeKeys[route];
    if (existing != null) {
      return existing;
    }
    final String created = 'r-$_instancePrefix-${++_nextRouteSequence}';
    _routeKeys[route] = created;
    return created;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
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
