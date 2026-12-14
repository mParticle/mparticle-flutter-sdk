import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:mparticle_flutter_sdk/src/web_helpers/identity_helpers_core.dart';

export 'package:mparticle_flutter_sdk/src/web_helpers/identity_helpers_core.dart';

String? stringifyJsValue(JSAny? value) {
  final JSObject json = globalContext.getProperty<JSObject>('JSON'.toJS);
  return json.callMethod<JSString?>('stringify'.toJS, value)?.toDart;
}

int? jsAnyToInt(JSAny? value) {
  final Object? dartValue = value?.dartify();
  if (dartValue is num) {
    return dartValue.toInt();
  }
  return null;
}

String? jsAnyToString(JSAny? value) {
  final Object? dartValue = value?.dartify();
  if (dartValue == null) {
    return null;
  }
  return dartValue.toString();
}

List<Map<String, String?>> convertJSErrorArraytoDartErrorList(JSObject result) {
  final JSAny? body = result.getProperty<JSAny?>('body'.toJS);
  if (body == null || body.isUndefinedOrNull || !body.typeofEquals('object')) {
    return <Map<String, String?>>[];
  }
  final JSObject bodyObj = body as JSObject;
  JSAny? jsErrors = bodyObj.getProperty<JSAny?>('errors'.toJS);
  if (jsErrors == null || jsErrors.isUndefinedOrNull) {
    jsErrors = bodyObj.getProperty<JSAny?>('Errors'.toJS);
  }
  final String? errorsString = stringifyJsValue(jsErrors);
  return parseWebIdentityErrorsJson(errorsString);
}

Map<String, dynamic> createAliasRequest(
  Map<dynamic, dynamic> aliasRequest,
  JSObject mParticle,
  JSObject mpIdentity,
) {
  final String sourceMpid = aliasRequest['sourceMpid'] as String;
  final String destinationMpid = aliasRequest['destinationMpid'] as String;

  final JSObject instance = mParticle.callMethod<JSObject>('getInstance'.toJS);
  final JSObject store = instance.getProperty<JSObject>('_Store'.toJS);
  final JSObject sdkConfig = store.getProperty<JSObject>('SDKConfig'.toJS);
  final int aliasMaxWindow =
      jsAnyToInt(sdkConfig.getProperty<JSAny?>('aliasMaxWindow'.toJS))!;

  final JSObject sourceUser = mpIdentity
      .callMethodVarArgs<JSObject>('getUser'.toJS, <JSAny?>[sourceMpid.toJS]);
  final int startTime =
      jsAnyToInt(sourceUser.callMethod<JSAny?>('getFirstSeenTime'.toJS))!;
  final int? endTime =
      jsAnyToInt(sourceUser.callMethod<JSAny?>('getLastSeenTime'.toJS));

  return buildAliasRequestWithWindow(
    sourceMpid: sourceMpid,
    destinationMpid: destinationMpid,
    aliasMaxWindowDays: aliasMaxWindow,
    firstSeenTimeMs: startTime,
    lastSeenTimeMs: endTime,
  );
}
