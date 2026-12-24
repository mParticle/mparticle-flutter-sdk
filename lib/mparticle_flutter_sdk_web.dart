// This file provides the mappings between the Flutter API and the core mParticle JS SDK

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/services.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:mparticle_flutter_sdk/src/web_helpers/identity_helpers.dart'
    as webIdentityHelpers;

JSAny? _jsify(Object? value) => value?.jsify();

/// A web implementation of the MparticleFlutterSdk plugin.
class MparticleFlutterSdkWeb {
  static void registerWith(Registrar registrar) {
    final MethodChannel channel = MethodChannel(
      'mparticle_flutter_sdk',
      const StandardMethodCodec(),
      registrar,
    );

    final pluginInstance = MparticleFlutterSdkWeb();
    channel.setMethodCallHandler(pluginInstance.handleMethodCall);
  }

  /// Handles method calls over the MethodChannel of this plugin.
  /// Note: Check the "federated" architecture for a new way of doing this:
  /// https://flutter.dev/go/federated-plugins
  Future<dynamic> handleMethodCall(MethodCall call) async {
    if (call.method == 'reportWrapperRoute' ||
        call.method == 'clearWrapperRoute') {
      return false;
    }

    final JSObject mParticle =
        globalContext.getProperty<JSObject>('mParticle'.toJS);
    final JSObject mpIdentity =
        mParticle.getProperty<JSObject>('Identity'.toJS);
    final JSObject mpCommerce =
        mParticle.getProperty<JSObject>('eCommerce'.toJS);
    final JSObject mpConsent = mParticle.getProperty<JSObject>('Consent'.toJS);

    // Calls to the mParticle JS Identity methods are async, so we must await
    // a Future that contains a Completer. The Completer completes inside the JS callback
    // Await-ing this function will return the result from the identity calls, and
    // we return this up to the dart layer as a string.
    Future<String> sendIdentityCall(
        String identityMethod, Map<String, dynamic> identityRequest) {
      final completer = Completer<String>();

      final JSFunction callback = ((JSAny? rawResult) {
        String? mpid;
        String? previousMpid;
        int? httpCode;
        List<Map<String, String?>>? parsedErrors;
        String? bodyMessage;

        final JSObject? result =
            (rawResult != null && !rawResult.isUndefinedOrNull)
                ? rawResult as JSObject
                : null;

        if (result != null) {
          httpCode = webIdentityHelpers
              .jsAnyToInt(result.getProperty<JSAny?>('httpCode'.toJS));

          final JSAny? rawUser = result.callMethod<JSAny?>('getUser'.toJS);
          if (rawUser != null && !rawUser.isUndefinedOrNull) {
            mpid = webIdentityHelpers.jsAnyToString(
                (rawUser as JSObject).callMethod<JSAny?>('getMPID'.toJS));
          }

          if (identityMethod == 'modify') {
            previousMpid = null;
          } else {
            final JSAny? rawPreviousUser =
                result.callMethod<JSAny?>('getPreviousUser'.toJS);
            if (rawPreviousUser != null && !rawPreviousUser.isUndefinedOrNull) {
              previousMpid = webIdentityHelpers.jsAnyToString(
                  (rawPreviousUser as JSObject)
                      .callMethod<JSAny?>('getMPID'.toJS));
            }
          }

          // The mParticle Web SDK maps 401, 429, and 5xx transport failures to
          // client code -1 with a string result.body; HTTP 400 responses may
          // carry result.body.errors or capitalized result.body.Errors. We also
          // handle 401, 429, and 5xx directly in case the JS SDK passes them through.
          if (httpCode == 400 ||
              httpCode == 401 ||
              httpCode == 429 ||
              (httpCode != null && httpCode >= 500)) {
            parsedErrors =
                webIdentityHelpers.convertJSErrorArraytoDartErrorList(result);
          } else if (httpCode != null && httpCode <= -1 && httpCode >= -5) {
            bodyMessage = webIdentityHelpers
                .jsAnyToString(result.getProperty<JSAny?>('body'.toJS));
          }
        }

        final Map<String, dynamic> identityResult =
            webIdentityHelpers.buildWebIdentityResult(
          httpCode: httpCode,
          mpid: mpid,
          previousMpid: previousMpid,
          bodyMessage: bodyMessage,
          parsedErrors: parsedErrors,
        );

        completer.complete(jsonEncode(identityResult));
      }).toJS;

      mpIdentity.callMethodVarArgs<JSAny?>(
        identityMethod.toJS,
        <JSAny?>[identityRequest.jsify(), callback],
      );

      return completer.future;
    }

    switch (call.method) {
      case 'isInitialized':
        try {
          final JSObject instance =
              mParticle.callMethod<JSObject>('getInstance'.toJS);
          final JSObject store = instance.getProperty<JSObject>('_Store'.toJS);
          return store.getProperty<JSAny?>('isInitialized'.toJS)?.dartify();
        } catch (error, stackTrace) {
          throw PlatformException(
              code: 'Unimplemented',
              details:
                  'Double check your web API key. Unable to get mParticle initialization status.',
              message: 'StackTrace: $stackTrace');
        }

      case 'getAppName':
        return mParticle.callMethod<JSAny?>('getAppName'.toJS)?.dartify();
      case 'logError':
        mParticle.callMethodVarArgs<JSAny?>('logError'.toJS, <JSAny?>[
          _jsify(call.arguments['eventName']),
          _jsify(call.arguments['customAttributes']),
        ]);
        break;
      case 'logEvent':
        var shouldUploadBoolean = call.arguments['shouldUploadEvent'];
        if (shouldUploadBoolean != null) {
          mParticle.callMethodVarArgs<JSAny?>('logEvent'.toJS, <JSAny?>[
            _jsify(call.arguments['eventName']),
            _jsify(call.arguments['eventType']),
            _jsify(call.arguments['customAttributes']),
            _jsify(call.arguments['customFlags']),
            _jsify({'shouldUploadEvent': shouldUploadBoolean}),
          ]);
        } else {
          mParticle.callMethodVarArgs<JSAny?>('logEvent'.toJS, <JSAny?>[
            _jsify(call.arguments['eventName']),
            _jsify(call.arguments['eventType']),
            _jsify(call.arguments['customAttributes']),
            _jsify(call.arguments['customFlags']),
          ]);
        }

        break;
      case 'logScreenEvent':
        mParticle.callMethodVarArgs<JSAny?>('logPageView'.toJS, <JSAny?>[
          _jsify(call.arguments['eventName']),
          _jsify(call.arguments['customAttributes']),
          _jsify(call.arguments['customFlags']),
        ]);
        break;
      case 'setOptOut':
        mParticle.callMethodVarArgs<JSAny?>('setOptOut'.toJS, <JSAny?>[
          _jsify(call.arguments['optOutBoolean']),
        ]);
        break;
      //  upload is only required for batching, if a workspace is not set up for batching, it will send events as they come int
      //  to test this, either use a workspace on v3, or override your v3 flag settings as follows:
      //  window.mParticle.config.flags = {"eventsV3":"100","eventBatchingIntervalMillis":"50000"};
      //  simply set eventBatchingIntervalMillis to some arbitrarily large number to ensure you can queue enough events before calling upload
      case 'upload':
        mParticle.callMethod<JSAny?>('upload'.toJS);
        break;

      // user methods
      case 'getMPID':
        final JSObject currentUser =
            mpIdentity.callMethod<JSObject>('getCurrentUser'.toJS);
        return webIdentityHelpers
            .jsAnyToString(currentUser.callMethod<JSAny?>('getMPID'.toJS));

      case 'getUserAttributes':
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(call.arguments['mpid'])]);
        final JSAny? jsAttributes =
            user.callMethod<JSAny?>('getAllUserAttributes'.toJS);

