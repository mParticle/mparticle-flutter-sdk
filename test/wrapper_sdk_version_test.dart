import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The iOS plugin reports this package's version to mParticle as the wrapper SDK version, which the Rokt kit sends
// on every Rokt request. It is a literal that scripts/bump-version.sh writes, so it must match pubspec.yaml.
void main() {
  test('the iOS plugin reports the package version as the wrapper SDK version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(r'^version: (\S+)$', multiLine: true).firstMatch(pubspec)!.group(1);

    final plugin = File(
      'ios/mparticle_flutter_sdk/Sources/mparticle_flutter_sdk/MparticleFlutterSdkPlugin.swift',
    ).readAsStringSync();
    final declared = RegExp(r'^\s*static let wrapperSdkVersion = "([^"]*)"$', multiLine: true)
        .firstMatch(plugin)
        ?.group(1);

    expect(declared, version);
    expect(plugin, isNot(contains('MPWrapperSdk.flutter, version: ""')));
  });
}
