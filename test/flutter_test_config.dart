import 'dart:async';

import 'package:granpal/widgets/molecules/granpal_map_card.dart';

import 'support/android_stand_ins.dart';

/// Runs before every test file: the real Android packages are replaced with
/// stand-ins, so tests never call Android (see `support/android_stand_ins`),
/// and map cards show Figma's drawn map instead of downloading OpenStreetMap
/// tiles. `test/widgets/map_card_test.dart` turns the real map on, with
/// tiles served from memory.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  useAndroidStandIns();
  GranPalMapCard.tileSource = MapTileSource.none;
  await testMain();
}
