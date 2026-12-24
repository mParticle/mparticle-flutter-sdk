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
  _FakePopupRoute({super.settings});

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
      const SizedBox.shrink();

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
}
