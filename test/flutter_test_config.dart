import 'dart:async';

import 'support/android_stand_ins.dart';

/// Runs before every test file: the real Android packages are replaced with
/// stand-ins, so tests never call Android (see `support/android_stand_ins`).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  useAndroidStandIns();
  await testMain();
}
