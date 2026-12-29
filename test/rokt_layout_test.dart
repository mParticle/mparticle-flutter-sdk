import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mparticle_flutter_sdk/mparticle_flutter_sdk.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel('mparticle_flutter_sdk');
  final MparticleFlutterSdk mp = MparticleFlutterSdk();
  late List<MethodCall> selectPlacementsCalls;

  setUp(() {
    selectPlacementsCalls = <MethodCall>[];
    mp.clearPlaceholders();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, null);
    mp.clearPlaceholders();
  });

  void mockPlatformViews({
    required void Function(int id) onCreate,
    Future<void>? createFuture,
  }) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      SystemChannels.platform_views,
      (MethodCall call) async {
        if (call.method == 'create') {
          final Map<Object?, Object?> args =
              call.arguments as Map<Object?, Object?>;
          if (args['viewType'] == 'rokt_sdk.rokt.com/rokt_layout') {
            onCreate(args['id'] as int);
          }
          if (createFuture != null) {
            await createFuture;
          }
          return null;
        }
        return null;
      },
    );
  }

  void mockChannel({
    required Future<Object?> Function(MethodCall call) onMethodCall,
  }) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        if (call.method == 'roktSelectPlacements') {
          selectPlacementsCalls.add(call);
          return null;
        }
        return onMethodCall(call);
      },
    );
  }

  group('RoktLayout onLayoutCreated ordering', () {
    testWidgets(
      'registers created view ID before calling onLayoutCreated',
      (WidgetTester tester) async {
        final Completer<void> createCompleter = Completer<void>();
        int? createdViewId;
        bool onLayoutCreatedCalled = false;

        mockPlatformViews(
          onCreate: (int id) => createdViewId = id,
          createFuture: createCompleter.future,
        );
        mockChannel(
          onMethodCall: (MethodCall call) async {
            if (call.method == 'isInitialized') {
              return Completer<bool>().future;
            }
            return null;
          },
        );

        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: RoktLayout(
                  placeholderName: 'embedded_offer',
                  onLayoutCreated: () {
                    onLayoutCreatedCalled = true;
                    unawaited(
                      mp.rokt.selectPlacements(
                        identifier: 'embedded_placement',
                      ),
                    );
                  },
                ),
              ),
            ),
          );

          expect(createdViewId, isNotNull);
          expect(onLayoutCreatedCalled, isFalse);
          expect(selectPlacementsCalls, isEmpty);

          createCompleter.complete();
          await tester.pump();

          expect(onLayoutCreatedCalled, isTrue);
          expect(selectPlacementsCalls, hasLength(1));
          final Map<Object?, Object?> args =
              selectPlacementsCalls.single.arguments as Map<Object?, Object?>;
          expect(args['placeholders'], {createdViewId!: 'embedded_offer'});
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'registers placeholder before onLayoutCreated when getInstance returns null',
      (WidgetTester tester) async {
        int? createdViewId;
        bool onLayoutCreatedCalled = false;

        mockPlatformViews(
          onCreate: (int id) => createdViewId = id,
        );
        mockChannel(
          onMethodCall: (MethodCall call) async {
            if (call.method == 'isInitialized') {
              return false;
            }
            return null;
          },
        );

        expect(await MparticleFlutterSdk.getInstance(), isNull);

        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: RoktLayout(
                  placeholderName: 'uninitialized_offer',
                  onLayoutCreated: () {
                    onLayoutCreatedCalled = true;
                  },
                ),
              ),
            ),
          );
          await tester.pump();

          expect(createdViewId, isNotNull);
          expect(onLayoutCreatedCalled, isTrue);
          await mp.rokt.selectPlacements(identifier: 'embedded_placement');
          expect(selectPlacementsCalls, hasLength(1));
          final Map<Object?, Object?> args =
              selectPlacementsCalls.single.arguments as Map<Object?, Object?>;
          expect(args['placeholders'], {createdViewId!: 'uninitialized_offer'});
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'does not attach placeholder or invoke onLayoutCreated after dispose',
      (WidgetTester tester) async {
        final Completer<void> createCompleter = Completer<void>();
        int? createdViewId;
        bool onLayoutCreatedCalled = false;

        mockPlatformViews(
          onCreate: (int id) => createdViewId = id,
          createFuture: createCompleter.future,
        );
        mockChannel(
          onMethodCall: (MethodCall call) async => null,
        );

        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: RoktLayout(
                  placeholderName: 'disposed_offer',
                  onLayoutCreated: () {
                    onLayoutCreatedCalled = true;
                  },
                ),
              ),
            ),
          );

          final UiKitView view = tester.widget<UiKitView>(
            find.byType(UiKitView),
          );
          final PlatformViewCreatedCallback onPlatformViewCreated =
              view.onPlatformViewCreated!;

          expect(createdViewId, isNotNull);
          expect(onLayoutCreatedCalled, isFalse);

          await tester.pumpWidget(
            const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
          );

          onPlatformViewCreated(createdViewId!);
          createCompleter.complete();
          await tester.pump();

          expect(onLayoutCreatedCalled, isFalse);
          await mp.rokt.selectPlacements(identifier: 'embedded_placement');
          expect(selectPlacementsCalls, hasLength(1));
          final Map<Object?, Object?> args =
              selectPlacementsCalls.single.arguments as Map<Object?, Object?>;
          expect(args['placeholders'], isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });
}
