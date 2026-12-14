import 'dart:convert';

String? convertIntIdentityToStringIdentity(int identityType) {
  switch (identityType) {
    case 0:
      return 'other';
    case 1:
      return 'customerid';
    case 2:
      return 'facebook';
    case 3:
      return 'twitter';
    case 4:
      return 'google';
    case 5:
      return 'microsoft';
    case 6:
      return 'yahoo';
    case 7:
      return 'email';
    // case 8 is "alias", which is deprecated
    case 9:
      return 'facebookcustomaudienceid';
    case 10:
      return 'other2';
    case 11:
      return 'other3';
    case 12:
      return 'other4';
    case 13:
      return 'other5';
    case 14:
      return 'other6';
    case 15:
      return 'other7';
    case 16:
      return 'other8';
    case 17:
      return 'other9';
    case 18:
      return 'other10';
    case 19:
      return 'mobile_number';
    case 20:
      return 'phone_number_2';
    case 21:
      return 'phone_number_3';
    default:
      print('You passed in an identity that is not supported on Web');
      return null;
  }
}

Map<String, dynamic> createWebIdentityRequest(dynamic identitiesKeyedOnType) {
  final Map<String, dynamic> identitiesKeyedOnString = {};
  identitiesKeyedOnType.forEach((key, value) {
    final String? identity = convertIntIdentityToStringIdentity(key);
    if (identity != null) {
      identitiesKeyedOnString[identity] = value;
    }
  });
  return {'userIdentities': identitiesKeyedOnString};
}

String? convertIdentityNameToStringifiedNumber(String identityName) {
  switch (identityName) {
    case 'other':
      return '0';
    case 'customerid':
      return '1';
    case 'facebook':
      return '2';
    case 'twitter':
      return '3';
    case 'google':
      return '4';
    case 'microsoft':
      return '5';
    case 'yahoo':
      return '6';
    case 'email':
      return '7';
    // case 8 is 'alias' which will never be returned by the server
    case 'facebookcustomaudienceid':
      return '9';
    case 'other2':
      return '10';
    case 'other3':
      return '11';
    case 'other4':
      return '12';
    case 'other5':
      return '13';
    case 'other6':
      return '14';
    case 'other7':
      return '15';
    case 'other8':
      return '16';
    case 'other9':
      return '17';
    case 'other10':
      return '18';
    case 'mobile_number':
      return '19';
    case 'phone_number_2':
      return '20';
    case 'phone_number_3':
      return '21';
    default:
      print('You passed in an identity that is not supported on Web');
      return null;
  }
}

String convertUserIdentitiesJsonToStringifiedNumberJson(
    String userIdentitiesString) {
  final dynamic decoded = jsonDecode(userIdentitiesString);
  final Map<String, dynamic> userIdentitiesMapKeyedByStringifiedNumber = {};
  if (decoded is Map) {
    decoded.forEach((key, value) {
      final String? mappedKey =
          convertIdentityNameToStringifiedNumber(key.toString());
      if (mappedKey != null) {
        userIdentitiesMapKeyedByStringifiedNumber[mappedKey] = value;
      }
    });
  }
  return jsonEncode(userIdentitiesMapKeyedByStringifiedNumber);
}

List<Map<String, String?>> parseWebIdentityErrorsJson(String? errorsString) {
  final List<Map<String, String?>> errors = [];
  if (errorsString == null || errorsString.isEmpty) {
    return errors;
  }
  final dynamic decoded = jsonDecode(errorsString);
  if (decoded is List) {
    for (final dynamic error in decoded) {
      if (error is Map) {
        errors.add({
          'code': error['code']?.toString(),
          'message': error['message']?.toString(),
        });
      }
    }
  }
  return errors;
}

Map<String, dynamic> buildWebIdentityResult({
  required int? httpCode,
  required String? mpid,
  String? previousMpid,
  String? bodyMessage,
  List<Map<String, String?>>? parsedErrors,
}) {
  const String platform = 'web';
  final Map<String, dynamic> identityResult = {
    'mpid': mpid,
    'http_code': httpCode,
    'platform': platform,
  };

  List<Map<String, String?>>? errors;

  switch (httpCode) {
    case 200:
      errors = null;
      identityResult['previous_mpid'] = previousMpid;
      break;
    case 400:
    case 401:
    case 429:
      errors = parsedErrors != null
          ? List<Map<String, String?>>.from(parsedErrors)
          : <Map<String, String?>>[];
      if (errors.isEmpty) {
        errors = [
          {
            'code': httpCode.toString(),
            'message': 'Identity request failed with HTTP $httpCode',
          }
        ];
      }
      break;
    case -1:
    case -2:
    case -3:
    case -4:
    case -5:
      errors = [
        {'code': httpCode.toString(), 'message': bodyMessage}
      ];
      break;
    default:
      if (httpCode != null && httpCode >= 500) {
        errors = parsedErrors != null
            ? List<Map<String, String?>>.from(parsedErrors)
            : <Map<String, String?>>[];
        if (errors.isEmpty) {
          errors = [
            {
              'code': httpCode.toString(),
              'message': 'Identity request failed with HTTP $httpCode',
            }
          ];
        }
      } else {
        print(
            'The httpCode of $httpCode is not covered in the web implementation');
      }
  }

  if (errors != null) {
    identityResult['errors'] = errors;
  }

  return identityResult;
}

Map<String, dynamic> buildAliasRequestWithWindow({
  required String sourceMpid,
  required String destinationMpid,
  required int aliasMaxWindowDays,
  required int firstSeenTimeMs,
  int? lastSeenTimeMs,
  int? nowMs,
}) {
  final int timeNowInMs = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final int aliasMaxWindowInMs = aliasMaxWindowDays * 24 * 60 * 60 * 1000;
  final int minFirstSeenTimeMs = timeNowInMs - aliasMaxWindowInMs;
  int startTime = firstSeenTimeMs;
  final int endTime = lastSeenTimeMs ?? timeNowInMs;

  if (startTime < minFirstSeenTimeMs) {
    startTime = minFirstSeenTimeMs;
    if (endTime < startTime) {
      print(
          'Source User has not been seen in the last $aliasMaxWindowDays days. Alias request will likely fail');
    }
  }

  return <String, dynamic>{
    'destinationMpid': destinationMpid,
    'sourceMpid': sourceMpid,
    'startTime': startTime,
    'endTime': endTime,
  };
}
