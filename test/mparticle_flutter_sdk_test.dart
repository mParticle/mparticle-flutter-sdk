import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mparticle_flutter_sdk/mparticle_flutter_sdk.dart';
import 'package:mparticle_flutter_sdk/events/event_type.dart';
import 'package:mparticle_flutter_sdk/events/mp_event.dart';
import 'package:mparticle_flutter_sdk/events/commerce_event.dart';
import 'package:mparticle_flutter_sdk/events/product.dart';
import 'package:mparticle_flutter_sdk/events/product_action_type.dart';
import 'package:mparticle_flutter_sdk/events/transaction_attributes.dart';
import 'package:mparticle_flutter_sdk/events/promotion.dart';
import 'package:mparticle_flutter_sdk/events/promotion_action_type.dart';
import 'package:mparticle_flutter_sdk/events/impression.dart';
import 'package:mparticle_flutter_sdk/events/screen_event.dart';
import 'package:mparticle_flutter_sdk/identity/alias_request.dart';
import 'package:mparticle_flutter_sdk/identity/identity_type.dart';
import 'package:mparticle_flutter_sdk/apple/authorization_status.dart';

void main() {
  const MethodChannel channel = MethodChannel('mparticle_flutter_sdk');
  MethodCall? methodCall;
  TestWidgetsFlutterBinding.ensureInitialized();

  MparticleFlutterSdk mp = MparticleFlutterSdk();

  setUp(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      channel,
      (MethodCall call) async {
        methodCall = call;
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    methodCall = null;
    mp.clearPlaceholders();
  });

  group('mParticle Dart API Layer', () {
    test('logEvent', () async {
      MPEvent event =
          MPEvent(eventName: 'Clicked Search Bar', eventType: EventType.Search)
            ..customAttributes = {'key1': 'value1'}
            ..customFlags = {'flag1': 'value1'};

      await mp.logEvent(event);
      expect(
        methodCall,
        isMethodCall(
          'logEvent',
          arguments: {
            'eventName': 'Clicked Search Bar',
            'eventType': 3,
            'customAttributes': {'key1': 'value1'},
            'customFlags': {'flag1': 'value1'},
            'shouldUploadEvent': null
          },
        ),
      );
    });

    test('log product action commerce event', () async {
      final Product product1 =
          Product(name: 'Orange', sku: '123abc', price: 5.0, quantity: 1);
      final Product product2 =
          Product(name: 'Apple', sku: '456abc', price: 10.5, quantity: 2);
      final TransactionAttributes transactionAttributes = TransactionAttributes(
          transactionId: '123456',
          affiliation: 'affiliation',
          couponCode: '12412342',
          shipping: 1.34,
          tax: 43.232,
          revenue: 242.2);
      CommerceEvent commerceEvent = CommerceEvent.withProduct(
          productActionType: ProductActionType.Purchase, product: product1)
        ..products.add(product2)
        ..transactionAttributes = transactionAttributes
        ..currency = 'US'
        ..screenName = 'One Click Purchase';
      mp.logCommerceEvent(commerceEvent);
      expect(
        methodCall,
        isMethodCall(
          'logCommerceEvent',
          arguments: {
            'commerceEvent': {
              'products': [product1.toJson(), product2.toJson()],
              'promotions': [],
              'impressions': [],
              'transactionAttributes': transactionAttributes.toJson(),
              'checkoutOptions': null,
              'currency': 'US',
              'productListName': null,
              'productListSource': null,
              'screenName': 'One Click Purchase',
              'checkoutStep': null,
              'nonInteractive': null,
              'shouldUploadEvent': null,
              'customAttributes': null,
              'customFlags': null,
              'productActionType': 8,
              'jsProductActionType': 6,
              'androidProductActionType': 'purchase',
            }
          },
        ),
      );
    });

    test('log promotion commerce event', () async {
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
          promotionActionType: PromotionActionType.View, promotion: promotion1)
        ..promotions.add(promotion2)
        ..currency = 'US'
        ..screenName = 'Promotion Screen Name';
      mp.logCommerceEvent(commerceEvent);
      expect(
        methodCall,
        isMethodCall(
          'logCommerceEvent',
          arguments: {
            'commerceEvent': {
              'products': [],
              'promotions': [
                {
                  'promotionId': '12312',
                  'creative': 'Jennifer Slater',
                  'name': 'BOGO Bonanza',
                  'position': 'top'
                },
                {
                  'promotionId': '15632',
                  'creative': 'Gregor Roman',
                  'name': 'Eco Living',
                  'position': 'mid'
                }
              ],
              'impressions': [],
              'transactionAttributes': null,
              'checkoutOptions': null,
              'currency': 'US',
              'productListName': null,
              'productListSource': null,
              'screenName': 'Promotion Screen Name',
              'checkoutStep': null,
              'nonInteractive': null,
              'shouldUploadEvent': null,
              'customAttributes': null,
              'customFlags': null,
              'promotionActionType': 1,
              'androidPromotionActionType': 'view',
              'jsPromotionActionType': 1
            }
          },
        ),
      );
    });

    test('log impression commerce event', () async {
      final Product product1 =
          Product(name: 'Orange', sku: '123abc', price: 2.4, quantity: 1);
      final Impression impression1 =
          Impression(impressionListName: 'produce', products: [product1]);
      final Impression impression2 =
          Impression(impressionListName: 'citrus', products: [product1]);
      CommerceEvent commerceEvent =
          CommerceEvent.withImpression(impression: impression1)
            ..impressions.add(impression2)
            ..currency = 'US'
            ..screenName = 'One Click Purchase';
      mp.logCommerceEvent(commerceEvent);
      expect(
        methodCall,
        isMethodCall(
          'logCommerceEvent',
          arguments: {
            'commerceEvent': {
              'products': [],
              'promotions': [],
              'impressions': [impression1.toJson(), impression2.toJson()],
              'transactionAttributes': null,
              'checkoutOptions': null,
              'currency': 'US',
              'productListName': null,
              'productListSource': null,
              'screenName': 'One Click Purchase',
              'checkoutStep': null,
              'nonInteractive': null,
              'shouldUploadEvent': null,
              'customAttributes': null,
              'customFlags': null,
            }
          },
        ),
      );
    });

    test('log error', () async {
      mp.logError(eventName: 'Error', customAttributes: {'key1': 'value1'});

      expect(
        methodCall,
        isMethodCall('logError', arguments: {
          'eventName': 'Error',
          'customAttributes': {'key1': 'value1'},
        }),
      );
    });

    test('log push registration', () async {
      mp.logPushRegistration(
          pushToken: 'pushToken123', senderId: 'senderId123');

      expect(
        methodCall,
        isMethodCall('logPushRegistration', arguments: {
          'pushToken': 'pushToken123',
          'senderId': 'senderId123',
        }),
      );
    });

    test('log screen event', () async {
      ScreenEvent screenEvent = ScreenEvent(eventName: 'Screen event logged')
        ..customAttributes = {'key1': 'value1'}
        ..customFlags = {'flag1': 'value1'};
      mp.logScreenEvent(screenEvent);

      expect(
        methodCall,
        isMethodCall('logScreenEvent', arguments: {
          'eventName': 'Screen event logged',
          'customAttributes': {'key1': 'value1'},
          'customFlags': {'flag1': 'value1'},
        }),
      );
    });

    test('observer reports wrapper route with key and attributes', () async {
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          return true;
        },
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver(
        attributesExtractor: (_) => {'step': 'payment'},
      );
      final Route<void> route = MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/checkout'),
        builder: (_) => const SizedBox.shrink(),
      );
      addTearDown(() async {
        observer.didPop(route, null);
        await Future<void>.delayed(Duration.zero);
      });

      observer.didPush(route, null);
      await Future<void>.delayed(Duration.zero);

      expect(calls, hasLength(1));
      expect(calls.single.method, 'reportWrapperRoute');
      final Map<Object?, Object?> args =
          calls.single.arguments as Map<Object?, Object?>;
      expect(args['screenName'], '/checkout');
      expect(args['routeKey'], isA<String>());
      expect((args['routeKey'] as String).isNotEmpty, isTrue);
      expect(args['attributes'], {'step': 'payment'});
    });

    test('observer skips blank screen name and clears active routeKey',
        () async {
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          return call.method == 'reportWrapperRoute' ? true : null;
        },
      );
      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> home = MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/home'),
        builder: (_) => const SizedBox.shrink(),
      );
      final Route<void> blank = MaterialPageRoute<void>(
        settings: const RouteSettings(name: '   '),
        builder: (_) => const SizedBox.shrink(),
      );
      addTearDown(() async {
        observer.didPop(blank, null);
        await Future<void>.delayed(Duration.zero);
      });

      observer.didPush(home, null);
      observer.didPush(blank, home);
      await mp.rokt.selectPlacements(identifier: 'placement1');

      expect(calls.map((MethodCall c) => c.method).toList(),
          ['reportWrapperRoute', 'clearWrapperRoute', 'roktSelectPlacements']);
      final Map<Object?, Object?> placementArgs =
          calls.last.arguments as Map<Object?, Object?>;
      expect(placementArgs.containsKey('routeKey'), isFalse);
    });

    test('set att status', () async {
      mp.setATTStatus(
          attStatus: MPATTAuthorizationStatus.Authorized,
          timestampInMillis: 1000);
      expect(
        methodCall,
        isMethodCall('setATTStatus',
            arguments: {'attStatus': 3, 'timestampInMillis': 1000}),
      );
    });

    test('set opt out', () async {
      mp.setOptOut(true);
      expect(
        methodCall,
        isMethodCall('setOptOut', arguments: {'optOutBoolean': true}),
      );
    });

    test('upload', () async {
      mp.upload();
      expect(
        methodCall,
        isMethodCall('upload', arguments: null),
      );
    });

    test('alias users', () async {
      var userAliasRequest = AliasRequest(
          sourceMpid: 'sourceMPID', destinationMpid: 'destinationMPID');
      userAliasRequest.setStartTime(123);
      userAliasRequest.setEndTime(456);
      mp.identity.aliasUsers(aliasRequest: userAliasRequest);
      expect(
        methodCall,
        isMethodCall('aliasUsers', arguments: {
          "aliasRequest": {
            'sourceMpid': 'sourceMPID',
            'destinationMpid': 'destinationMPID',
            'startTime': 123,
            'endTime': 456,
          }
        }),
      );
    });
  });

  group('Identity API', () {
    test('identify with identityRequest', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          methodCall = call;
          return '{"mpid": "123"}';
        },
      );

      IdentityRequest request = IdentityRequest()
        ..setIdentity(
            identityType: IdentityType.Email, value: 'test@example.com');
      await mp.identity.identify(identityRequest: request);
      expect(
        methodCall,
        isMethodCall('identify', arguments: {
          'identityRequest': {7: 'test@example.com'}
        }),
      );
    });

    test('identify without identityRequest sends empty map', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          methodCall = call;
          return '{"mpid": "123"}';
        },
      );

      await mp.identity.identify();
      expect(
        methodCall,
        isMethodCall('identify', arguments: {
          'identityRequest': {}
        }),
      );
    });

    test('login with identityRequest', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          methodCall = call;
          return '{"mpid": "123"}';
        },
      );
      IdentityRequest request = IdentityRequest()
        ..setIdentity(
            identityType: IdentityType.Email, value: 'login@example.com');
      await mp.identity.login(identityRequest: request);
      expect(
        methodCall,
        isMethodCall('login', arguments: {
          'identityRequest': {7: 'login@example.com'}
        }),
      );
    });

    test('login without identityRequest sends empty map', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          methodCall = call;
          return '{"mpid": "123"}';
        },
      );

      await mp.identity.login();
      expect(
        methodCall,
        isMethodCall('login', arguments: {
          'identityRequest': {}
        }),
      );
    });

    test('logout without identityRequest sends empty map', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          methodCall = call;
          return '{"mpid": "123"}';
        },
      );

      await mp.identity.logout();
      expect(
        methodCall,
        isMethodCall('logout', arguments: {
          'identityRequest': {}
        }),
      );
    });

    test('modify with identityRequest', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          methodCall = call;
          return '{"mpid": "123"}';
        },
      );

      IdentityRequest request = IdentityRequest()
        ..setIdentity(
            identityType: IdentityType.Email, value: 'new@example.com');
      await mp.identity.modify(identityRequest: request);
      expect(
        methodCall,
        isMethodCall('modify', arguments: {
          'identityRequest': {7: 'new@example.com'}
        }),
      );
    });

    test('logout with identityRequest', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          methodCall = call;
          return '{"mpid": "123"}';
        },
      );

      IdentityRequest request = IdentityRequest()
        ..setIdentity(
            identityType: IdentityType.CustomerId, value: 'user-123');
      await mp.identity.logout(identityRequest: request);
      expect(
        methodCall,
        isMethodCall('logout', arguments: {
          'identityRequest': {1: 'user-123'}
        }),
      );
    });
  });

  group('Rokt API', () {
    test('rokt select placements', () async {
      final roktConfig = RoktConfig(
          colorMode: ColorMode.dark,
          cacheConfig: CacheConfig(
              cacheDurationInSeconds: 100,
              cacheAttributes: {'key1': 'value1'}));
      await mp.rokt.selectPlacements(
          identifier: 'placement1',
          attributes: {'attr1': 'val1'},
          roktConfig: roktConfig,
          fontFilePathMap: {'font1': 'path1'});

      expect(
          methodCall,
          isMethodCall('roktSelectPlacements', arguments: {
            'placementId': 'placement1',
            'attributes': {'attr1': 'val1'},
            'config': {
              'colorMode': 'dark',
              'cacheConfig': {
                'cacheDurationInSeconds': 100,
                'cacheAttributes': {'key1': 'value1'}
              }
            },
            'fontFilePathMap': {'font1': 'path1'},
          }));
    });

    test('rokt select placements with placeholders', () async {
      mp.attachPlaceholder(id: 1, name: "placeholder1");
      await mp.rokt.selectPlacements(
        identifier: 'placement1',
      );

      expect(
          methodCall,
          isMethodCall('roktSelectPlacements', arguments: {
            'placementId': 'placement1',
            'attributes': null,
            'config': null,
            'fontFilePathMap': null,
            'placeholders': {1: 'placeholder1'},
          }));
    });

    test('rokt select placements forwards active routeKey until cleared',
        () async {
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          methodCall = call;
          return call.method == 'reportWrapperRoute' ? true : null;
        },
      );

      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> route = MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/checkout'),
        builder: (_) => const SizedBox.shrink(),
      );
      addTearDown(() async {
        observer.didPop(route, null);
        await Future<void>.delayed(Duration.zero);
      });

      observer.didPush(route, null);
      final String routeKey =
          (calls.first.arguments as Map<Object?, Object?>)['routeKey'] as String;
      await mp.rokt.selectPlacements(identifier: 'placement1');
      expect(
        methodCall,
        isMethodCall('roktSelectPlacements', arguments: {
          'placementId': 'placement1',
          'attributes': null,
          'config': null,
          'fontFilePathMap': null,
          'routeKey': routeKey,
        }),
      );

      await mp.logScreenEvent(ScreenEvent(eventName: 'Manual'));
      await mp.rokt.selectPlacements(identifier: 'placement1');
      expect(
        methodCall,
        isMethodCall('roktSelectPlacements', arguments: {
          'placementId': 'placement1',
          'attributes': null,
          'config': null,
          'fontFilePathMap': null,
        }),
      );
    });

    test('stale failed route report does not clear newer active routeKey',
        () async {
      final Completer<bool> first = Completer<bool>();
      final Completer<bool> second = Completer<bool>();
      final List<MethodCall> calls = <MethodCall>[];
      int routeCalls = 0;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        channel,
        (MethodCall call) async {
          calls.add(call);
          methodCall = call;
          if (call.method == 'reportWrapperRoute') {
            routeCalls++;
            return routeCalls == 1 ? first.future : second.future;
          }
          return null;
        },
      );

      final MParticleNavigatorObserver observer = MParticleNavigatorObserver();
      final Route<void> r1 = MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/first'),
        builder: (_) => const SizedBox.shrink(),
      );
      final Route<void> r2 = MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/second'),
        builder: (_) => const SizedBox.shrink(),
      );
      addTearDown(() async {
        observer.didPop(r2, null);
        await Future<void>.delayed(Duration.zero);
      });

      observer.didPush(r1, null);
      observer.didPush(r2, r1);
      final String key2 =
          (calls[1].arguments as Map<Object?, Object?>)['routeKey'] as String;
      second.complete(true);
      first.complete(false);
      await Future<void>.delayed(Duration.zero);

      await mp.rokt.selectPlacements(identifier: 'placement1');
      expect(
        methodCall,
        isMethodCall('roktSelectPlacements', arguments: {
          'placementId': 'placement1',
          'attributes': null,
          'config': null,
          'fontFilePathMap': null,
          'routeKey': key2,
        }),
      );
    });

    test('rokt purchase finalized', () async {
      await mp.rokt.purchaseFinalized(
          placementId: 'placement1', catalogItemId: 'catalog1', success: true);

      expect(
          methodCall,
          isMethodCall('roktPurchaseFinalized', arguments: {
            'placementId': 'placement1',
            'catalogItemId': 'catalog1',
            'success': true,
          }));
    });

    test('rokt select shoppable ads', () async {
      final roktConfig = RoktConfig(
          colorMode: ColorMode.dark,
          cacheConfig: CacheConfig(
              cacheDurationInSeconds: 100,
              cacheAttributes: {'key1': 'value1'}));

      await mp.rokt.selectShoppableAds(
        identifier: 'identifier1',
        attributes: {'attr1': 'val1'},
        roktConfig: roktConfig,
      );

      expect(
          methodCall,
          isMethodCall('roktSelectShoppableAds', arguments: {
            'identifier': 'identifier1',
            'attributes': {'attr1': 'val1'},
            'config': {
              'colorMode': 'dark',
              'cacheConfig': {
                'cacheDurationInSeconds': 100,
                'cacheAttributes': {'key1': 'value1'}
              }
            },
          }));
    });
  });
}
