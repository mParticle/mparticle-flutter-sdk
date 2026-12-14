import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mparticle_flutter_sdk/identity/client_error_codes.dart';
import 'package:mparticle_flutter_sdk/identity/identity_api_error_response.dart';
import 'package:mparticle_flutter_sdk/identity/identity_api_result.dart';
import 'package:mparticle_flutter_sdk/identity/identity_type.dart';
import 'package:mparticle_flutter_sdk/src/identity/identity_helpers.dart';
import 'package:mparticle_flutter_sdk/src/web_helpers/identity_helpers_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('Web identity helpers', () {
    test('convertIntIdentityToStringIdentity maps supported types and rejects unsupported', () {
      expect(convertIntIdentityToStringIdentity(0), 'other');
      expect(convertIntIdentityToStringIdentity(1), 'customerid');
      expect(convertIntIdentityToStringIdentity(7), 'email');
      expect(convertIntIdentityToStringIdentity(19), 'mobile_number');
      expect(convertIntIdentityToStringIdentity(21), 'phone_number_3');
      // 8 (deprecated alias) and out-of-range values are unsupported on web.
      expect(convertIntIdentityToStringIdentity(8), isNull);
      expect(convertIntIdentityToStringIdentity(99), isNull);
    });

    test('createWebIdentityRequest converts supported keys and drops unsupported keys', () {
      final result = createWebIdentityRequest({
        1: 'cust-123',
        7: 'user@example.com',
        8: 'deprecated-alias',
      });

      expect(result, {
        'userIdentities': {
          'customerid': 'cust-123',
          'email': 'user@example.com',
        },
      });
    });

    test('convertIdentityNameToStringifiedNumber maps web identity names', () {
      expect(convertIdentityNameToStringifiedNumber('other'), '0');
      expect(convertIdentityNameToStringifiedNumber('customerid'), '1');
      expect(convertIdentityNameToStringifiedNumber('email'), '7');
      expect(convertIdentityNameToStringifiedNumber('phone_number_3'), '21');
      expect(convertIdentityNameToStringifiedNumber('unknown_type'), isNull);
    });

    test('convertUserIdentitiesJsonToStringifiedNumberJson remaps keys and ignores unknown names', () {
      final encoded = convertUserIdentitiesJsonToStringifiedNumberJson(
        jsonEncode({
          'customerid': 'cust-123',
          'email': 'user@example.com',
          'unknown_type': 'ignored',
        }),
      );

      expect(jsonDecode(encoded), {
        '1': 'cust-123',
        '7': 'user@example.com',
      });
    });

    test('parseWebIdentityErrorsJson parses JS error arrays and handles null or empty input', () {
      expect(parseWebIdentityErrorsJson(null), isEmpty);
      expect(parseWebIdentityErrorsJson(''), isEmpty);
      expect(parseWebIdentityErrorsJson('[]'), isEmpty);

      final errors = parseWebIdentityErrorsJson(
        jsonEncode([
          {'code': '400', 'message': 'Invalid request'},
          {'code': 500, 'message': 'Server error'},
          {'code': null, 'message': 'Unknown error'},
        ]),
      );

      expect(errors, [
        {'code': '400', 'message': 'Invalid request'},
        {'code': '500', 'message': 'Server error'},
        {'code': null, 'message': 'Unknown error'},
      ]);
    });

    test('buildAliasRequestWithWindow clamps startTime to aliasMaxWindow and defaults endTime', () {
      const int nowMs = 1700000000000;
      const int windowDays = 90;
      const int windowMs = windowDays * 24 * 60 * 60 * 1000;

      // Within window, explicit endTime
      final withinWindow = buildAliasRequestWithWindow(
        sourceMpid: '1001',
        destinationMpid: '2002',
        aliasMaxWindowDays: windowDays,
        firstSeenTimeMs: nowMs - 10000,
        lastSeenTimeMs: nowMs - 5000,
        nowMs: nowMs,
      );
      expect(withinWindow, {
        'destinationMpid': '2002',
        'sourceMpid': '1001',
        'startTime': nowMs - 10000,
        'endTime': nowMs - 5000,
      });

      // Earlier than window, null endTime defaults to nowMs
      final clamped = buildAliasRequestWithWindow(
        sourceMpid: '1001',
        destinationMpid: '2002',
        aliasMaxWindowDays: windowDays,
        firstSeenTimeMs: nowMs - windowMs - 60000,
        lastSeenTimeMs: null,
        nowMs: nowMs,
      );
      expect(clamped, {
        'destinationMpid': '2002',
        'sourceMpid': '1001',
        'startTime': nowMs - windowMs,
        'endTime': nowMs,
      });
    });

    test('buildWebIdentityResult populates fallback error for HTTP failures with null or empty errors', () {
      for (final int statusCode in [400, 401, 429, 500, 503]) {
        for (final List<Map<String, String?>>? parsedErrors in [null, []]) {
          final result = buildWebIdentityResult(
            httpCode: statusCode,
            mpid: '1001',
            parsedErrors: parsedErrors,
          );

          expect(result['http_code'], statusCode);
          expect(result['platform'], 'web');
          expect(result['errors'], [
            {
              'code': statusCode.toString(),
              'message': 'Identity request failed with HTTP $statusCode',
            },
          ]);
        }
      }
    });

    test('sendIdentityRequest rejects with fallback error for null bodies and empty arrays across handled HTTP failures', () async {
      const MethodChannel channel = MethodChannel('mparticle_flutter_sdk_web_test');
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      for (final int statusCode in [400, 401, 429, 500, 503]) {
        for (final List<Map<String, String?>>? parsedErrors in [null, []]) {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, (MethodCall call) async {
            return jsonEncode(buildWebIdentityResult(
              httpCode: statusCode,
              mpid: '1001',
              parsedErrors: parsedErrors,
            ));
          });

          IdentityAPIErrorResponse? caughtError;
          try {
            await sendIdentityRequest(
              {IdentityType.CustomerId: 'cust-123'},
              channel,
              'identify',
            );
          } catch (e) {
            caughtError = e as IdentityAPIErrorResponse;
          }

          expect(caughtError, isNotNull,
              reason: 'HTTP $statusCode with parsedErrors=$parsedErrors must reject');
          expect(caughtError!.httpCode, statusCode);
          expect(caughtError.errors, hasLength(1));
          expect(caughtError.errors.first.code, statusCode.toString());
          expect(caughtError.errors.first.message,
              'Identity request failed with HTTP $statusCode');
        }
      }
    });

    test('sendIdentityRequest preserves populated HTTP 400 errors, client error -1, and HTTP 200 success', () async {
      const MethodChannel channel = MethodChannel('mparticle_flutter_sdk_web_test');
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      // Populated HTTP 400 error array
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        return jsonEncode(buildWebIdentityResult(
          httpCode: 400,
          mpid: '1001',
          parsedErrors: [
            {'code': '400', 'message': 'Invalid identity payload'},
          ],
        ));
      });

      IdentityAPIErrorResponse? badRequestError;
      try {
        await sendIdentityRequest(
          {IdentityType.CustomerId: 'cust-123'},
          channel,
          'identify',
        );
      } catch (e) {
        badRequestError = e as IdentityAPIErrorResponse;
      }
      expect(badRequestError, isNotNull);
      expect(badRequestError!.httpCode, 400);
      expect(badRequestError.errors, hasLength(1));
      expect(badRequestError.errors.first.message, 'Invalid identity payload');

      // Client-side error -1 (e.g., 401/429/5xx mapped by the Web SDK transport)
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        return jsonEncode(buildWebIdentityResult(
          httpCode: -1,
          mpid: null,
          bodyMessage: 'Received HTTP Code of 401',
        ));
      });

      IdentityAPIErrorResponse? clientError;
      try {
        await sendIdentityRequest(
          {IdentityType.CustomerId: 'cust-123'},
          channel,
          'identify',
        );
      } catch (e) {
        clientError = e as IdentityAPIErrorResponse;
      }
      expect(clientError, isNotNull);
      expect(clientError!.httpCode, -1);
      expect(clientError.clientErrorCode,
          IdentityClientErrorCodes.ClientNoConnection);
      expect(clientError.errors, hasLength(1));
      expect(clientError.errors.first.code, '-1');
      expect(clientError.errors.first.message, 'Received HTTP Code of 401');

      // HTTP 200 success
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
        return jsonEncode(buildWebIdentityResult(
          httpCode: 200,
          mpid: '1001',
          previousMpid: '999',
        ));
      });

      final dynamic result = await sendIdentityRequest(
        {IdentityType.CustomerId: 'cust-123'},
        channel,
        'login',
      );
      expect(result, isA<IdentityApiResult>());
      final IdentityApiResult apiResult = result as IdentityApiResult;
      expect(apiResult.user.getMPID(), '1001');
      expect(apiResult.previousUser?.getMPID(), '999');
    });
  });
}
