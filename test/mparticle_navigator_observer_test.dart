import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mparticle_flutter_sdk/events/screen_event.dart';
import 'package:mparticle_flutter_sdk/mparticle_flutter_sdk.dart';

Route<void> _pageRoute(String? name) => MaterialPageRoute<void>(
      settings: RouteSettings(name: name),
      builder: (_) => const SizedBox.shrink(),
    );

class _FakePopupRoute extends PopupRoute<void> {
  _FakePopupRoute({super.settings, this.child});

  final Widget? child;

  @override
  Color? get barrierColor => null;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) =>
      child ?? const SizedBox.shrink();

  @override
  Duration get transitionDuration => Duration.zero;
}

class _TestPage extends Page<void> {
  const _TestPage({required super.key, required super.name});

  @override
  Route<void> createRoute(BuildContext context) => PageRouteBuilder<void>(
        settings: this,
        pageBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
}

class _FakePopupPage extends Page<void> {
  const _FakePopupPage({required super.key});

  @override
  Route<void> createRoute(BuildContext context) => _FakePopupRoute(
        settings: this,
      );
}

List<MethodCall> _reportCalls(List<MethodCall> calls) => calls
    .where((MethodCall call) => call.method == 'reportWrapperRoute')
    .toList();

Map<Object?, Object?> _argsOf(MethodCall call) =>
    call.arguments as Map<Object?, Object?>;

void main() {
  const MethodChannel channel = MethodChannel('mparticle_flutter_sdk');
  TestWidgetsFlutterBinding.ensureInitialized();

  final MparticleFlutterSdk mp = MparticleFlutterSdk();
  late List<MethodCall> calls;

  setUp(() {
    calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        calls.add(call);
        return call.method == 'reportWrapperRoute' ? true : null;
      },
    );
  });

  tearDown(() async {
    await mp.logScreenEvent(ScreenEvent(eventName: 'Reset'));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  group('defaultMParticleScreenNameExtractor', () {
    test('strips query string and fragment and preserves null', () {
      expect(
        defaultMParticleScreenNameExtractor(const RouteSettings(name: null)),
        isNull,
      );
      expect(
        defaultMParticleScreenNameExtractor(
          const RouteSettings(name: '/checkout?token=secret#step2'),
        ),
        '/checkout',
      );
      expect(
        defaultMParticleScreenNameExtractor(
          const RouteSettings(name: '/home#top'),
        ),
        '/home',
      );
      expect(
        defaultMParticleScreenNameExtractor(
          const RouteSettings(name: '/settings'),
        ),
        '/settings',
      );
      expect(
        defaultMParticleScreenNameExtractor(
          const RouteSettings(
            name: '/orders/8812/items/550e8400-e29b-41d4-a716-446655440000',
          ),
        ),
        '/orders/:id/items/:id',
      );
    });
  });

  group('defaultMParticleRouteFilter', () {
    test('accepts PageRoute and rejects popup routes and null', () {
      expect(defaultMParticleRouteFilter(_pageRoute('/home')), isTrue);
      expect(defaultMParticleRouteFilter(_FakePopupRoute()), isFalse);
      expect(defaultMParticleRouteFilter(null), isFalse);
    });
  });

  group('MParticleNavigatorObserver', () {
    test('assigns unique opaque routeKey per instance and reuses on pop back',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> firstHome = _pageRoute('/home');
      final Route<void> secondHome = _pageRoute('/home');
      final Route<void> details = _pageRoute('/details');

      observer.didPush(firstHome, null);
      observer.didPush(details, firstHome);
      observer.didPop(details, firstHome);
      await Future<void>.delayed(Duration.zero);
      observer.didPush(secondHome, firstHome);
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(4));
      final String key1 = _argsOf(reports[0])['routeKey'] as String;
      final String keyDetails = _argsOf(reports[1])['routeKey'] as String;
      final String key1Again = _argsOf(reports[2])['routeKey'] as String;
      final String key2 = _argsOf(reports[3])['routeKey'] as String;

      expect(key1, isNot(contains('home')));
      expect(key1Again, key1);
      expect(keyDetails, isNot(key1));
      expect(key2, isNot(key1));
      expect(key2, isNot(keyDetails));
    });

    test('captures routeKey synchronously when selectPlacements precedes push',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> routeA = _pageRoute('/a');
      final Route<void> routeB = _pageRoute('/b');

      observer.didPush(routeA, null);
      final Future<void> placementFuture =
          mp.rokt.selectPlacements(identifier: 'p');
      observer.didPush(routeB, routeA);
      await placementFuture;
      await Future<void>.delayed(Duration.zero);

      expect(
        calls.map((MethodCall c) => c.method).toList(),
        ['reportWrapperRoute', 'roktSelectPlacements', 'reportWrapperRoute'],
      );
      expect(_argsOf(calls[0])['screenName'], '/a');
      final String keyA = _argsOf(calls[0])['routeKey'] as String;
      expect(_argsOf(calls[1])['routeKey'], keyA);
      expect(_argsOf(calls[2])['screenName'], '/b');
      expect(_argsOf(calls[2])['routeKey'], isNot(keyA));
    });

    test('skips unnamed route and clears active routeKey', () async {
      final DebugPrintCallback originalDebugPrint = debugPrint;
      final List<String> printed = <String>[];
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          printed.add(message);
        }
      };
      addTearDown(() => debugPrint = originalDebugPrint);

      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> unnamed = _pageRoute(null);
      final Route<void> blank = _pageRoute('   ');

      observer.didPush(home, null);
      observer.didPush(unnamed, home);
      await mp.rokt.selectPlacements(identifier: 'p');

      expect(
        printed.where((String m) => m.contains('unnamed PageRoute')),
        hasLength(1),
      );
      expect(_reportCalls(calls), hasLength(1));
      final Map<Object?, Object?> placementArgs = _argsOf(calls.last);
      expect(placementArgs.containsKey('routeKey'), isFalse);

      observer.didPop(unnamed, home);
      await Future<void>.delayed(Duration.zero);
      expect(_reportCalls(calls), hasLength(2));
      expect(
        _argsOf(_reportCalls(calls).last)['routeKey'],
        _argsOf(_reportCalls(calls).first)['routeKey'],
      );

      observer.didPush(blank, home);
      await Future<void>.delayed(Duration.zero);
      expect(
        printed.where((String m) => m.contains('unnamed PageRoute')),
        hasLength(1),
      );
    });

    test('reports GoRoute-style RouteSettings names and path pattern fallbacks',
        () async {
      // go_router's builder.dart sets Page.name to `state.name ?? state.path`
      // for GoRoute(builder: ...); pageBuilder leaves name unset unless passed.
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> namedGoRoute = _pageRoute('product_details');
      final Route<void> pathOnlyGoRoute = _pageRoute('/products/:id');
      final Route<void> unnamedPageBuilder = _pageRoute(null);

      observer.didPush(namedGoRoute, null);
      observer.didPush(pathOnlyGoRoute, namedGoRoute);
      observer.didPush(unnamedPageBuilder, pathOnlyGoRoute);
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(2));
      expect(_argsOf(reports[0])['screenName'], 'product_details');
      expect(_argsOf(reports[1])['screenName'], '/products/:id');
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );
    });

    test('ignores popup route push and pop', () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> dialog = _FakePopupRoute(
        settings: const RouteSettings(name: '/dialog'),
      );

      observer.didPush(home, null);
      observer.didPush(dialog, home);
      observer.didPop(dialog, home);
      await Future<void>.delayed(Duration.zero);

      expect(_reportCalls(calls), hasLength(1));
      expect(_argsOf(_reportCalls(calls).single)['screenName'], '/home');
    });

    test('handles pop to null and pop to filtered route by clearing key',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> details = _pageRoute('/details');
      final Route<void> dialog = _FakePopupRoute();

      observer.didPush(home, null);
      observer.didPop(home, null);
      await mp.rokt.selectPlacements(identifier: 'p1');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);

      observer.didPush(details, dialog);
      observer.didPop(details, dialog);
      await mp.rokt.selectPlacements(identifier: 'p2');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    test('handles remove of buried route and current route', () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> middle = _pageRoute('/middle');
      final Route<void> top = _pageRoute('/top');

      observer.didPush(home, null);
      observer.didPush(middle, home);
      observer.didPush(top, middle);
      observer.didRemove(middle, home);
      expect(_reportCalls(calls), hasLength(3));

      observer.didRemove(top, home);
      await Future<void>.delayed(Duration.zero);
      expect(_reportCalls(calls), hasLength(4));
      expect(_argsOf(_reportCalls(calls).last)['screenName'], '/home');
    });

    test('handles replace of active and buried routes', () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> next = _pageRoute('/next');
      final Route<void> buried = _pageRoute('/buried');
      final Route<void> dialog = _FakePopupRoute();

      observer.didPush(home, null);
      observer.didReplace(oldRoute: home, newRoute: next);
      expect(_reportCalls(calls), hasLength(2));
      expect(_argsOf(_reportCalls(calls).last)['screenName'], '/next');

      observer.didReplace(oldRoute: buried, newRoute: dialog);
      expect(_reportCalls(calls), hasLength(2));

      observer.didReplace(oldRoute: next, newRoute: dialog);
      await mp.rokt.selectPlacements(identifier: 'p');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    test('forwards attributesExtractor output', () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver(
        attributesExtractor: (Route<dynamic> route) => <String, String?>{
          'route_type': route is PageRoute ? 'page' : 'other',
        },
      );
      observer.didPush(_pageRoute('/cart'), null);
      await Future<void>.delayed(Duration.zero);

      expect(_argsOf(_reportCalls(calls).single)['attributes'], {
        'route_type': 'page',
      });
    });

    test('handles channel errors without throwing and clears active key',
        () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          if (call.method == 'reportWrapperRoute') {
            throw PlatformException(code: 'ERR', message: 'boom');
          }
          return null;
        },
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      observer.didPush(_pageRoute('/failing'), null);
      await Future<void>.delayed(Duration.zero);

      await mp.rokt.selectPlacements(identifier: 'p');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    testWidgets('inline observer rebuild shares current route and routeKey',
        (WidgetTester tester) async {
      int buildCount = 0;
      late StateSetter triggerRebuild;

      await tester.pumpWidget(
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) {
            triggerRebuild = setState;
            buildCount++;
            return MaterialApp(
              navigatorObservers: <NavigatorObserver>[
                MParticleNavigatorObserver(),
              ],
              initialRoute: '/home',
              routes: <String, WidgetBuilder>{
                '/home': (_) => const Text('home'),
                '/details': (_) => const Text('details'),
              },
            );
          },
        ),
      );
      await tester.pump();
      expect(_reportCalls(calls), hasLength(1));
      final String homeKey =
          _argsOf(_reportCalls(calls).first)['routeKey'] as String;

      triggerRebuild(() {});
      await tester.pump();
      expect(buildCount, 2);

      final NavigatorState nav = tester.state(find.byType(Navigator));
      nav.pushNamed('/details');
      await tester.pumpAndSettle();
      expect(_reportCalls(calls), hasLength(2));
      expect(_argsOf(_reportCalls(calls).last)['screenName'], '/details');

      nav.pop();
      await tester.pumpAndSettle();
      expect(_reportCalls(calls), hasLength(3));
      expect(_argsOf(_reportCalls(calls).last)['screenName'], '/home');
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], homeKey);
    });

    test(
        'reports underlying page when closing a dialog after popping a page opened from it',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> dialog = _FakePopupRoute();
      final Route<void> fromDialog = _pageRoute('/from-dialog');

      observer.didPush(home, null);
      final String homeKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;
      observer.didPush(dialog, home);
      observer.didPush(fromDialog, dialog);

      observer.didPop(fromDialog, dialog);
      await Future<void>.delayed(Duration.zero);
      await mp.rokt.selectPlacements(identifier: 'in-dialog');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );

      observer.didPop(dialog, home);
      await Future<void>.delayed(Duration.zero);
      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(3));
      expect(_argsOf(reports.last)['screenName'], '/home');
      expect(_argsOf(reports.last)['routeKey'], homeKey);
    });

    test('reports underlying page when closing a dialog that replaced top page',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> page = _pageRoute('/page');
      final Route<void> dialog = _FakePopupRoute();

      observer.didPush(home, null);
      final String homeKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;
      observer.didPush(page, home);
      observer.didReplace(oldRoute: page, newRoute: dialog);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );

      observer.didPop(dialog, home);
      await Future<void>.delayed(Duration.zero);
      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(3));
      expect(_argsOf(reports.last)['screenName'], '/home');
      expect(_argsOf(reports.last)['routeKey'], homeKey);
    });

    test('sends clearWrapperRoute when clearing active route', () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = _pageRoute('/home');
      final Route<void> unnamed = _pageRoute(null);
      final Route<void> buried = _pageRoute('/buried');
      final Route<void> dialog = _FakePopupRoute();

      observer.didPush(home, null);
      observer.didPush(unnamed, home);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );

      observer.didPop(unnamed, home);
      await Future<void>.delayed(Duration.zero);
      observer.didReplace(oldRoute: buried, newRoute: dialog);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );

      observer.didPop(home, null);
      await Future<void>.delayed(Duration.zero);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(2),
      );
    });

    test('coalesces synchronous popUntil so intermediate pages are not sent',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');
      final Route<void> c = _pageRoute('/c');

      observer.didPush(a, null);
      observer.didPush(b, a);
      observer.didPush(c, b);
      calls.clear();

      observer.didPop(c, b);
      observer.didPop(b, a);
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/a');
    });

    test('coalesces chained didRemove so intermediate pages are not sent',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');
      final Route<void> c = _pageRoute('/c');

      observer.didPush(a, null);
      observer.didPush(b, a);
      observer.didPush(c, b);
      calls.clear();

      observer.didRemove(c, b);
      observer.didRemove(b, a);
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/a');
    });

    test('flushes pending pop before selectPlacements sends routeKey',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');

      observer.didPush(a, null);
      final String keyA =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;
      observer.didPush(b, a);
      calls.clear();

      observer.didPop(b, a);
      await mp.rokt.selectPlacements(identifier: 'p');
      await Future<void>.delayed(Duration.zero);

      expect(
        calls.map((MethodCall c) => c.method).toList(),
        ['reportWrapperRoute', 'roktSelectPlacements'],
      );
      expect(_argsOf(calls[0])['screenName'], '/a');
      expect(_argsOf(calls[0])['routeKey'], keyA);
      expect(_argsOf(calls[1])['routeKey'], keyA);
    });

    test('manual logScreenEvent cancels pending pop report', () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');

      observer.didPush(a, null);
      observer.didPush(b, a);
      calls.clear();

      observer.didPop(b, a);
      await mp.logScreenEvent(ScreenEvent(eventName: 'Manual'));
      await Future<void>.delayed(Duration.zero);

      expect(_reportCalls(calls), isEmpty);
      expect(calls.single.method, 'logScreenEvent');
    });

    test('selectPlacements during popUntil burst does not flush intermediate page',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');
      final Route<void> c = _pageRoute('/c');

      observer.didPush(a, null);
      observer.didPush(b, a);
      observer.didPush(c, b);
      calls.clear();

      observer.didPop(c, b);
      final Future<void> placement = mp.rokt.selectPlacements(identifier: 'p');
      observer.didPop(b, a);
      await placement;
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/a');
    });

    test('coalesces separate observers popping in the same turn independently',
        () async {
      final MParticleNavigatorObserver first = MParticleNavigatorObserver();
      final MParticleNavigatorObserver second = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');
      final Route<void> x = _pageRoute('/x');
      final Route<void> y = _pageRoute('/y');

      first.didPush(a, null);
      first.didPush(b, a);
      second.didPush(x, null);
      second.didPush(y, x);
      calls.clear();

      first.didPop(b, a);
      second.didPop(y, x);
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(2));
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/a', '/x'],
      );
    });

    test(
        'push on another navigator cancels pending deferred pop on first navigator',
        () async {
      final MParticleNavigatorObserver root = MParticleNavigatorObserver();
      final MParticleNavigatorObserver nested = MParticleNavigatorObserver();
      final Route<void> shell = _pageRoute('/shell');
      final Route<void> fullScreen = _pageRoute('/full-screen');
      final Route<void> details = _pageRoute('/details');

      root.didPush(shell, null);
      root.didPush(fullScreen, shell);
      calls.clear();

      root.didPop(fullScreen, shell);
      nested.didPush(details, null);
      await Future<void>.delayed(Duration.zero);
      await mp.rokt.selectPlacements(identifier: 'p');

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/details');
      expect(
        _argsOf(calls.last)['routeKey'],
        _argsOf(reports.single)['routeKey'],
      );
    });

    test(
        'immediate clear on another navigator cancels pending deferred pop on first navigator',
        () async {
      final MParticleNavigatorObserver root = MParticleNavigatorObserver();
      final MParticleNavigatorObserver nested = MParticleNavigatorObserver();
      final Route<void> shell = _pageRoute('/shell');
      final Route<void> fullScreen = _pageRoute('/full-screen');
      final Route<void> unnamed = _pageRoute(null);

      root.didPush(shell, null);
      root.didPush(fullScreen, shell);
      calls.clear();

      root.didPop(fullScreen, shell);
      nested.didPush(unnamed, null);
      await Future<void>.delayed(Duration.zero);
      await mp.rokt.selectPlacements(identifier: 'p');

      expect(_reportCalls(calls), isEmpty);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    test(
        'throwing attributesExtractor on deferred pop does not hang selectPlacements or drop other batched reports',
        () async {
      bool throwOnExtract = false;
      final MParticleNavigatorObserver failing = MParticleNavigatorObserver(
        attributesExtractor: (Route<dynamic> route) {
          if (throwOnExtract && route.settings.name == '/a') {
            throw StateError('bad route arguments');
          }
          return null;
        },
      );
      final MParticleNavigatorObserver healthy = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');
      final Route<void> x = _pageRoute('/x');
      final Route<void> y = _pageRoute('/y');

      failing.didPush(a, null);
      failing.didPush(b, a);
      healthy.didPush(x, null);
      healthy.didPush(y, x);
      calls.clear();

      throwOnExtract = true;
      failing.didPop(b, a);
      healthy.didPop(y, x);
      await mp.rokt.selectPlacements(identifier: 'p');
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/x');
      expect(
        calls.map((MethodCall c) => c.method).toList(),
        ['reportWrapperRoute', 'roktSelectPlacements'],
      );
      expect(
        _argsOf(calls.last)['routeKey'],
        _argsOf(reports.single)['routeKey'],
      );
    });

    test(
        'throwing attributesExtractor on sole deferred pop clears routeKey and does not hang selectPlacements',
        () async {
      bool throwOnExtract = false;
      final MParticleNavigatorObserver failing = MParticleNavigatorObserver(
        attributesExtractor: (Route<dynamic> route) {
          if (throwOnExtract && route.settings.name == '/a') {
            throw StateError('bad route arguments');
          }
          return null;
        },
      );
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');

      failing.didPush(a, null);
      failing.didPush(b, a);
      calls.clear();

      throwOnExtract = true;
      failing.didPop(b, a);
      await Future<void>.delayed(Duration.zero);
      await mp.rokt.selectPlacements(identifier: 'p');

      expect(_reportCalls(calls), isEmpty);
      expect(
        calls.map((MethodCall c) => c.method).toList(),
        ['clearWrapperRoute', 'roktSelectPlacements'],
      );
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    test('flushes deferred pops across navigators in latest-transition order',
        () async {
      final MParticleNavigatorObserver first = MParticleNavigatorObserver();
      final MParticleNavigatorObserver second = MParticleNavigatorObserver();
      final Route<void> a0 = _pageRoute('/a0');
      final Route<void> a1 = _pageRoute('/a1');
      final Route<void> a2 = _pageRoute('/a2');
      final Route<void> b1 = _pageRoute('/b1');
      final Route<void> b2 = _pageRoute('/b2');

      first.didPush(a0, null);
      first.didPush(a1, a0);
      first.didPush(a2, a1);
      second.didPush(b1, null);
      second.didPush(b2, b1);
      calls.clear();

      first.didPop(a2, a1);
      second.didPop(b2, b1);
      first.didPop(a1, a0);
      await Future<void>.delayed(Duration.zero);
      await mp.rokt.selectPlacements(identifier: 'p');

      final List<MethodCall> reports = _reportCalls(calls);
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/b1', '/a0'],
      );
      expect(
        _argsOf(calls.last)['routeKey'],
        _argsOf(reports.last)['routeKey'],
      );
    });

    testWidgets(
        'reports only top route for multi-route initialRoute stack',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          initialRoute: '/orders/details',
          routes: <String, WidgetBuilder>{
            '/': (_) => const Text('root'),
            '/orders': (_) => const Text('orders'),
            '/orders/details': (_) => const Text('details'),
          },
        ),
      );
      await tester.pump();

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/orders/details');

      final NavigatorState nav = tester.state(find.byType(Navigator));
      nav.pop();
      await tester.pumpAndSettle();

      final List<MethodCall> afterPop = _reportCalls(calls);
      expect(afterPop, hasLength(2));
      expect(_argsOf(afterPop.last)['screenName'], '/orders');
    });

    testWidgets(
        'reports only top route when Navigator pages add a multi-route stack',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Navigator(
            observers: <NavigatorObserver>[MParticleNavigatorObserver()],
            pages: const <Page<void>>[
              _TestPage(key: ValueKey<String>('home'), name: '/home'),
              _TestPage(key: ValueKey<String>('orders'), name: '/orders'),
              _TestPage(
                key: ValueKey<String>('details'),
                name: '/orders/details',
              ),
            ],
            onPopPage: (Route<dynamic> route, dynamic result) =>
                route.didPop(result),
          ),
        ),
      );
      await tester.pump();

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/orders/details');
    });

    test(
        're-entrant push inside deferred attributesExtractor cancels old pop report',
        () async {
      final MParticleNavigatorObserver nested = MParticleNavigatorObserver();
      final Route<void> details = _pageRoute('/details');
      bool pushDuringExtract = false;
      final MParticleNavigatorObserver root = MParticleNavigatorObserver(
        attributesExtractor: (Route<dynamic> route) {
          if (pushDuringExtract && route.settings.name == '/shell') {
            nested.didPush(details, null);
          }
          return null;
        },
      );
      final Route<void> shell = _pageRoute('/shell');
      final Route<void> fullScreen = _pageRoute('/full-screen');

      root.didPush(shell, null);
      root.didPush(fullScreen, shell);
      calls.clear();

      pushDuringExtract = true;
      root.didPop(fullScreen, shell);
      await Future<void>.delayed(Duration.zero);
      await mp.rokt.selectPlacements(identifier: 'p');

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/details');
      expect(
        _argsOf(calls.last)['routeKey'],
        _argsOf(reports.single)['routeKey'],
      );
    });

    testWidgets(
        'reports top eligible page when initial stack ends with a filtered overlay',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Navigator(
            observers: <NavigatorObserver>[MParticleNavigatorObserver()],
            pages: const <Page<void>>[
              _TestPage(key: ValueKey<String>('home'), name: '/home'),
              _TestPage(key: ValueKey<String>('orders'), name: '/orders'),
              _FakePopupPage(key: ValueKey<String>('overlay')),
            ],
            onPopPage: (Route<dynamic> route, dynamic result) =>
                route.didPop(result),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/orders');
    });

    testWidgets(
        'skips page inserted below visible page and reports it when revealed',
        (WidgetTester tester) async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      Widget buildNav(List<Page<void>> pages) => Directionality(
            textDirection: TextDirection.ltr,
            child: Navigator(
              observers: <NavigatorObserver>[observer],
              pages: pages,
              onPopPage: (Route<dynamic> route, dynamic result) =>
                  route.didPop(result),
            ),
          );

      await tester.pumpWidget(
        buildNav(const <Page<void>>[
          _TestPage(key: ValueKey<String>('onboarding'), name: '/onboarding'),
        ]),
      );
      await tester.pump();

      final String onboardingKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;

      await tester.pumpWidget(
        buildNav(const <Page<void>>[
          _TestPage(key: ValueKey<String>('home'), name: '/home'),
          _TestPage(key: ValueKey<String>('onboarding'), name: '/onboarding'),
        ]),
      );
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(_reportCalls(calls), hasLength(1));
      expect(_argsOf(_reportCalls(calls).single)['screenName'], '/onboarding');
      await mp.rokt.selectPlacements(identifier: 'p-visible');
      expect(_argsOf(calls.last)['routeKey'], onboardingKey);

      await tester.pumpWidget(
        buildNav(const <Page<void>>[
          _TestPage(key: ValueKey<String>('home'), name: '/home'),
        ]),
      );
      await tester.pump();
      await tester.pump(Duration.zero);

      final List<MethodCall> afterPop = _reportCalls(calls);
      expect(afterPop, hasLength(2));
      expect(_argsOf(afterPop.last)['screenName'], '/home');
    });

    testWidgets(
        'skips page inserted below active page covered by a filtered overlay',
        (WidgetTester tester) async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      Widget buildNav(List<Page<void>> pages) => Directionality(
            textDirection: TextDirection.ltr,
            child: Navigator(
              observers: <NavigatorObserver>[observer],
              pages: pages,
              onPopPage: (Route<dynamic> route, dynamic result) =>
                  route.didPop(result),
            ),
          );

      await tester.pumpWidget(
        buildNav(const <Page<void>>[
          _TestPage(key: ValueKey<String>('orders'), name: '/orders'),
          _FakePopupPage(key: ValueKey<String>('overlay')),
        ]),
      );
      await tester.pump();
      await tester.pump(Duration.zero);

      final String ordersKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;

      await tester.pumpWidget(
        buildNav(const <Page<void>>[
          _TestPage(key: ValueKey<String>('home'), name: '/home'),
          _TestPage(key: ValueKey<String>('orders'), name: '/orders'),
          _FakePopupPage(key: ValueKey<String>('overlay')),
        ]),
      );
      await tester.pump();
      await tester.pump(Duration.zero);

      expect(_reportCalls(calls), hasLength(1));
      expect(_argsOf(_reportCalls(calls).single)['screenName'], '/orders');
      await mp.rokt.selectPlacements(identifier: 'p-under-overlay');
      expect(_argsOf(calls.last)['routeKey'], ordersKey);
    });

    testWidgets(
        'throwing nameExtractor lets navigation continue and clears active routeKey',
        (WidgetTester tester) async {
      final DebugPrintCallback originalDebugPrint = debugPrint;
      final List<String?> logs = <String?>[];
      debugPrint = (String? message, {int? wrapWidth}) {
        logs.add(message);
      };
      try {
        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: <NavigatorObserver>[
              MParticleNavigatorObserver(
                nameExtractor: (RouteSettings settings) {
                  if (settings.name == '/bad') {
                    throw StateError('bad route');
                  }
                  return settings.name;
                },
              ),
            ],
            initialRoute: '/home',
            routes: <String, WidgetBuilder>{
              '/home': (_) => const Text('home'),
              '/bad': (_) => const Text('bad-page'),
              '/good': (_) => const Text('good-page'),
            },
          ),
        );
        await tester.pump();
        calls.clear();

        final NavigatorState nav = tester.state(find.byType(Navigator));
        nav.pushNamed('/bad');
        await tester.pumpAndSettle();

        expect(find.text('bad-page'), findsOneWidget);
        expect(_reportCalls(calls), isEmpty);
        expect(
          calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
          hasLength(1),
        );
        expect(logs, hasLength(1));

        await mp.rokt.selectPlacements(identifier: 'p-bad');
        expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);

        nav.pushNamed('/good');
        await tester.pumpAndSettle();

        expect(find.text('good-page'), findsOneWidget);
        expect(_reportCalls(calls), hasLength(1));
        expect(_argsOf(_reportCalls(calls).single)['screenName'], '/good');
      } finally {
        debugPrint = originalDebugPrint;
      }
    });

    testWidgets(
        'throwing attributesExtractor on immediate push lets navigation continue and clears routeKey',
        (WidgetTester tester) async {
      final DebugPrintCallback originalDebugPrint = debugPrint;
      final List<String?> logs = <String?>[];
      debugPrint = (String? message, {int? wrapWidth}) {
        logs.add(message);
      };
      try {
        await tester.pumpWidget(
          MaterialApp(
            navigatorObservers: <NavigatorObserver>[
              MParticleNavigatorObserver(
                attributesExtractor: (Route<dynamic> route) {
                  if (route.settings.name == '/bad-attrs') {
                    throw StateError('bad attributes');
                  }
                  return null;
                },
              ),
            ],
            initialRoute: '/home',
            routes: <String, WidgetBuilder>{
              '/home': (_) => const Text('home'),
              '/bad-attrs': (_) => const Text('bad-attrs-page'),
            },
          ),
        );
        await tester.pump();
        calls.clear();

        final NavigatorState nav = tester.state(find.byType(Navigator));
        nav.pushNamed('/bad-attrs');
        await tester.pumpAndSettle();

        expect(find.text('bad-attrs-page'), findsOneWidget);
        expect(_reportCalls(calls), isEmpty);
        expect(
          calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
          hasLength(1),
        );
        expect(logs, hasLength(1));

        await mp.rokt.selectPlacements(identifier: 'p-bad-attrs');
        expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
      } finally {
        debugPrint = originalDebugPrint;
      }
    });

    testWidgets(
        'reports only top route when pages switch from single page to nested stack',
        (WidgetTester tester) async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      Widget buildNav(List<Page<void>> pages) => Directionality(
            textDirection: TextDirection.ltr,
            child: Navigator(
              observers: <NavigatorObserver>[observer],
              pages: pages,
              onPopPage: (Route<dynamic> route, dynamic result) =>
                  route.didPop(result),
            ),
          );

      await tester.pumpWidget(
        buildNav(const <Page<void>>[
          _TestPage(key: ValueKey<String>('home'), name: '/home'),
        ]),
      );
      await tester.pump();
      calls.clear();

      await tester.pumpWidget(
        buildNav(const <Page<void>>[
          _TestPage(key: ValueKey<String>('a'), name: '/a'),
          _TestPage(key: ValueKey<String>('b'), name: '/b'),
        ]),
      );
      await tester.pump();
      await tester.pump(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(1));
      expect(_argsOf(reports.single)['screenName'], '/b');
    });

    test(
        'deferred clear on second navigator is not skipped by earlier deferred report',
        () async {
      final MParticleNavigatorObserver first = MParticleNavigatorObserver();
      final MParticleNavigatorObserver second = MParticleNavigatorObserver();
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');
      final Route<void> unnamed = _pageRoute(null);
      final Route<void> y = _pageRoute('/y');

      first.didPush(a, null);
      first.didPush(b, a);
      second.didPush(unnamed, null);
      second.didPush(y, unnamed);
      calls.clear();

      first.didPop(b, a);
      second.didPop(y, unnamed);
      await Future<void>.delayed(Duration.zero);
      await mp.rokt.selectPlacements(identifier: 'p');

      expect(
        calls.map((MethodCall c) => c.method).toList(),
        ['reportWrapperRoute', 'clearWrapperRoute', 'roktSelectPlacements'],
      );
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    testWidgets(
        'omits routeKey when deferred attributesExtractor throws while selectPlacements waits',
        (WidgetTester tester) async {
      bool throwOnExtract = false;
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver(
        attributesExtractor: (Route<dynamic> route) {
          if (throwOnExtract && route.settings.name == '/a') {
            throw StateError('bad args');
          }
          return null;
        },
      );
      final Route<void> a = _pageRoute('/a');
      final Route<void> b = _pageRoute('/b');

      observer.didPush(a, null);
      observer.didPush(b, a);
      calls.clear();

      throwOnExtract = true;
      observer.didPop(b, a);
      final Future<void> placement = mp.rokt.selectPlacements(identifier: 'p');
      await placement;
      await tester.pump();

      expect(_reportCalls(calls), isEmpty);
      expect(
        calls.map((MethodCall c) => c.method).toList(),
        ['clearWrapperRoute', 'roktSelectPlacements'],
      );
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    testWidgets(
        'replays pending wrapper route on iOS resume with one post-frame retry',
        (WidgetTester tester) async {
      int replayCalls = 0;
      final Completer<bool> firstReplay = Completer<bool>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          if (call.method == 'reportWrapperRoute') {
            return true;
          }
          if (call.method == 'replayPendingWrapperRoute') {
            replayCalls++;
            if (replayCalls == 1) {
              return firstReplay.future;
            }
            return true;
          }
          return null;
        },
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final MParticleNavigatorObserver observer =
            MParticleNavigatorObserver();
        observer.didPush(_pageRoute('/home'), null);
        await tester.pump();

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(replayCalls, 1);

        firstReplay.complete(false);
        await tester.idle();
        expect(tester.binding.hasScheduledFrame, isTrue);
        await tester.pump();
        expect(replayCalls, 2);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(replayCalls, 2);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets(
        'detaches iOS replay observer on MissingPluginException',
        (WidgetTester tester) async {
      int replayCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          if (call.method == 'reportWrapperRoute') {
            return true;
          }
          if (call.method == 'replayPendingWrapperRoute') {
            replayCalls++;
            throw MissingPluginException('replayPendingWrapperRoute');
          }
          return null;
        },
      );

      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        final MParticleNavigatorObserver observer =
            MParticleNavigatorObserver();
        observer.didPush(_pageRoute('/home'), null);
        await tester.pump();

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(replayCalls, 1);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pump();
        expect(replayCalls, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets(
        'does not invoke replayPendingWrapperRoute on Android resume',
        (WidgetTester tester) async {
      int replayCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          if (call.method == 'reportWrapperRoute') {
            return true;
          }
          if (call.method == 'replayPendingWrapperRoute') {
            replayCalls++;
            return true;
          }
          return null;
        },
      );

      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      observer.didPush(_pageRoute('/home'), null);
      await tester.pump();

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(replayCalls, 0);
    });
  });

  group('MParticleGoRouterListener', () {
    test(
        'reports GoRouter tab switches once and suppresses Page observers',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('tab-0'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      // GoRouter pushes Page-backed routes to its Navigator observers; these
      // must be skipped while the GoRouter listener is active.
      final Route<void> tab0Page =
          _TestPage(key: const ValueKey<String>('tab-0'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> tab1Page =
          _TestPage(key: const ValueKey<String>('tab-1'), name: '/orders')
              .createRoute(_FakeBuildContext());

      observer.didPush(tab0Page, null);
      await mp.rokt.selectPlacements(identifier: 'offer-tab0-first');

      delegate.navigate(
        pageKey: const ValueKey<String>('tab-1'),
        matchedLocation: '/orders',
        fullPath: '/orders',
      );
      observer.didPush(tab1Page, tab0Page);
      await mp.rokt.selectPlacements(identifier: 'offer-tab1');

      // Switching back to an already-built indexedStack tab notifies the
      // delegate without invoking NavigatorObserver.
      delegate.navigate(
        pageKey: const ValueKey<String>('tab-0'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      await mp.rokt.selectPlacements(identifier: 'offer-tab0-again');
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/orders', '/home'],
      );
      final String key0First = _argsOf(reports[0])['routeKey'] as String;
      final String key1 = _argsOf(reports[1])['routeKey'] as String;
      final String key0Again = _argsOf(reports[2])['routeKey'] as String;
      expect(key1, isNot(key0First));
      expect(key0Again, isNot(key1));
      expect(key0Again, isNot(key0First));

      final List<MethodCall> offers = calls
          .where((MethodCall c) => c.method == 'roktSelectPlacements')
          .toList();
      expect(_argsOf(offers[0])['routeKey'], key0First);
      expect(_argsOf(offers[1])['routeKey'], key1);
      expect(_argsOf(offers[2])['routeKey'], key0Again);
    });

    test(
        're-reports underlying tab when popping full-screen GoRouter page over shell',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('tab-1'),
        matchedLocation: '/orders',
        fullPath: '/orders',
      );
      final MParticleNavigatorObserver rootObserver =
          MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> shellPage =
          _TestPage(key: const ValueKey<String>('shell'), name: '/shell')
              .createRoute(_FakeBuildContext());
      final Route<void> fullPage =
          _TestPage(key: const ValueKey<String>('full'), name: '/checkout')
              .createRoute(_FakeBuildContext());
      rootObserver.didPush(shellPage, null);

      delegate.navigate(
        pageKey: const ValueKey<String>('full'),
        matchedLocation: '/checkout',
        fullPath: '/checkout',
      );
      rootObserver.didPush(fullPage, shellPage);
      await mp.rokt.selectPlacements(identifier: 'offer-checkout');

      delegate.navigate(
        pageKey: const ValueKey<String>('tab-1'),
        matchedLocation: '/orders',
        fullPath: '/orders',
      );
      rootObserver.didPop(fullPage, shellPage);
      await mp.rokt.selectPlacements(identifier: 'offer-back-on-tab');
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/orders', '/checkout', '/orders'],
      );
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        isEmpty,
      );
      final List<MethodCall> offers = calls
          .where((MethodCall c) => c.method == 'roktSelectPlacements')
          .toList();
      expect(_argsOf(offers[0])['routeKey'], _argsOf(reports[1])['routeKey']);
      expect(_argsOf(offers[1])['routeKey'], _argsOf(reports[2])['routeKey']);
    });

    test('logs new page view on GoRouter context.replace', () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('cart'),
        matchedLocation: '/cart',
        fullPath: '/cart',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> cartPage =
          _TestPage(key: const ValueKey<String>('cart'), name: '/cart')
              .createRoute(_FakeBuildContext());
      final Route<void> checkoutPage =
          _TestPage(key: const ValueKey<String>('checkout'), name: '/checkout')
              .createRoute(_FakeBuildContext());
      observer.didPush(cartPage, null);

      delegate.navigate(
        pageKey: const ValueKey<String>('cart'),
        matchedLocation: '/checkout',
        fullPath: '/checkout',
      );
      observer.didReplace(oldRoute: cartPage, newRoute: checkoutPage);
      await mp.rokt.selectPlacements(identifier: 'offer-after-replace');
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/cart', '/checkout'],
      );
      final String cartKey = _argsOf(reports[0])['routeKey'] as String;
      final String checkoutKey = _argsOf(reports[1])['routeKey'] as String;
      expect(checkoutKey, isNot(cartKey));
      final MethodCall offer =
          calls.firstWhere((MethodCall c) => c.method == 'roktSelectPlacements');
      expect(_argsOf(offer)['routeKey'], checkoutKey);
    });

    test(
        'logs new page view with pattern name on context.go parameter change',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('product'),
        matchedLocation: '/product/42',
        fullPath: '/product/:id',
      );
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      await mp.rokt.selectPlacements(identifier: 'offer-42');

      delegate.navigate(
        pageKey: const ValueKey<String>('product'),
        matchedLocation: '/product/43',
        fullPath: '/product/:id',
      );
      await mp.rokt.selectPlacements(identifier: 'offer-43');
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(2));
      expect(_argsOf(reports[0])['screenName'], '/product/:id');
      expect(_argsOf(reports[1])['screenName'], '/product/:id');
      final String key42 = _argsOf(reports[0])['routeKey'] as String;
      final String key43 = _argsOf(reports[1])['routeKey'] as String;
      expect(key43, isNot(key42));
      final RegExp opaqueKeyPattern = RegExp(r'^r-[0-9a-f]{16}-\d+$');
      expect(key42, matches(opaqueKeyPattern));
      expect(key43, matches(opaqueKeyPattern));

      final List<MethodCall> offers = calls
          .where((MethodCall c) => c.method == 'roktSelectPlacements')
          .toList();
      expect(_argsOf(offers[0])['routeKey'], key42);
      expect(_argsOf(offers[1])['routeKey'], key43);
    });

    test('distinguishes same product pushed twice and popping back', () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('p-visit-1'),
        matchedLocation: '/product/42',
        fullPath: '/product/:id',
      );
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      await mp.rokt.selectPlacements(identifier: 'offer-first');

      delegate.navigate(
        pageKey: const ValueKey<String>('p-visit-2'),
        matchedLocation: '/product/42',
        fullPath: '/product/:id',
      );
      await mp.rokt.selectPlacements(identifier: 'offer-second');

      delegate.navigate(
        pageKey: const ValueKey<String>('p-visit-1'),
        matchedLocation: '/product/42',
        fullPath: '/product/:id',
      );
      await mp.rokt.selectPlacements(identifier: 'offer-back');
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(reports, hasLength(3));
      final String k1 = _argsOf(reports[0])['routeKey'] as String;
      final String k2 = _argsOf(reports[1])['routeKey'] as String;
      final String k3 = _argsOf(reports[2])['routeKey'] as String;
      expect(k2, isNot(k1));
      expect(k3, isNot(k2));
      expect(k3, isNot(k1));

      final List<MethodCall> offers = calls
          .where((MethodCall c) => c.method == 'roktSelectPlacements')
          .toList();
      expect(_argsOf(offers[0])['routeKey'], k1);
      expect(_argsOf(offers[1])['routeKey'], k2);
      expect(_argsOf(offers[2])['routeKey'], k3);
    });

    test('ignores query-only change and refresh with unchanged visit',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('search'),
        matchedLocation: '/search',
        fullPath: '/search',
      );
      int attributeCalls = 0;
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
        attributesExtractor: () {
          attributeCalls++;
          return const <String, String?>{'section': 'catalog'};
        },
      );
      addTearDown(listener.dispose);

      final String initialKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;

      // Query-only change keeps pageKey and matchedLocation unchanged.
      delegate.notify();
      // Router refresh keeps pageKey and matchedLocation unchanged.
      delegate.notify();
      await mp.rokt.selectPlacements(identifier: 'offer-after-refresh');
      await Future<void>.delayed(Duration.zero);

      expect(_reportCalls(calls), hasLength(1));
      expect(attributeCalls, 1);
      expect(_argsOf(_reportCalls(calls).single)['attributes'], {
        'section': 'catalog',
      });
      final MethodCall offer =
          calls.firstWhere((MethodCall c) => c.method == 'roktSelectPlacements');
      expect(_argsOf(offer)['routeKey'], initialKey);
    });

    test(
        'observer reports Navigator.push over GoRouter page and helper re-reports on close',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('tab-0'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> goRouterPage =
          _TestPage(key: const ValueKey<String>('tab-0'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> pushedPage = _pageRoute('/modal');
      final Route<void> dialog = _FakePopupRoute();

      observer.didPush(goRouterPage, null);
      final String homeKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;

      // PopupRoute over GoRouter page is ignored without re-reporting.
      observer.didPush(dialog, goRouterPage);
      observer.didPop(dialog, goRouterPage);
      await Future<void>.delayed(Duration.zero);
      expect(_reportCalls(calls), hasLength(1));

      observer.didPush(pushedPage, goRouterPage);
      await mp.rokt.selectPlacements(identifier: 'offer-modal');
      final String modalKey =
          _argsOf(_reportCalls(calls).last)['routeKey'] as String;
      expect(modalKey, isNot(homeKey));

      observer.didPop(pushedPage, goRouterPage);
      await mp.rokt.selectPlacements(identifier: 'offer-home-again');
      await Future<void>.delayed(Duration.zero);

      final List<MethodCall> reports = _reportCalls(calls);
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/modal', '/home'],
      );
      expect(_argsOf(reports[2])['routeKey'], homeKey);

      final List<MethodCall> offers = calls
          .where((MethodCall c) => c.method == 'roktSelectPlacements')
          .toList();
      expect(_argsOf(offers[0])['routeKey'], modalKey);
      expect(_argsOf(offers[1])['routeKey'], homeKey);
      expect(
        calls.map((MethodCall c) => c.method).toList(),
        [
          'reportWrapperRoute',
          'reportWrapperRoute',
          'roktSelectPlacements',
          'reportWrapperRoute',
          'roktSelectPlacements',
        ],
      );
    });

    test(
        're-reports GoRouter page when unnamed Navigator.push closes and ignores duplicate after GoRouter navigation',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> goRouterPage =
          _TestPage(key: const ValueKey<String>('home'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> unnamedPush = _pageRoute(null);
      final Route<void> namedPush = _pageRoute('/modal');

      observer.didPush(goRouterPage, null);
      observer.didPush(unnamedPush, goRouterPage);
      await mp.rokt.selectPlacements(identifier: 'offer-unnamed');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);

      observer.didRemove(unnamedPush, goRouterPage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/home'],
      );

      // If GoRouter navigates while a Navigator.push route is open, removing
      // that route does not log the new GoRouter page twice.
      observer.didPush(namedPush, goRouterPage);
      delegate.navigate(
        pageKey: const ValueKey<String>('other'),
        matchedLocation: '/other',
        fullPath: '/other',
      );
      final Route<void> otherPage =
          _TestPage(key: const ValueKey<String>('other'), name: '/other')
              .createRoute(_FakeBuildContext());
      observer.didRemove(namedPush, otherPage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/home', '/modal', '/other'],
      );
    });

    test(
        're-reports GoRouter page when Navigator.push is replaced with a Page route',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> goRouterPage =
          _TestPage(key: const ValueKey<String>('home'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> pushed = _pageRoute('/modal');
      observer.didPush(goRouterPage, null);
      observer.didPush(pushed, goRouterPage);
      observer.didReplace(oldRoute: pushed, newRoute: goRouterPage);
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/modal', '/home'],
      );
    });

    test(
        'treats throwing router.state as untracked with own key and no page view',
        () async {
      final DebugPrintCallback originalDebugPrint = debugPrint;
      final List<String> printed = <String>[];
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) {
          printed.add(message);
        }
      };
      addTearDown(() => debugPrint = originalDebugPrint);

      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final String homeKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;
      final Route<void> errorPage =
          _TestPage(key: const ValueKey<String>('error'), name: '/missing')
              .createRoute(_FakeBuildContext());

      delegate.navigateThrowing(StateError('unknown /missing?user=example'));
      observer.didPush(errorPage, null);
      await mp.rokt.selectPlacements(identifier: 'offer-unknown');

      expect(_reportCalls(calls), hasLength(1));
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );
      expect(printed, isEmpty);

      final String unknownKey = _argsOf(calls.last)['routeKey'] as String;
      expect(unknownKey, isNotEmpty);
      expect(unknownKey, isNot(homeKey));

      // Popping a Navigator.push route back to the unknown URL logs no page
      // view and keeps an untracked key.
      final Route<void> modal = _pageRoute('/modal');
      observer.didPush(modal, errorPage);
      final String modalKey =
          _argsOf(_reportCalls(calls).last)['routeKey'] as String;
      observer.didPop(modal, errorPage);
      await mp.rokt.selectPlacements(identifier: 'offer-unknown-again');
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/modal'],
      );
      final String unknownKeyAfterPop =
          _argsOf(calls.last)['routeKey'] as String;
      expect(unknownKeyAfterPop, isNotEmpty);
      expect(unknownKeyAfterPop, isNot(homeKey));
      expect(unknownKeyAfterPop, isNot(modalKey));

      // Navigating to a valid URL recovers normally.
      delegate.navigate(
        pageKey: const ValueKey<String>('details'),
        matchedLocation: '/details',
        fullPath: '/details',
      );
      await mp.rokt.selectPlacements(identifier: 'offer-details');
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/modal', '/details'],
      );
      expect(
        _argsOf(calls.last)['routeKey'],
        _argsOf(_reportCalls(calls).last)['routeKey'],
      );
    });

    test(
        'treats blank name as untracked with own key and deduplicates on refresh',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('unnamed'),
        matchedLocation: '/unnamed',
        fullPath: null,
      );
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      await mp.rokt.selectPlacements(identifier: 'offer-1');
      final String unnamedKey = _argsOf(calls.last)['routeKey'] as String;
      expect(unnamedKey, isNotEmpty);
      expect(_reportCalls(calls), isEmpty);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );

      delegate.notify();
      await mp.rokt.selectPlacements(identifier: 'offer-2');
      expect(_argsOf(calls.last)['routeKey'], unnamedKey);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );

      // Whitespace-only names are also treated as untracked with their own key.
      delegate.navigate(
        pageKey: const ValueKey<String>('blank'),
        matchedLocation: '/blank',
        fullPath: '   ',
      );
      await mp.rokt.selectPlacements(identifier: 'offer-blank');
      final String blankKey = _argsOf(calls.last)['routeKey'] as String;
      expect(blankKey, isNotEmpty);
      expect(blankKey, isNot(unnamedKey));
      expect(_reportCalls(calls), isEmpty);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(2),
      );
    });

    test(
        'popping Page above imperative route reports it and second navigator pop does not drop GoRouter return',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver navA = MParticleNavigatorObserver();
      final MParticleNavigatorObserver navB = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> goRouterPage =
          _TestPage(key: const ValueKey<String>('home'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> imperativeA = _pageRoute('/imp-a');
      final Route<void> imperativeB = _pageRoute('/imp-b');
      final Route<void> modal = _pageRoute('/modal');

      // Two navigators popping concurrently keep the GoRouter return report.
      navA.didPush(goRouterPage, null);
      navA.didPush(modal, goRouterPage);
      navB.didPush(imperativeA, null);
      navB.didPush(imperativeB, imperativeA);
      calls.clear();

      navA.didPop(modal, goRouterPage);
      navB.didPop(imperativeB, imperativeA);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home', '/imp-a'],
      );

      // Popping a Page above an imperative route restores the imperative route.
      calls.clear();
      navA.didPush(goRouterPage, imperativeA);
      navA.didPop(goRouterPage, imperativeA);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/imp-a'],
      );
    });

    testWidgets(
        'routeKey is live synchronously when page initState requests an offer',
        (WidgetTester tester) async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: AnimatedBuilder(
            animation: delegate,
            builder: (BuildContext context, _) {
              return Navigator(
                observers: <NavigatorObserver>[MParticleNavigatorObserver()],
                pages: <Page<void>>[
                  _WidgetTestPage(
                    key: delegate.pageKey,
                    name: delegate.fullPath,
                    child: _OfferInInitStateWidget(
                      key: delegate.pageKey,
                      sdk: mp,
                      placementId: 'init-${delegate.matchedLocation}',
                    ),
                  ),
                ],
                onPopPage: (Route<dynamic> route, dynamic result) =>
                    route.didPop(result),
              );
            },
          ),
        ),
      );
      await tester.pump();

      delegate.navigate(
        pageKey: const ValueKey<String>('details'),
        matchedLocation: '/details',
        fullPath: '/details',
      );
      await tester.pump();

      final List<String> methods =
          calls.map((MethodCall c) => c.method).toList();
      expect(methods, [
        'reportWrapperRoute',
        'roktSelectPlacements',
        'reportWrapperRoute',
        'roktSelectPlacements',
      ]);
      expect(_argsOf(calls[0])['screenName'], '/home');
      expect(_argsOf(calls[1])['routeKey'], _argsOf(calls[0])['routeKey']);
      expect(_argsOf(calls[2])['screenName'], '/details');
      expect(_argsOf(calls[3])['routeKey'], _argsOf(calls[2])['routeKey']);
      expect(
        _argsOf(calls[2])['routeKey'],
        isNot(_argsOf(calls[0])['routeKey']),
      );
    });

    test(
        'dispose is idempotent and clears only its own active routeKey',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );

      final Route<void> pushed = _pageRoute('/modal');
      observer.didPush(pushed, null);
      final String modalKey =
          _argsOf(_reportCalls(calls).last)['routeKey'] as String;

      // Disposing while a Navigator.push route is active must not clear it.
      listener.dispose();
      listener.dispose();
      await mp.rokt.selectPlacements(identifier: 'offer-modal');
      expect(_argsOf(calls.last)['routeKey'], modalKey);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        isEmpty,
      );

      // Disposing while owning the active route clears it once.
      final MParticleGoRouterListener owned = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      owned.dispose();
      owned.dispose();
      await mp.rokt.selectPlacements(identifier: 'offer-after-dispose');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );
    });

    test(
        'closing imperative route after dispose restores observer reporting for Page route',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );

      final Route<void> goRouterPage =
          _TestPage(key: const ValueKey<String>('home'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> pushed = _pageRoute('/modal');
      observer.didPush(goRouterPage, null);
      observer.didPush(pushed, goRouterPage);
      calls.clear();

      listener.dispose();
      observer.didPop(pushed, goRouterPage);
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls).map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home'],
      );
    });

    test(
        'skips GoRouter popup Page visits without clearing and keeps underlying route key',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
        shouldTrack: () => delegate.fullPath != '/dialog',
      );
      addTearDown(listener.dispose);

      final Route<void> homePage =
          _TestPage(key: const ValueKey<String>('home'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> dialogPage =
          const _FakePopupPage(key: ValueKey<String>('dialog'))
              .createRoute(_FakeBuildContext());

      observer.didPush(homePage, null);
      final String homeKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;

      delegate.navigate(
        pageKey: const ValueKey<String>('dialog'),
        matchedLocation: '/dialog',
        fullPath: '/dialog',
      );
      observer.didPush(dialogPage, homePage);
      await mp.rokt.selectPlacements(identifier: 'offer-in-dialog');

      expect(_reportCalls(calls), hasLength(1));
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        isEmpty,
      );
      expect(_argsOf(calls.last)['routeKey'], homeKey);

      // Popping an imperative route back onto the still-open skipped dialog
      // restores the saved underlying /home page and key rather than /dialog.
      final Route<void> modal = _pageRoute('/modal');
      observer.didPush(modal, dialogPage);
      observer.didPop(modal, dialogPage);
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/home', '/modal', '/home'],
      );
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        isEmpty,
      );
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], homeKey);

      // Closing the dialog back to /home keeps homeKey and logs no duplicate.
      delegate.navigate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      observer.didPop(dialogPage, homePage);
      await mp.rokt.selectPlacements(identifier: 'offer-after-dialog');

      expect(_reportCalls(calls), hasLength(3));
      expect(_argsOf(calls.last)['routeKey'], homeKey);

      // A throwing router state still clears and assigns a fresh opaque key.
      delegate.navigateThrowing(StateError('unknown'));
      await mp.rokt.selectPlacements(identifier: 'offer-unknown');
      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        hasLength(1),
      );
      final Object? unknownKey = _argsOf(calls.last)['routeKey'];
      expect(unknownKey, isA<String>());
      expect(unknownKey, isNotEmpty);
      expect(unknownKey, isNot(homeKey));
    });

    test(
        'starting on skipped dialog does not crash when closing imperative route',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('dialog'),
        matchedLocation: '/dialog',
        fullPath: '/dialog',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
        shouldTrack: () => delegate.fullPath != '/dialog',
      );
      addTearDown(listener.dispose);

      final Route<void> dialogPage =
          const _FakePopupPage(key: ValueKey<String>('dialog'))
              .createRoute(_FakeBuildContext());
      final Route<void> modal = _pageRoute('/modal');
      observer.didPush(dialogPage, null);
      observer.didPush(modal, dialogPage);
      observer.didPop(modal, dialogPage);
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/modal'],
      );
    });

    test(
        'creating a second listener detaches the first so pages log once',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener first = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      final MParticleGoRouterListener second = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(first.dispose);
      addTearDown(second.dispose);

      expect(
        calls.where((MethodCall c) => c.method == 'clearWrapperRoute'),
        isEmpty,
      );
      calls.clear();

      delegate.navigate(
        pageKey: const ValueKey<String>('details'),
        matchedLocation: '/details',
        fullPath: '/details',
      );
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/details'],
      );

      // Disposing the replaced first listener must not disturb the active one.
      first.dispose();
      delegate.navigate(
        pageKey: const ValueKey<String>('settings'),
        matchedLocation: '/settings',
        fullPath: '/settings',
      );
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/details', '/settings'],
      );

      // Disposing the second listener restores observer reporting without
      // resurrecting the first listener.
      final Route<void> settingsPage =
          _TestPage(key: const ValueKey<String>('settings'), name: '/settings')
              .createRoute(_FakeBuildContext());
      final Route<void> modal = _pageRoute('/modal');
      observer.didPush(settingsPage, null);
      observer.didPush(modal, settingsPage);
      calls.clear();
      second.dispose();
      observer.didPop(modal, settingsPage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/settings'],
      );
    });

    test(
        'popping one pushed route and pushing another in the same frame skips the GoRouter page below',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('home'),
        matchedLocation: '/home',
        fullPath: '/home',
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> homePage =
          _TestPage(key: const ValueKey<String>('home'), name: '/home')
              .createRoute(_FakeBuildContext());
      final Route<void> modalA = _pageRoute('/modal-a');
      final Route<void> modalB = _pageRoute('/modal-b');
      final Route<void> modalC = _pageRoute('/modal-c');

      observer.didPush(homePage, null);
      observer.didPush(modalA, homePage);
      calls.clear();

      observer.didPop(modalA, homePage);
      observer.didPush(modalB, homePage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/modal-b'],
      );

      // Same-frame didReplace back to GoRouter followed by push also skips /home.
      calls.clear();
      observer.didReplace(oldRoute: modalB, newRoute: homePage);
      observer.didPush(modalC, homePage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/modal-c'],
      );

      // Same-frame pop followed by GoRouter navigation also skips /home.
      calls.clear();
      observer.didPop(modalC, homePage);
      delegate.navigate(
        pageKey: const ValueKey<String>('details'),
        matchedLocation: '/details',
        fullPath: '/details',
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/details'],
      );

      // A standalone pop back to the GoRouter page still re-reports it.
      calls.clear();
      final Route<void> detailsPage =
          _TestPage(key: const ValueKey<String>('details'), name: '/details')
              .createRoute(_FakeBuildContext());
      final Route<void> modalD = _pageRoute('/modal-d');
      observer.didPush(detailsPage, null);
      observer.didPush(modalD, detailsPage);
      calls.clear();
      observer.didPop(modalD, detailsPage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/details'],
      );
    });

    test(
        'reportRoute works inside a GoRouter page and survives modal and route returns',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('tabs'),
        matchedLocation: '/tabs',
        fullPath: null,
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      final Route<void> tabsPage =
          _TestPage(key: const ValueKey<String>('tabs'), name: null)
              .createRoute(_FakeBuildContext());
      observer.didPush(tabsPage, null);

      expect(await mp.reportRoute('Tab Home', attributes: {'idx': '0'}), isTrue);
      // Tapping the current tab again logs nothing.
      expect(await mp.reportRoute('Tab Home', attributes: {'idx': '0'}), isFalse);
      final String tabHomeKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;

      expect(await mp.reportRoute('Tab Orders'), isTrue);
      final String tabOrdersKey =
          _argsOf(_reportCalls(calls).last)['routeKey'] as String;
      expect(tabOrdersKey, isNot(tabHomeKey));

      // An imperative page pushed over the GoRouter tab page closes back to
      // the remembered tab rather than clearing or logging a container name.
      final Route<void> modal = _pageRoute('/modal');
      observer.didPush(modal, tabsPage);
      // Calling reportRoute inside the modal must not overwrite the GoRouter tab.
      expect(await mp.reportRoute('Modal Tab'), isTrue);
      observer.didPop(modal, tabsPage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['Tab Home', 'Tab Orders', '/modal', 'Modal Tab', 'Tab Orders'],
      );
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], tabOrdersKey);

      // Pushing a GoRouter page and popping back re-reports the remembered tab
      // with a new visit routeKey.
      delegate.navigate(
        pageKey: const ValueKey<String>('details'),
        matchedLocation: '/details',
        fullPath: '/details',
      );
      final Route<void> detailsPage =
          _TestPage(key: const ValueKey<String>('details'), name: '/details')
              .createRoute(_FakeBuildContext());
      observer.didPush(detailsPage, tabsPage);
      delegate.navigate(
        pageKey: const ValueKey<String>('tabs'),
        matchedLocation: '/tabs',
        fullPath: null,
      );
      observer.didPop(detailsPage, tabsPage);
      await Future<void>.delayed(Duration.zero);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        [
          'Tab Home',
          'Tab Orders',
          '/modal',
          'Modal Tab',
          'Tab Orders',
          '/details',
          'Tab Orders',
        ],
      );
      expect(
        _argsOf(_reportCalls(calls).last)['routeKey'],
        isNot(tabOrdersKey),
      );
    });

    test(
        'closing a skipped GoRouter dialog preserves the underlying remembered tab',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('tabs'),
        matchedLocation: '/tabs',
        fullPath: null,
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
        shouldTrack: () => delegate.fullPath != '/dialog',
      );
      addTearDown(listener.dispose);

      final Route<void> tabsPage =
          _TestPage(key: const ValueKey<String>('tabs'), name: null)
              .createRoute(_FakeBuildContext());
      final Route<void> dialogPage =
          const _FakePopupPage(key: ValueKey<String>('dialog'))
              .createRoute(_FakeBuildContext());

      observer.didPush(tabsPage, null);
      expect(await mp.reportRoute('Tab Home'), isTrue);

      delegate.navigate(
        pageKey: const ValueKey<String>('dialog'),
        matchedLocation: '/dialog',
        fullPath: '/dialog',
      );
      observer.didPush(dialogPage, tabsPage);
      delegate.navigate(
        pageKey: const ValueKey<String>('tabs'),
        matchedLocation: '/tabs',
        fullPath: null,
      );
      observer.didPop(dialogPage, tabsPage);

      // Returning via a GoRouter navigation still remembers Tab Home.
      delegate.navigate(
        pageKey: const ValueKey<String>('details'),
        matchedLocation: '/details',
        fullPath: '/details',
      );
      delegate.navigate(
        pageKey: const ValueKey<String>('tabs'),
        matchedLocation: '/tabs',
        fullPath: null,
      );
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['Tab Home', '/details', 'Tab Home'],
      );
    });

    test(
        'logs later GoRouter pages by name after reportRoute when visit returns null',
        () async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('a'),
        matchedLocation: '/a',
        fullPath: '/a',
      );
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: () => null,
      );
      addTearDown(listener.dispose);

      expect(await mp.reportRoute('tab-b'), isTrue);

      delegate.navigate(
        pageKey: const ValueKey<String>('b'),
        matchedLocation: '/b',
        fullPath: '/b',
      );
      delegate.navigate(
        pageKey: const ValueKey<String>('c'),
        matchedLocation: '/c',
        fullPath: '/c',
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/a', 'tab-b', '/b', '/c'],
      );
    });

    testWidgets(
        'reopening a GoRouter page after a deep-link launch logs its own name instead of a stale tab',
        (WidgetTester tester) async {
      final _FakeGoRouterDelegate delegate = _FakeGoRouterDelegate(
        pageKey: const ValueKey<String>('detail'),
        matchedLocation: '/list/detail',
        fullPath: '/list/detail',
      );
      final MParticleGoRouterListener listener = MParticleGoRouterListener(
        routerDelegate: delegate,
        name: delegate.name,
        visit: delegate.visit,
      );
      addTearDown(listener.dispose);

      List<Page<void>> pages = <Page<void>>[
        const _WidgetTestPage(
          key: ValueKey<String>('list'),
          name: '/list',
          child: Text('list'),
        ),
        const _WidgetTestPage(
          key: ValueKey<String>('detail'),
          name: 'detail',
          child: Text('detail'),
        ),
      ];
      late StateSetter setPages;

      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) {
              setPages = setState;
              return Navigator(
                observers: <NavigatorObserver>[MParticleNavigatorObserver()],
                pages: pages,
                onPopPage: (Route<dynamic> route, dynamic result) =>
                    route.didPop(result),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pop back to /list (delegate notifies before Navigator removes /detail).
      delegate.navigate(
        pageKey: const ValueKey<String>('list'),
        matchedLocation: '/list',
        fullPath: '/list',
      );
      setPages(() {
        pages = <Page<void>>[
          const _WidgetTestPage(
            key: ValueKey<String>('list'),
            name: '/list',
            child: Text('list'),
          ),
        ];
      });
      await tester.pumpAndSettle();

      expect(await mp.reportRoute('Tab B'), isTrue);

      // Push /details over the still-mounted /list and pop back: restores Tab B.
      delegate.navigate(
        pageKey: const ValueKey<String>('details'),
        matchedLocation: '/details',
        fullPath: '/details',
      );
      setPages(() {
        pages = <Page<void>>[
          const _WidgetTestPage(
            key: ValueKey<String>('list'),
            name: '/list',
            child: Text('list'),
          ),
          const _WidgetTestPage(
            key: ValueKey<String>('details'),
            name: '/details',
            child: Text('details'),
          ),
        ];
      });
      await tester.pumpAndSettle();
      delegate.navigate(
        pageKey: const ValueKey<String>('list'),
        matchedLocation: '/list',
        fullPath: '/list',
      );
      setPages(() {
        pages = <Page<void>>[
          const _WidgetTestPage(
            key: ValueKey<String>('list'),
            name: '/list',
            child: Text('list'),
          ),
        ];
      });
      await tester.pumpAndSettle();
      expect(_argsOf(_reportCalls(calls).last)['screenName'], 'Tab B');

      // Leave /list completely so its route is unmounted, then reopen it.
      delegate.navigate(
        pageKey: const ValueKey<String>('other'),
        matchedLocation: '/other',
        fullPath: '/other',
      );
      setPages(() {
        pages = <Page<void>>[
          const _WidgetTestPage(
            key: ValueKey<String>('other'),
            name: '/other',
            child: Text('other'),
          ),
        ];
      });
      await tester.pumpAndSettle();

      delegate.navigate(
        pageKey: const ValueKey<String>('list'),
        matchedLocation: '/list',
        fullPath: '/list',
      );
      setPages(() {
        pages = <Page<void>>[
          const _WidgetTestPage(
            key: ValueKey<String>('list'),
            name: '/list',
            child: Text('list'),
          ),
        ];
      });
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        [
          '/list/detail',
          '/list',
          'Tab B',
          '/details',
          'Tab B',
          '/other',
          '/list',
        ],
      );
    });
  });

  group('reportRoute and nested Navigator', () {
    test(
        'deduplicates repeated tab name, skips manual latch, and restores tab after modal pop',
        () async {
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> tabsContainer = _pageRoute(null);
      observer.didPush(tabsContainer, null);
      calls.clear();

      expect(await mp.reportRoute('   '), isFalse);
      final Map<String, String?> attrs = <String, String?>{'tab': 'feed'};
      expect(await mp.reportRoute('/feed', attributes: attrs), isTrue);
      attrs['tab'] = 'mutated';
      expect(await mp.reportRoute('/feed'), isFalse);

      final String feedKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;
      expect(_argsOf(_reportCalls(calls).single)['attributes'], {'tab': 'feed'});
      expect(
        calls.where((MethodCall c) => c.method == 'logScreenEvent'),
        isEmpty,
      );

      await mp.rokt.selectPlacements(identifier: 'offer-feed');
      expect(_argsOf(calls.last)['routeKey'], feedKey);

      final Route<void> details = _pageRoute('/details');
      observer.didPush(details, tabsContainer);
      observer.didPop(details, tabsContainer);
      await Future<void>.delayed(Duration.zero);

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/feed', '/details', '/feed'],
      );
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], feedKey);
      expect(_argsOf(_reportCalls(calls).last)['attributes'], {'tab': 'feed'});

      expect(await mp.reportRoute('/profile'), isTrue);
      final String profileKey =
          _argsOf(_reportCalls(calls).last)['routeKey'] as String;
      expect(profileKey, isNot(feedKey));
    });

    test(
        'reports route without observers and deduplicates repeats',
        () async {
      expect(await mp.reportRoute('/tab-a'), isTrue);
      expect(await mp.reportRoute('/tab-a'), isFalse);
      expect(await mp.reportRoute('/tab-b'), isTrue);
      await mp.rokt.selectPlacements(identifier: 'offer-b');

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/tab-a', '/tab-b'],
      );
      expect(
        _argsOf(calls.last)['routeKey'],
        _argsOf(_reportCalls(calls).last)['routeKey'],
      );
    });

    test(
        'reportRoute allows retrying the same screen name after native rejection',
        () async {
      bool accept = false;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          return call.method == 'reportWrapperRoute' ? accept : null;
        },
      );

      expect(await mp.reportRoute('/tab-a'), isFalse);
      accept = true;
      expect(await mp.reportRoute('/tab-a'), isTrue);
      expect(await mp.reportRoute('/tab-a'), isFalse);
      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/tab-a', '/tab-a'],
      );
    });

    test(
        'offer has no routeKey when native refuses a replacement tab',
        () async {
      bool accept = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          return call.method == 'reportWrapperRoute' ? accept : null;
        },
      );

      expect(await mp.reportRoute('/tab-a'), isTrue);
      accept = false;
      expect(await mp.reportRoute('/tab-b'), isFalse);
      await mp.rokt.selectPlacements(identifier: 'offer-after-refusal');

      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last).containsKey('routeKey'), isFalse);
    });

    testWidgets(
        'unnamed nested Navigator container logs once and restores last nested page',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> nestedKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          initialRoute: '/home',
          routes: <String, WidgetBuilder>{
            '/home': (_) => const Text('home'),
          },
        ),
      );
      await tester.pump();
      final String homeKey =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;
      calls.clear();

      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => Navigator(
              key: nestedKey,
              observers: <NavigatorObserver>[MParticleNavigatorObserver()],
              initialRoute: 'step-1',
              onGenerateRoute: (RouteSettings settings) =>
                  MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => _OfferInInitStateWidget(
                  sdk: mp,
                  placementId: 'offer-${settings.name}',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['step-1'],
      );
      final String step1Key =
          _argsOf(_reportCalls(calls).single)['routeKey'] as String;
      expect(calls.last.method, 'roktSelectPlacements');
      expect(
        _argsOf(calls.last)['routeKey'],
        step1Key,
      );

      unawaited(nestedKey.currentState!.pushNamed('step-2'));
      await tester.pumpAndSettle();
      final String step2Key =
          _argsOf(_reportCalls(calls).last)['routeKey'] as String;

      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/help'),
            builder: (_) => const Text('help'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      rootKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['step-1', 'step-2', '/help', 'step-2'],
      );
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], step2Key);

      nestedKey.currentState!.pop();
      await tester.pumpAndSettle();
      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/faq'),
            builder: (_) => const Text('faq'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      rootKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        [
          'step-1',
          'step-2',
          '/help',
          'step-2',
          'step-1',
          '/faq',
          'step-1',
        ],
      );
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], step1Key);

      rootKey.currentState!.pop();
      await tester.pumpAndSettle();
      expect(_argsOf(_reportCalls(calls).last)['screenName'], '/home');
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], homeKey);
    });

    testWidgets(
        'deep link over home page with nested Navigator restores deep-linked route after pop',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          initialRoute: '/product',
          routes: <String, WidgetBuilder>{
            '/': (_) => Navigator(
                  observers: <NavigatorObserver>[MParticleNavigatorObserver()],
                  onGenerateInitialRoutes: (NavigatorState _, String __) =>
                      <Route<dynamic>>[
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: '/home-tab'),
                      builder: (_) => const Text('home-tab'),
                    ),
                  ],
                ),
            '/product': (_) => const Text('product'),
          },
        ),
      );
      await tester.pumpAndSettle();

      final MethodCall productLaunch = _reportCalls(calls).firstWhere(
        (MethodCall c) => _argsOf(c)['screenName'] == '/product',
      );
      final String productKey = _argsOf(productLaunch)['routeKey'] as String;
      calls.clear();

      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/reviews'),
            builder: (_) => const Text('reviews'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      rootKey.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-product');

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/reviews', '/product'],
      );
      expect(_argsOf(_reportCalls(calls).last)['routeKey'], productKey);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], productKey);
    });

    testWidgets(
        'hidden home page nested Navigator does not overwrite deep-link route at launch',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> nestedKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          initialRoute: '/product',
          routes: <String, WidgetBuilder>{
            '/': (_) => Navigator(
                  key: nestedKey,
                  observers: <NavigatorObserver>[MParticleNavigatorObserver()],
                  onGenerateInitialRoutes: (NavigatorState _, String __) =>
                      <Route<dynamic>>[
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: '/home-tab'),
                      builder: (_) => const Text('home-tab'),
                    ),
                  ],
                ),
            '/product': (_) => const Text('product'),
          },
        ),
      );
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-launch');

      final List<MethodCall> launchReports = _reportCalls(calls);
      expect(
        launchReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/product'],
      );
      final String productKey =
          _argsOf(launchReports.single)['routeKey'] as String;
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], productKey);

      calls.clear();
      rootKey.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-home');

      final List<MethodCall> homeReports = _reportCalls(calls);
      expect(
        homeReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/'],
      );
      final String homeKey = _argsOf(homeReports.single)['routeKey'] as String;
      expect(homeKey, isNot(productKey));
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], homeKey);

      calls.clear();
      unawaited(
        nestedKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/home-detail'),
            builder: (_) => const Text('home-detail'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/home-detail'],
      );
    });

    testWidgets(
        'nested Navigator inside popup keeps reporting beneath a second popup',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> nestedKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          home: const Text('home'),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(
        rootKey.currentState!.push(
          _FakePopupRoute(
            child: Navigator(
              key: nestedKey,
              observers: <NavigatorObserver>[MParticleNavigatorObserver()],
              onGenerateInitialRoutes: (NavigatorState _, String __) =>
                  <Route<dynamic>>[
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/dialog-home'),
                  builder: (_) => const Text('dialog-home'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(rootKey.currentState!.push(_FakePopupRoute()));
      await tester.pumpAndSettle();
      calls.clear();

      unawaited(
        nestedKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/dialog-child'),
            builder: (_) => const Text('dialog-child'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/dialog-child'],
      );
    });

    testWidgets(
        'nested Navigator keeps reporting under observed parent popup',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> nestedKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          home: Navigator(
            key: nestedKey,
            observers: <NavigatorObserver>[MParticleNavigatorObserver()],
            onGenerateInitialRoutes: (NavigatorState _, String __) =>
                <Route<dynamic>>[
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/home-tab'),
                builder: (_) => const Text('home-tab'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(rootKey.currentState!.push(_FakePopupRoute()));
      await tester.pumpAndSettle();
      calls.clear();

      unawaited(
        nestedKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/home-under-observed-popup'),
            builder: (_) => const Text('home-under-observed-popup'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/home-under-observed-popup'],
      );
    });

    testWidgets(
        'hidden unnamed child preserves container manual reportRoute on reveal',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> nestedKey = GlobalKey<NavigatorState>();
      final ValueNotifier<bool> showNested = ValueNotifier<bool>(false);
      addTearDown(showNested.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          home: ValueListenableBuilder<bool>(
            valueListenable: showNested,
            builder: (BuildContext _, bool visible, Widget? __) => visible
                ? Navigator(
                    key: nestedKey,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: null),
                        builder: (_) => const Text('unnamed-child'),
                      ),
                    ],
                  )
                : const Text('home'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(await mp.reportRoute('/manual-tab'), isTrue);
      final String manualKey =
          _argsOf(_reportCalls(calls).last)['routeKey'] as String;

      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/product'),
            builder: (_) => const Text('product'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      showNested.value = true;
      await tester.pumpAndSettle();

      calls.clear();
      rootKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/manual-tab'],
      );
      expect(_argsOf(_reportCalls(calls).single)['routeKey'], manualKey);
    });

    testWidgets(
        'hidden sibling Navigators under cover log root route on reveal',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final ValueNotifier<bool> showSibling = ValueNotifier<bool>(false);
      addTearDown(showSibling.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          initialRoute: '/product',
          routes: <String, WidgetBuilder>{
            '/': (_) => Column(
                  children: <Widget>[
                    Expanded(
                      child: Navigator(
                        observers: <NavigatorObserver>[
                          MParticleNavigatorObserver(),
                        ],
                        onGenerateInitialRoutes:
                            (NavigatorState _, String __) => <Route<dynamic>>[
                          MaterialPageRoute<void>(
                            settings: const RouteSettings(name: '/first-tab'),
                            builder: (_) => const Text('first-tab'),
                          ),
                        ],
                      ),
                    ),
                    ValueListenableBuilder<bool>(
                      valueListenable: showSibling,
                      builder: (BuildContext _, bool visible, Widget? __) =>
                          visible
                              ? Expanded(
                                  child: Navigator(
                                    observers: <NavigatorObserver>[
                                      MParticleNavigatorObserver(),
                                    ],
                                    onGenerateInitialRoutes:
                                        (NavigatorState _, String __) =>
                                            <Route<dynamic>>[
                                      MaterialPageRoute<void>(
                                        settings:
                                            const RouteSettings(name: null),
                                        builder: (_) =>
                                            const Text('sibling-unnamed'),
                                      ),
                                    ],
                                  ),
                                )
                              : const SizedBox.shrink(),
                    ),
                  ],
                ),
            '/product': (_) => const Text('product'),
          },
        ),
      );
      await tester.pumpAndSettle();

      showSibling.value = true;
      await tester.pumpAndSettle();

      calls.clear();
      rootKey.currentState!.pop();
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/'],
      );
    });

    testWidgets(
        'nested Navigator keeps reporting under parent popup when parent has no observer',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> nestedKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          home: Navigator(
            key: nestedKey,
            observers: <NavigatorObserver>[MParticleNavigatorObserver()],
            onGenerateInitialRoutes: (NavigatorState _, String __) =>
                <Route<dynamic>>[
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: '/home-tab'),
                builder: (_) => const Text('home-tab'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      unawaited(rootKey.currentState!.push(_FakePopupRoute()));
      await tester.pumpAndSettle();
      calls.clear();

      unawaited(
        nestedKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/home-under-popup'),
            builder: (_) => const Text('home-under-popup'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        _reportCalls(calls)
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/home-under-popup'],
      );
    });

    testWidgets(
        'hidden tab Navigator in IndexedStack stays off active route at launch and return',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => IndexedStack(
              index: 0,
              children: <Widget>[
                Navigator(
                  observers: <NavigatorObserver>[MParticleNavigatorObserver()],
                  onGenerateInitialRoutes: (NavigatorState _, String __) =>
                      <Route<dynamic>>[
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: '/tab-1'),
                      builder: (_) => const Text('tab-1'),
                    ),
                  ],
                ),
                Navigator(
                  observers: <NavigatorObserver>[MParticleNavigatorObserver()],
                  onGenerateInitialRoutes: (NavigatorState _, String __) =>
                      <Route<dynamic>>[
                    MaterialPageRoute<void>(
                      settings: const RouteSettings(name: '/tab-2'),
                      builder: (_) => const Text('tab-2'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-launch');

      final List<MethodCall> launchReports = _reportCalls(calls);
      expect(
        launchReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      final String tab1Key =
          _argsOf(launchReports.single)['routeKey'] as String;
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], tab1Key);

      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/details'),
            builder: (_) => const Text('details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      rootKey.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-return');

      final List<MethodCall> returnReports = _reportCalls(calls);
      expect(
        returnReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      expect(_argsOf(returnReports.single)['routeKey'], tab1Key);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], tab1Key);
    });

    testWidgets(
        'tab switch and push in same handler reports pushed route',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> tab2Key = GlobalKey<NavigatorState>();
      final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);
      addTearDown(tabIndex.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: tabIndex,
              builder: (BuildContext _, int index, Widget? __) => IndexedStack(
                index: index,
                children: <Widget>[
                  Navigator(
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-1'),
                        builder: (_) => const Text('tab-1'),
                      ),
                    ],
                  ),
                  Navigator(
                    key: tab2Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-2'),
                        builder: (_) => const Text('tab-2'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tabIndex.value = 1;
      unawaited(
        tab2Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-2-details'),
            builder: (_) => const Text('tab-2-details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-2-details');

      final List<MethodCall> reports = _reportCalls(calls);
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-2-details'],
      );
      final String detailsKey = _argsOf(reports.single)['routeKey'] as String;
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], detailsKey);
    });

    testWidgets(
        'root Navigator hidden behind splash screen still reports first route',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          builder: (BuildContext _, Widget? child) => IndexedStack(
            index: 1,
            children: <Widget>[
              child ?? const SizedBox.shrink(),
              const Text('splash'),
            ],
          ),
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/home'),
            builder: (_) => const Text('home'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-root-hidden');

      final List<MethodCall> reports = _reportCalls(calls);
      expect(
        reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/home'],
      );
      final String homeKey = _argsOf(reports.single)['routeKey'] as String;
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], homeKey);
    });

    testWidgets(
        'manual reportRoute on tab switch does not relabel hidden tab route',
        (WidgetTester tester) async {
      final GlobalKey<NavigatorState> tab1Key = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> tab2Key = GlobalKey<NavigatorState>();
      final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);
      addTearDown(tabIndex.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: tabIndex,
              builder: (BuildContext _, int index, Widget? __) => IndexedStack(
                index: index,
                children: <Widget>[
                  Navigator(
                    key: tab1Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-1'),
                        builder: (_) => const Text('tab-1'),
                      ),
                    ],
                  ),
                  Navigator(
                    key: tab2Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-2'),
                        builder: (_) => const Text('tab-2'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final List<MethodCall> launchReports = _reportCalls(calls);
      expect(
        launchReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      final String tab1RouteKey =
          _argsOf(launchReports.single)['routeKey'] as String;

      // Switch to tab 2 and report '/tab-2' in the same handler.
      tabIndex.value = 1;
      expect(await mp.reportRoute('/tab-2'), isTrue);
      await tester.pumpAndSettle();

      // Repeating the active tab report after the rollback still deduplicates.
      expect(await mp.reportRoute('/tab-2'), isFalse);

      // Open and close a page in tab 2.
      unawaited(
        tab2Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-2-details'),
            builder: (_) => const Text('tab-2-details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tab2Key.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-2');

      final List<MethodCall> tab2Reports = _reportCalls(calls);
      expect(
        tab2Reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-2'],
      );
      final String tab2RouteKey =
          _argsOf(tab2Reports.single)['routeKey'] as String;
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], tab2RouteKey);
      expect(tab2RouteKey, isNot(tab1RouteKey));

      // Switch back to tab 1 and report '/tab-1' in the same handler.
      tabIndex.value = 0;
      expect(await mp.reportRoute('/tab-1'), isTrue);
      await tester.pumpAndSettle();

      // Open and close a page in tab 1.
      unawaited(
        tab1Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-1-details'),
            builder: (_) => const Text('tab-1-details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tab1Key.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-1');

      final List<MethodCall> tab1Reports = _reportCalls(calls);
      expect(
        tab1Reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      expect(_argsOf(tab1Reports.single)['routeKey'], tab1RouteKey);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], tab1RouteKey);

      // Switch to tab 2 again and confirm its remembered route was restored.
      tabIndex.value = 1;
      expect(await mp.reportRoute('/tab-2'), isTrue);
      await tester.pumpAndSettle();

      unawaited(
        tab2Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-2-more'),
            builder: (_) => const Text('tab-2-more'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tab2Key.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-2-again');

      final List<MethodCall> tab2AgainReports = _reportCalls(calls);
      expect(
        tab2AgainReports
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/tab-2'],
      );
      expect(_argsOf(tab2AgainReports.single)['routeKey'], tab2RouteKey);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], tab2RouteKey);
    });

    testWidgets(
        'two manual reportRoute calls before a frame restore pre-batch tab '
        'route', (WidgetTester tester) async {
      final GlobalKey<NavigatorState> tab1Key = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> tab2Key = GlobalKey<NavigatorState>();
      final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);
      addTearDown(tabIndex.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: tabIndex,
              builder: (BuildContext _, int index, Widget? __) => IndexedStack(
                index: index,
                children: <Widget>[
                  Navigator(
                    key: tab1Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-1'),
                        builder: (_) => const Text('tab-1'),
                      ),
                    ],
                  ),
                  Navigator(
                    key: tab2Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-2'),
                        builder: (_) => const Text('tab-2'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final List<MethodCall> launchReports = _reportCalls(calls);
      expect(
        launchReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      final String tab1RouteKey =
          _argsOf(launchReports.single)['routeKey'] as String;

      // Switch to tab 2 and send two distinct reports before the frame runs.
      tabIndex.value = 1;
      expect(await mp.reportRoute('/tab-2-first'), isTrue);
      expect(await mp.reportRoute('/tab-2-second'), isTrue);
      await tester.pumpAndSettle();

      // The final report in the batch stays active for deduplication.
      expect(await mp.reportRoute('/tab-2-second'), isFalse);

      // Popping a page in tab 1 restores tab 1's pre-batch route, not
      // '/tab-2-first'.
      tabIndex.value = 0;
      unawaited(
        tab1Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-1-details'),
            builder: (_) => const Text('tab-1-details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tab1Key.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-1');

      final List<MethodCall> tab1Reports = _reportCalls(calls);
      expect(
        tab1Reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      expect(_argsOf(tab1Reports.single)['routeKey'], tab1RouteKey);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], tab1RouteKey);

      // A visible report is kept so the next batch snapshots the updated entry.
      calls.clear();
      expect(await mp.reportRoute('/tab-1-custom'), isTrue);
      await tester.pumpAndSettle();

      final List<MethodCall> customReports = _reportCalls(calls);
      expect(
        customReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1-custom'],
      );
      final String customKey =
          _argsOf(customReports.single)['routeKey'] as String;
      expect(customKey, isNot(tab1RouteKey));

      // Switch again with two reports before the frame.
      tabIndex.value = 1;
      expect(await mp.reportRoute('/tab-2-a'), isTrue);
      expect(await mp.reportRoute('/tab-2-b'), isTrue);
      await tester.pumpAndSettle();

      tabIndex.value = 0;
      unawaited(
        tab1Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-1-more'),
            builder: (_) => const Text('tab-1-more'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tab1Key.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-1-custom');

      final List<MethodCall> customPopReports = _reportCalls(calls);
      expect(
        customPopReports
            .map((MethodCall c) => _argsOf(c)['screenName'])
            .toList(),
        ['/tab-1-custom'],
      );
      expect(_argsOf(customPopReports.single)['routeKey'], customKey);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], customKey);
    });

    testWidgets(
        'manual reportRoute deduplicates after full-screen page opens and '
        'closes over a tab', (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> tab1Key = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> tab2Key = GlobalKey<NavigatorState>();
      final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);
      addTearDown(tabIndex.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: tabIndex,
              builder: (BuildContext _, int index, Widget? __) => IndexedStack(
                index: index,
                children: <Widget>[
                  Navigator(
                    key: tab1Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-1'),
                        builder: (_) => const Text('tab-1'),
                      ),
                    ],
                  ),
                  Navigator(
                    key: tab2Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-2'),
                        builder: (_) => const Text('tab-2'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      // Switch to tab 2 and report '/tab-2' in the same handler.
      tabIndex.value = 1;
      expect(await mp.reportRoute('/tab-2'), isTrue);
      await tester.pumpAndSettle();

      final List<MethodCall> tab2Reports = _reportCalls(calls);
      expect(
        tab2Reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-2'],
      );
      final String tab2RouteKey =
          _argsOf(tab2Reports.single)['routeKey'] as String;

      // Open a full-screen page over the tabs and close it.
      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            settings: const RouteSettings(name: '/full-screen'),
            builder: (_) => const Text('full-screen'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      rootKey.currentState!.pop();
      await tester.pumpAndSettle();

      final List<MethodCall> popReports = _reportCalls(calls);
      expect(
        popReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-2'],
      );
      expect(_argsOf(popReports.single)['routeKey'], tab2RouteKey);

      // Reporting the same tab name again after closing the full-screen page
      // must not log a second view.
      calls.clear();
      expect(await mp.reportRoute('/tab-2'), isFalse);
      await tester.pumpAndSettle();
      expect(_reportCalls(calls), isEmpty);

      unawaited(
        rootKey.currentState!.push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            settings: const RouteSettings(name: '/full-screen-2'),
            builder: (_) => const Text('full-screen-2'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(await mp.reportRoute('/full-screen-custom'), isTrue);
      await tester.pumpAndSettle();
      calls.clear();

      rootKey.currentState!.pop();
      await tester.pumpAndSettle();

      final List<MethodCall> pop2Reports = _reportCalls(calls);
      expect(
        pop2Reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-2'],
      );
      expect(_argsOf(pop2Reports.single)['routeKey'], tab2RouteKey);

      calls.clear();
      expect(await mp.reportRoute('/tab-2'), isFalse);
      await tester.pumpAndSettle();
      expect(_reportCalls(calls), isEmpty);
    });

    testWidgets(
        'manual reportRoute on tab switch rolls back when destination tab '
        'also reports in the same frame', (WidgetTester tester) async {
      final GlobalKey<NavigatorState> tab1Key = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> tab2Key = GlobalKey<NavigatorState>();
      final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);
      addTearDown(tabIndex.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: tabIndex,
              builder: (BuildContext _, int index, Widget? __) => IndexedStack(
                index: index,
                children: <Widget>[
                  Navigator(
                    key: tab1Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-1'),
                        builder: (_) => const Text('tab-1'),
                      ),
                    ],
                  ),
                  Navigator(
                    key: tab2Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-2'),
                        builder: (_) => const Text('tab-2'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final List<MethodCall> launchReports = _reportCalls(calls);
      expect(
        launchReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      final String tab1RouteKey =
          _argsOf(launchReports.single)['routeKey'] as String;

      // Switch to tab 2, report '/tab-2' on tab 1's outgoing route, then push
      // and report a page in tab 2 before the frame runs.
      tabIndex.value = 1;
      expect(await mp.reportRoute('/tab-2'), isTrue);
      unawaited(
        tab2Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-2-details'),
            builder: (_) => const Text('tab-2-details'),
          ),
        ),
      );
      expect(await mp.reportRoute('/tab-2-custom'), isTrue);
      await tester.pumpAndSettle();

      // Popping a page in tab 1 restores tab 1's own route, not '/tab-2'.
      tabIndex.value = 0;
      unawaited(
        tab1Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-1-details'),
            builder: (_) => const Text('tab-1-details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tab1Key.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-1');

      final List<MethodCall> tab1Reports = _reportCalls(calls);
      expect(
        tab1Reports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1'],
      );
      expect(_argsOf(tab1Reports.single)['routeKey'], tab1RouteKey);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], tab1RouteKey);
    });

    testWidgets(
        'manual reportRoute on visible tab is kept when a zero-duration route '
        'covers the tab host in the same tap', (WidgetTester tester) async {
      final GlobalKey<NavigatorState> rootKey = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> tab1Key = GlobalKey<NavigatorState>();
      final GlobalKey<NavigatorState> tab2Key = GlobalKey<NavigatorState>();
      final ValueNotifier<int> tabIndex = ValueNotifier<int>(0);
      addTearDown(tabIndex.dispose);

      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: rootKey,
          navigatorObservers: <NavigatorObserver>[
            MParticleNavigatorObserver(),
          ],
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            settings: const RouteSettings(name: null),
            builder: (_) => ValueListenableBuilder<int>(
              valueListenable: tabIndex,
              builder: (BuildContext _, int index, Widget? __) => IndexedStack(
                index: index,
                children: <Widget>[
                  Navigator(
                    key: tab1Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-1'),
                        builder: (_) => const Text('tab-1'),
                      ),
                    ],
                  ),
                  Navigator(
                    key: tab2Key,
                    observers: <NavigatorObserver>[
                      MParticleNavigatorObserver(),
                    ],
                    onGenerateInitialRoutes: (NavigatorState _, String __) =>
                        <Route<dynamic>>[
                      MaterialPageRoute<void>(
                        settings: const RouteSettings(name: '/tab-2'),
                        builder: (_) => const Text('tab-2'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      expect(await mp.reportRoute('/tab-1-filtered'), isTrue);
      unawaited(
        rootKey.currentState!.push(
          PageRouteBuilder<void>(
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            settings: const RouteSettings(name: '/instant-cover'),
            pageBuilder: (BuildContext _, Animation<double> __,
                    Animation<double> ___) =>
                const Text('instant-cover'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final List<MethodCall> filteredReports = _reportCalls(calls)
          .where(
            (MethodCall c) => _argsOf(c)['screenName'] == '/tab-1-filtered',
          )
          .toList();
      expect(filteredReports, hasLength(1));
      final String filteredKey =
          _argsOf(filteredReports.single)['routeKey'] as String;

      rootKey.currentState!.pop();
      await tester.pumpAndSettle();

      unawaited(
        tab1Key.currentState!.push(
          MaterialPageRoute<void>(
            settings: const RouteSettings(name: '/tab-1-details'),
            builder: (_) => const Text('tab-1-details'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      calls.clear();

      tab1Key.currentState!.pop();
      await tester.pumpAndSettle();
      await mp.rokt.selectPlacements(identifier: 'offer-tab-1-filtered');

      final List<MethodCall> popReports = _reportCalls(calls);
      expect(
        popReports.map((MethodCall c) => _argsOf(c)['screenName']).toList(),
        ['/tab-1-filtered'],
      );
      expect(_argsOf(popReports.single)['routeKey'], filteredKey);
      expect(calls.last.method, 'roktSelectPlacements');
      expect(_argsOf(calls.last)['routeKey'], filteredKey);
    });
  });
}

class _FakeGoRouterDelegate extends ChangeNotifier {
  _FakeGoRouterDelegate({
    required this.pageKey,
    required this.matchedLocation,
    required this.fullPath,
  });

  LocalKey pageKey;
  String matchedLocation;
  String? fullPath;
  Object? _error;

  void navigate({
    required LocalKey pageKey,
    required String matchedLocation,
    required String? fullPath,
  }) {
    _error = null;
    this.pageKey = pageKey;
    this.matchedLocation = matchedLocation;
    this.fullPath = fullPath;
    notifyListeners();
  }

  void navigateThrowing(Object error) {
    _error = error;
    notifyListeners();
  }

  void notify() => notifyListeners();

  String? name() {
    if (_error != null) {
      throw _error!;
    }
    return fullPath;
  }

  Object visit() {
    if (_error != null) {
      throw _error!;
    }
    return (pageKey, matchedLocation);
  }
}

class _FakeBuildContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _WidgetTestPage extends Page<void> {
  const _WidgetTestPage({
    required super.key,
    required super.name,
    required this.child,
  });

  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) => PageRouteBuilder<void>(
        settings: this,
        pageBuilder: (_, __, ___) => child,
      );
}

class _OfferInInitStateWidget extends StatefulWidget {
  const _OfferInInitStateWidget({
    super.key,
    required this.sdk,
    required this.placementId,
  });

  final MparticleFlutterSdk sdk;
  final String placementId;

  @override
  State<_OfferInInitStateWidget> createState() =>
      _OfferInInitStateWidgetState();
}

class _OfferInInitStateWidgetState extends State<_OfferInInitStateWidget> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.sdk.rokt.selectPlacements(identifier: widget.placementId));
  }

  @override
  Widget build(BuildContext context) => Text(widget.placementId);
}