        return webIdentityHelpers.stringifyJsValue(jsAttributes);

      case 'getUserIdentities':
        // Calling getUserIdentities in the JS SDK returns an object in the shape of:
        // { userIdentities: { customerid: 'customerid1', email: 'email@email.com' } }
        // We must convert this into a dart map with the shape of { 1: 'customerid1', 7: 'email@email.com' }
        // And then return this as a string to the dart layer.
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(call.arguments['mpid'])]);
        final JSObject jsIdentities =
            user.callMethod<JSObject>('getUserIdentities'.toJS);

        // Stringify the JS object via web JSON.stringify before decoding in Dart.
        final String userIdentitiesString = webIdentityHelpers.stringifyJsValue(
                jsIdentities.getProperty<JSAny?>('userIdentities'.toJS)) ??
            '{}';

        return webIdentityHelpers
            .convertUserIdentitiesJsonToStringifiedNumberJson(
                userIdentitiesString);

      case 'setUserAttribute':
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(call.arguments['mpid'])]);
        user.callMethodVarArgs<JSAny?>('setUserAttribute'.toJS, <JSAny?>[
          _jsify(call.arguments['attributeKey']),
          _jsify(call.arguments['attributeValue']),
        ]);
        break;
      case 'removeUserAttribute':
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(call.arguments['mpid'])]);
        user.callMethodVarArgs<JSAny?>('removeUserAttribute'.toJS, <JSAny?>[
          _jsify(call.arguments['attributeKey']),
        ]);
        break;
      case 'setUserAttributeArray':
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(call.arguments['mpid'])]);
        user.callMethodVarArgs<JSAny?>('setUserAttributeList'.toJS, <JSAny?>[
          _jsify(call.arguments['attributeKey']),
          _jsify(call.arguments['attributeValue']),
        ]);
        break;
      case 'setUserTag':
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(call.arguments['mpid'])]);
        user.callMethodVarArgs<JSAny?>('setUserTag'.toJS, <JSAny?>[
          _jsify(call.arguments['attributeKey']),
        ]);
        break;
      // identity methods:
      case 'identify':
        var identityRequest = webIdentityHelpers
            .createWebIdentityRequest(call.arguments['identityRequest']);

        var result = await sendIdentityCall('identify', identityRequest);
        return result;
      case 'login':
        var identityRequest = webIdentityHelpers
            .createWebIdentityRequest(call.arguments['identityRequest']);

        var result = await sendIdentityCall('login', identityRequest);
        return result;
      case 'logout':
        var identityRequest = webIdentityHelpers
            .createWebIdentityRequest(call.arguments['identityRequest']);

        var result = await sendIdentityCall('logout', identityRequest);
        return result;
      case 'modify':
        var identityRequest = webIdentityHelpers
            .createWebIdentityRequest(call.arguments['identityRequest']);

        var result = await sendIdentityCall('modify', identityRequest);
        return result;
      case 'aliasUsers':
        var jsAliasRequest = call.arguments['aliasRequest'];
        // If both startTime and endTime exist, then we have a valid aliasRequest
        // and we call aliasUsers
        if (jsAliasRequest['startTime'] != null &&
            jsAliasRequest['endTime'] != null) {
          mpIdentity.callMethodVarArgs<JSAny?>(
              'aliasUsers'.toJS, <JSAny?>[_jsify(jsAliasRequest)]);
        } else if (jsAliasRequest['startTime'] == null &&
            jsAliasRequest['endTime'] == null) {
          var createdAliasRequest = webIdentityHelpers.createAliasRequest(
              jsAliasRequest, mParticle, mpIdentity);
          // If neither startTime nor endTime exist, we must generate them using
          // the JS SDK
          mpIdentity.callMethodVarArgs<JSAny?>(
              'aliasUsers'.toJS, <JSAny?>[_jsify(createdAliasRequest)]);
        } else {
          print(
              'You included only a startTime or an endTime, but not both. Please include BOTH a startTime and an endTime, or let mParticle calculate both for you');
        }
        break;
      case 'logCommerceEvent':
        var commerceEvent = call.arguments['commerceEvent'];

        var customAttributes = commerceEvent['customAttributes'];
        if (customAttributes == null) {
          customAttributes = {};
        }

        var customFlags = commerceEvent['customFlags'];
        if (customFlags == null) {
          customFlags = {};
        }

        var transactionAttributes = commerceEvent['transactionAttributes'];
        if (transactionAttributes == null) {
          transactionAttributes = {};
        }

        String? checkoutStep = commerceEvent['checkoutStep'];
        if (checkoutStep != null) {
          transactionAttributes['Step'] = checkoutStep;
        }

        String? checkoutOptions = commerceEvent['checkoutOptions'];
        if (checkoutOptions != null) {
          transactionAttributes['Option'] = checkoutOptions;
        }

        String? currency = commerceEvent['currency'];
        if (currency != null) {
          mpCommerce.callMethodVarArgs<JSAny?>(
              'setCurrencyCode'.toJS, <JSAny?>[currency.toJS]);
        }

        var eventOptions = {};
        bool? shouldUploadEvent = commerceEvent['shouldUploadEvent'];
        if (shouldUploadEvent != null) {
          eventOptions['shouldUploadEvent'] = shouldUploadEvent;
        }

        List? rawProducts = commerceEvent['products'];
        final List<JSAny?> products = <JSAny?>[];
        if (rawProducts != null && rawProducts.isNotEmpty) {
          for (final rawProduct in rawProducts) {
            final JSAny? product = createJSProduct(mpCommerce, rawProduct);
            products.add(product);
          }
        }

        int? productActionType = commerceEvent['jsProductActionType'];
        int? promotionActionType = commerceEvent['jsPromotionActionType'];

        // log product action
        if (productActionType != null) {
          mpCommerce
              .callMethodVarArgs<JSAny?>('logProductAction'.toJS, <JSAny?>[
            productActionType.toJS,
            products.toJS,
            _jsify(customAttributes),
            _jsify(customFlags),
            _jsify(transactionAttributes),
            _jsify(eventOptions),
          ]);
          return true;
          // log promotion
        } else if (promotionActionType != null) {
          List? rawPromotions = commerceEvent['promotions'];
          final List<JSAny?> promotions = <JSAny?>[];

          if (rawPromotions != null && rawPromotions.isNotEmpty) {
            for (final rawPromotion in rawPromotions) {
              final JSAny? promotion = mpCommerce.callMethodVarArgs<JSAny?>(
                'createPromotion'.toJS,
                <JSAny?>[
                  _jsify(rawPromotion['promotionId']),
                  _jsify(rawPromotion['creative']),
                  _jsify(rawPromotion['name']),
                  _jsify(rawPromotion['position']),
                ],
              );
              promotions.add(promotion);
            }
          }

          mpCommerce.callMethodVarArgs<JSAny?>('logPromotion'.toJS, <JSAny?>[
            promotionActionType.toJS,
            promotions.toJS,
            _jsify(customAttributes),
            _jsify(customFlags),
            _jsify(eventOptions),
          ]);
          return true;
          // log impression
        } else {
          List? rawImpressions = commerceEvent['impressions'];
          final List<JSAny?> impressions = <JSAny?>[];

          if (rawImpressions != null && rawImpressions.isNotEmpty) {
            for (final rawImpression in rawImpressions) {
              final List<JSAny?> impressionProducts = <JSAny?>[];
              var rawImpressionProducts = rawImpression['products'];

              if (rawImpressionProducts != null &&
                  rawImpressionProducts.length > 0) {
                for (final rawImpressionProduct in rawImpressionProducts) {
                  final JSAny? product =
                      createJSProduct(mpCommerce, rawImpressionProduct);
                  impressionProducts.add(product);
                }
              }
              final JSAny? impression = mpCommerce.callMethodVarArgs<JSAny?>(
                'createImpression'.toJS,
                <JSAny?>[
                  _jsify(rawImpression['impressionListName']),
                  impressionProducts.toJS,
                ],
              );
              impressions.add(impression);
            }
          }

          mpCommerce.callMethodVarArgs<JSAny?>('logImpression'.toJS, <JSAny?>[
            impressions.toJS,
            _jsify(customAttributes),
            _jsify(customFlags),
            _jsify(eventOptions),
          ]);
        }

        break;

      case 'getGDPRConsentState':
        var gdprConsentStateString = '{}';
        var arguments = call.arguments;
        var mpid = arguments['mpid'];
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(mpid)]);
        final JSAny? rawConsentState =
            user.callMethod<JSAny?>('getConsentState'.toJS);
        if (rawConsentState != null && !rawConsentState.isUndefinedOrNull) {
          final JSAny? gdprConsentState = (rawConsentState as JSObject)
              .callMethod<JSAny?>('getGDPRConsentState'.toJS);
          if (gdprConsentState != null && !gdprConsentState.isUndefinedOrNull) {
            final String? serialized =
                webIdentityHelpers.stringifyJsValue(gdprConsentState);
            if (serialized != null) {
              final Map<String, dynamic> decoded =
                  Map<String, dynamic>.from(jsonDecode(serialized));
              final Map<String, dynamic> normalized = {};
              decoded.forEach((purpose, value) {
                normalized[purpose] = {
                  'consented': value['Consented'],
                  'document': value['Document'],
                  'location': value['Location'],
                  'hardwareId': value['HardwareId'],
                  'timestamp': value['Timestamp'],
                };
              });
              gdprConsentStateString = jsonEncode(normalized);
            }
          }
        }

        return gdprConsentStateString;

      case 'addGDPRConsentState':
        var arguments = call.arguments;
        var consented = arguments['consented'];
        var document = arguments['document'];
        var timestamp = arguments['timestamp'];
        var location = arguments['location'];
        var hardwareId = arguments['hardwareId'];
        var purpose = arguments['purpose'];
        var mpid = arguments['mpid'];
        final JSAny? gdprConsent = mpConsent.callMethodVarArgs<JSAny?>(
          'createGDPRConsent'.toJS,
          <JSAny?>[
            _jsify(consented),
            _jsify(timestamp),
            _jsify(document),
            _jsify(location),
            _jsify(hardwareId),
          ],
        );
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(mpid)]);
        final JSAny? rawConsentState =
            user.callMethod<JSAny?>('getConsentState'.toJS);
        final JSObject consentState =
            (rawConsentState != null && !rawConsentState.isUndefinedOrNull)
                ? rawConsentState as JSObject
                : mpConsent.callMethod<JSObject>('createConsentState'.toJS);
        consentState.callMethodVarArgs<JSAny?>(
            'addGDPRConsentState'.toJS, <JSAny?>[_jsify(purpose), gdprConsent]);
        user.callMethodVarArgs<JSAny?>(
            'setConsentState'.toJS, <JSAny?>[consentState]);
        break;

      case 'removeGDPRConsentState':
        var arguments = call.arguments;
        var purpose = arguments['purpose'];
        var mpid = arguments['mpid'];
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(mpid)]);
        final JSAny? rawConsentState =
            user.callMethod<JSAny?>('getConsentState'.toJS);
        if (rawConsentState != null && !rawConsentState.isUndefinedOrNull) {
          final JSObject consentState = rawConsentState as JSObject;
          consentState.callMethodVarArgs<JSAny?>(
              'removeGDPRConsentState'.toJS, <JSAny?>[_jsify(purpose)]);
          user.callMethodVarArgs<JSAny?>(
              'setConsentState'.toJS, <JSAny?>[consentState]);
        }
        break;

      case 'getCCPAConsentState':
        var ccpaConsentStateString = '{}';
        var arguments = call.arguments;
        var mpid = arguments['mpid'];
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(mpid)]);
        final JSAny? rawConsentState =
            user.callMethod<JSAny?>('getConsentState'.toJS);
        if (rawConsentState != null && !rawConsentState.isUndefinedOrNull) {
          final JSAny? ccpaConsentState = (rawConsentState as JSObject)
              .callMethod<JSAny?>('getCCPAConsentState'.toJS);
          if (ccpaConsentState != null && !ccpaConsentState.isUndefinedOrNull) {
            final String? serialized =
                webIdentityHelpers.stringifyJsValue(ccpaConsentState);
            if (serialized != null) {
              var ccpaConsentStateMap = jsonDecode(serialized);
              var ccpaConsentStateForDart = {
                'consented': ccpaConsentStateMap['Consented'],
                'document': ccpaConsentStateMap['Document'],
                'location': ccpaConsentStateMap['Location'],
                'hardwareId': ccpaConsentStateMap['HardwareId'],
                'timestamp': ccpaConsentStateMap['Timestamp'],
              };
              ccpaConsentStateString = jsonEncode(ccpaConsentStateForDart);
            }
          }
        }

        return ccpaConsentStateString;

      case 'addCCPAConsentState':
        var arguments = call.arguments;
        var consented = arguments['consented'];
        var document = arguments['document'];
        var timestamp = arguments['timestamp'];
        var location = arguments['location'];
        var hardwareId = arguments['hardwareId'];
        var mpid = arguments['mpid'];

        final JSAny? ccpaConsent = mpConsent.callMethodVarArgs<JSAny?>(
          'createCCPAConsent'.toJS,
          <JSAny?>[
            _jsify(consented),
            _jsify(timestamp),
            _jsify(document),
            _jsify(location),
            _jsify(hardwareId),
          ],
        );

        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(mpid)]);
        final JSAny? rawConsentState =
            user.callMethod<JSAny?>('getConsentState'.toJS);
        final JSObject consentState =
            (rawConsentState != null && !rawConsentState.isUndefinedOrNull)
                ? rawConsentState as JSObject
                : mpConsent.callMethod<JSObject>('createConsentState'.toJS);
        consentState.callMethodVarArgs<JSAny?>(
            'setCCPAConsentState'.toJS, <JSAny?>[ccpaConsent]);
        user.callMethodVarArgs<JSAny?>(
            'setConsentState'.toJS, <JSAny?>[consentState]);
        break;

      case 'removeCCPAConsentState':
        var arguments = call.arguments;
        var mpid = arguments['mpid'];
        final JSObject user = mpIdentity.callMethodVarArgs<JSObject>(
            'getUser'.toJS, <JSAny?>[_jsify(mpid)]);
        final JSAny? rawConsentState =
            user.callMethod<JSAny?>('getConsentState'.toJS);
        if (rawConsentState != null && !rawConsentState.isUndefinedOrNull) {
          final JSObject consentState = rawConsentState as JSObject;
          consentState.callMethod<JSAny?>('removeCCPAConsentState'.toJS);
          user.callMethodVarArgs<JSAny?>(
              'setConsentState'.toJS, <JSAny?>[consentState]);
        }
        break;
      case 'roktSelectPlacements':
        final JSObject mpRokt = mParticle.getProperty<JSObject>('Rokt'.toJS);
        final placementId = call.arguments['placementId'];
        final attributes = call.arguments['attributes'] ?? {};

        mpRokt.callMethodVarArgs<JSAny?>(
          'selectPlacements'.toJS,
          <JSAny?>[
            _jsify({
              'identifier': placementId,
              'attributes': attributes,
            }),
          ],
        );
        break;
      default:
        throw PlatformException(
          code: 'Unimplemented',
          details:
              'mParticle Flutter SDK for Web does not support \'${call.method}\'',
        );
    }
  }
}

JSAny? createJSProduct(JSObject mpCommerce, dynamic rawProduct) {
  return mpCommerce.callMethodVarArgs<JSAny?>('createProduct'.toJS, <JSAny?>[
    _jsify(rawProduct['name']),
    _jsify(rawProduct['sku']),
    _jsify(rawProduct['price']),
    _jsify(rawProduct['quantity']),
    _jsify(rawProduct['variant']),
    _jsify(rawProduct['category']),
    _jsify(rawProduct['brand']),
    _jsify(rawProduct['position']),
    _jsify(rawProduct['couponCode']),
    _jsify(rawProduct['attributes']),
  ]);
}
