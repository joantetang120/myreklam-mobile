import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:myreklam/firebase_options.dart';

void main() {
  test('Runner, FlutterFire and the bundled Apple config use one iOS app', () {
    const bundle = 'com.myreklam.app';
    const options = DefaultFirebaseOptions.ios;
    final project = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();
    final plist = File(
      'ios/Runner/GoogleService-Info.plist',
    ).readAsStringSync();
    final info = File('ios/Runner/Info.plist').readAsStringSync();
    final flutter = jsonDecode(File('firebase.json').readAsStringSync());
    final configs =
        flutter['flutter']['platforms']['dart']['lib/firebase_options.dart']['configurations'];

    String field(String name) => RegExp(
      '<key>$name</key>\\s*<string>([^<]+)</string>',
    ).firstMatch(plist)!.group(1)!;

    expect(options.iosBundleId, bundle);
    expect(field('BUNDLE_ID'), bundle);
    expect(field('GOOGLE_APP_ID'), options.appId);
    expect(field('PROJECT_ID'), options.projectId);
    expect(field('GCM_SENDER_ID'), options.messagingSenderId);
    expect(field('CLIENT_ID'), options.iosClientId);
    expect(info, contains(field('REVERSED_CLIENT_ID')));
    expect(configs['ios'], options.appId);
    expect(configs['android'], DefaultFirebaseOptions.android.appId);
    expect(project, contains('PRODUCT_BUNDLE_IDENTIFIER = $bundle;'));
    expect(project, contains('GoogleService-Info.plist in Resources */,'));
    expect(
      project,
      contains('CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;'),
    );
    expect(
      File('ios/Runner/Runner.entitlements').readAsStringSync(),
      contains('<key>aps-environment</key>'),
    );
  });
}
