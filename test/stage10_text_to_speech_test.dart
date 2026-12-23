import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/screens/elder/fall_check_screen.dart';
import 'package:granpal/screens/elder/medication_reminder_screen.dart';
import 'package:granpal/screens/shared/role_selection_screen.dart';
import 'package:granpal/services/text_to_speech.dart';
import 'package:material_ui/material_ui.dart';

import 'support/settings_switches.dart';

class _TtsCall {
  const _TtsCall(this.method, {this.id, this.text});

  final String method;
  final String? id;
  final String? text;
}

class _FakeTtsEngine implements SpeechEngine {
  _FakeTtsEngine({this.acceptSpeak = true, this.throwOnSpeak = false});

  final bool acceptSpeak;
  final bool throwOnSpeak;
  final List<_TtsCall> calls = [];
  SpeechEngine? _previous;

  @override
  void Function(String id)? onDone;

  List<_TtsCall> get speaks =>
      calls.where((call) => call.method == 'speak').toList();

  List<_TtsCall> get stops =>
      calls.where((call) => call.method == 'stop').toList();

  void install() {
    _previous = TextToSpeech.engine;
    TextToSpeech.engine = this;
  }

  @override
  Future<bool> speak(String id, String text) async {
    // Like flutter_tts on the web preview: the plugin is missing.
    if (throwOnSpeak) throw MissingPluginException();
    calls.add(_TtsCall('speak', id: id, text: text));
    return acceptSpeak;
  }

  @override
  Future<void> stop() async {
    calls.add(const _TtsCall('stop'));
  }

  Future<void> sendComplete(String utteranceId) async {
    onDone?.call(utteranceId);
  }

  void uninstall() {
    final previous = _previous;
    if (previous != null) TextToSpeech.engine = previous;
    TextToSpeech.resetForTest();
  }
}

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).hitTestable());
  await tester.pumpAndSettle();
}

Future<void> _chooseDemoAction(WidgetTester tester, String label) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

void main() {
  tearDown(TextToSpeech.resetForTest);

  group('TextToSpeech service wrapper (Stage 10)', () {
    testWidgets(
      'a late "cancelled" report never ends the next sentence, a real interruption does',
      (tester) async {
        const channel = MethodChannel('flutter_tts');
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(channel, (_) async => 1);
        final previous = TextToSpeech.engine;
        TextToSpeech.engine = FlutterTtsSpeechEngine();
        addTearDown(() {
          messenger.setMockMethodCallHandler(channel, null);
          TextToSpeech.engine = previous;
        });
        Future<void> fromAndroid(String event) =>
            messenger.handlePlatformMessage(
              'flutter_tts',
              const StandardMethodCodec().encodeMethodCall(
                MethodCall(event, true),
              ),
              (_) {},
            );

        var done = 0;
        await TextToSpeech.speak('Send SOS to Maria and Nikos?');
        await fromAndroid('speak.onStart');
        await TextToSpeech.stop();
        await TextToSpeech.speak(
          'Okay, SOS cancelled.',
          onComplete: () => done++,
        );
        await fromAndroid('speak.onCancel'); // Belongs to the first sentence.
        expect(done, 0);

        // The screen reader interrupts the sentence being spoken: listening
        // must still start.
        await fromAndroid('speak.onStart');
        await fromAndroid('speak.onCancel');
        expect(done, 1);
      },
    );

    test('says times the way people do', () async {
      expect(spokenTime(20, 0), '8 o’clock in the evening');
      expect(spokenTime(8, 0), '8 o’clock in the morning');
      expect(spokenTime(14, 30), '2:30 in the afternoon');
      expect(spokenTime(9, 5), '9:05 in the morning');
      expect(spokenTime(22, 15), '10:15 at night');
      expect(spokenTime(12, 0), 'noon');
      expect(spokenTime(12, 45), '12:45 in the afternoon');
      expect(spokenTime(0, 0), 'midnight');
      expect(spokenTime(0, 30), '12:30 at night');
      expect(spokenTime(4, 59), '4:59 at night');
      expect(spokenTime(5, 0), '5 o’clock in the morning');

      // The reminder for a dose that is not due yet says its time.
      final db = InMemoryGranPalDatabase();
      await db.initialize(referenceTime: DateTime(2026, 12, 10, 9));
      final evening = (await db.getMedications()).singleWhere(
        (medication) => medication.formattedTime == '20:00',
      );
      expect(
        MedicationReminderScreen.spokenPrompt(evening, isDue: false),
        'Your next medication is Evening medication, 1 tablet, '
        'at 8 o’clock in the evening.',
      );
    });

    test(
      'uses the chosen voice only when it is already on the phone',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel('flutter_tts');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

        // Speaks one sentence on a phone with [voices] (`null`: the engine
        // cannot list them) and returns the voice that GranPal set, if any.
        Future<Object?> voiceSetFor(List<Map<String, String>>? voices) async {
          Object? chosen;
          messenger.setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getVoices') {
              if (voices == null) throw PlatformException(code: 'error');
              return voices;
            }
            if (call.method == 'setVoice') chosen = call.arguments;
            return 1;
          });
          final accepted = await FlutterTtsSpeechEngine().speak('a', 'Hello');
          expect(accepted, isTrue, reason: 'GranPal must always speak');
          return chosen;
        }

        const voice = FlutterTtsSpeechEngine.preferredVoice;
        const other = {'name': 'en-us-x-iog-local', 'locale': 'en-US'};
        expect(
          await voiceSetFor([
            other,
            {...voice, 'features': 'networkTimeoutMs'},
          ]),
          voice,
        );
        expect(
          await voiceSetFor([
            {...voice, 'features': 'networkTimeoutMs\tnotInstalled'},
          ]),
          isNull,
        );
        expect(await voiceSetFor([other]), isNull);
        expect(await voiceSetFor(null), isNull);
      },
    );

    test('sets the engine up once when two calls arrive together', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      const channel = MethodChannel('flutter_tts');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final methods = <String>[];
      var working = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (!working) throw PlatformException(code: 'not ready');
        methods.add(call.method);
        return 1;
      });

      final engine = FlutterTtsSpeechEngine();
      await expectLater(engine.stop(), throwsA(isA<PlatformException>()));
      working = true; // A failed setup is tried again.
      await Future.wait([engine.stop(), engine.speak('a', 'Hello')]);
      expect(methods.where((method) => method == 'setLanguage'), hasLength(1));
      expect(methods, containsAll(['stop', 'speak']));
    });

    test(
      'returns false and does not throw when no native handler exists',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        expect(await TextToSpeech.speak('Are you okay?'), isFalse);
        await expectLater(TextToSpeech.stop(), completes);
      },
    );

    test(
      'forwards speak/stop, fires matching onComplete, and ignores stale ids',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        final fake = _FakeTtsEngine()..install();
        addTearDown(fake.uninstall);

        final firstOwner = Object();
        final secondOwner = Object();
        var firstDone = 0;
        var secondDone = 0;

        expect(
          await TextToSpeech.speak(
            'First prompt',
            owner: firstOwner,
            onComplete: () => firstDone++,
          ),
          isTrue,
        );
        final firstId = fake.speaks.last.id!;

        expect(
          await TextToSpeech.speak(
            'Second prompt',
            owner: secondOwner,
            onComplete: () => secondDone++,
          ),
          isTrue,
        );
        final secondId = fake.speaks.last.id!;

        // First owner disposing must not silence the newer owner.
        await TextToSpeech.stop(owner: firstOwner);
        expect(fake.stops, isEmpty);

        // A late onComplete from the first utterance is ignored.
        await fake.sendComplete(firstId);
        expect(firstDone, 0);
        expect(secondDone, 0);

        // Completion of the active utterance fires its callback once.
        await fake.sendComplete(secondId);
        expect(secondDone, 1);

        // Repeating onComplete is idempotent.
        await fake.sendComplete(secondId);
        expect(secondDone, 1);
      },
    );
  });

  group('S0 Read this screen aloud (Stage 10)', () {
    testWidgets(
      'shows Figma Reading aloud state while speaking and returns to Welcome on completion or stop',
      (tester) async {
        final fake = _FakeTtsEngine()..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final db = InMemoryGranPalDatabase();
        await tester.pumpWidget(
          GranPalApp(database: db, clock: () => DateTime(2026, 12, 10, 14, 5)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Welcome!'), findsOneWidget);
        expect(find.text('Reading aloud…'), findsNothing);

        await _tap(tester, 'Read this screen aloud');
        expect(find.text('Reading aloud…'), findsOneWidget);
        expect(find.text('Welcome!'), findsNothing);
        expect(fake.speaks, hasLength(1));
        expect(fake.speaks.single.text, RoleSelectionScreen.spokenPrompt);

        // Native engine completes speech -> returns to Welcome!.
        await fake.sendComplete(fake.speaks.single.id!);
        await tester.pump();
        expect(find.text('Welcome!'), findsOneWidget);
        expect(find.text('Reading aloud…'), findsNothing);

        // Start again and tap button to stop early.
        await _tap(tester, 'Read this screen aloud');
        expect(find.text('Reading aloud…'), findsOneWidget);
        await _tap(tester, 'Read this screen aloud');
        expect(find.text('Welcome!'), findsOneWidget);
        expect(fake.stops, hasLength(1));

        // Start again and select a role -> stops speech before leaving S0.
        await _tap(tester, 'Read this screen aloud');
        expect(find.text('Reading aloud…'), findsOneWidget);
        await _tap(tester, AppRole.elder.label);
        expect(fake.stops, hasLength(2));
      },
    );

    testWidgets(
      'does not get stuck on Reading aloud when platform TTS is unavailable (web stand-in)',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final db = InMemoryGranPalDatabase();
        await tester.pumpWidget(
          GranPalApp(database: db, clock: () => DateTime(2026, 12, 10, 14, 5)),
        );
        await tester.pumpAndSettle();

        // Web preview stand-in: the speech plugin is missing.
        final missing = _FakeTtsEngine(throwOnSpeak: true)..install();
        addTearDown(missing.uninstall);
        await _tap(tester, 'Read this screen aloud');
        expect(find.text('Welcome!'), findsOneWidget);
        expect(find.text('Reading aloud…'), findsNothing);

        // Also stays on Welcome! when the Android engine rejects speak().
        final failing = _FakeTtsEngine(acceptSpeak: false)..install();
        addTearDown(failing.uninstall);
        await _tap(tester, 'Read this screen aloud');
        expect(failing.speaks, hasLength(1));
        expect(find.text('Welcome!'), findsOneWidget);
        expect(find.text('Reading aloud…'), findsNothing);
      },
    );

    testWidgets('S0 Reading aloud state stays usable at 200% font size', (
      tester,
    ) async {
      final fake = _FakeTtsEngine()..install();
      addTearDown(fake.uninstall);
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = 2.625;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final db = InMemoryGranPalDatabase();
      await tester.pumpWidget(
        GranPalApp(database: db, clock: () => DateTime(2026, 12, 10, 14, 5)),
      );
      await tester.pumpAndSettle();

      final readButton = find.text('Read this screen aloud');
      await tester.ensureVisible(readButton);
      await tester.pumpAndSettle();
      await tester.tap(readButton);
      await tester.pumpAndSettle();

      expect(find.text('Reading aloud…'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('E2 and E4 voice prompts respect C8 setting (Stage 10)', () {
    testWidgets(
      'E2 speaks Are you okay and stops on response when C8 voice prompts is on',
      (tester) async {
        final fake = _FakeTtsEngine()..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(
            selectedRole: AppRole.elder,
            voicePromptsEnabled: true,
          ),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        await _chooseDemoAction(tester, 'Trigger fall');
        expect(fake.speaks, hasLength(1));
        expect(fake.speaks.single.text, FallCheckScreen.spokenPrompt);
        expect(fake.speaks.single.text, contains('Are you okay?'));

        await _tap(tester, 'I’m OK');
        expect(fake.stops, isNotEmpty);
      },
    );

    testWidgets('E2 stays silent when C8 voice prompts is turned off', (
      tester,
    ) async {
      final fake = _FakeTtsEngine()..install();
      addTearDown(fake.uninstall);
      await tester.binding.setSurfaceSize(const Size(412, 917));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final now = DateTime(2026, 12, 10, 14, 5);
      final db = InMemoryGranPalDatabase();
      await db.initialize(referenceTime: now);
      await db.saveSettings(
        const AppSettings(
          selectedRole: AppRole.elder,
          voicePromptsEnabled: false,
        ),
      );
      await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
      await tester.pumpAndSettle();

      await _chooseDemoAction(tester, 'Trigger fall');
      expect(fake.speaks, isEmpty);

      await _tap(tester, 'I’m OK');
      expect(fake.speaks, isEmpty);
    });

    testWidgets(
      'E4 reads the reminder aloud when C8 voice prompts is on and stays silent when turned off in C8',
      (tester) async {
        final fake = _FakeTtsEngine()..install();
        addTearDown(fake.uninstall);
        await tester.binding.setSurfaceSize(const Size(412, 917));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final now = DateTime(2026, 12, 10, 14, 5);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          const AppSettings(
            selectedRole: AppRole.elder,
            voicePromptsEnabled: true,
          ),
        );
        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        final vitaminD = (await db.getMedications()).singleWhere(
          (medication) => medication.name == 'Vitamin D',
        );

        await _tap(tester, 'Open reminder');
        expect(fake.speaks, hasLength(1));
        expect(
          fake.speaks.single.text,
          MedicationReminderScreen.spokenPrompt(vitaminD, isDue: true),
        );
        expect(fake.speaks.single.text, contains('Vitamin D'));
        expect(fake.speaks.single.text, contains('1 tablet'));

        await _tap(tester, 'Remind me later');
        expect(fake.stops, isNotEmpty);

        // Switch to caregiver, turn Voice prompts off in C8, switch back.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.caregiver.label);
        await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
        await tester.pumpAndSettle();
        await _tap(tester, 'Grandpa’s settings');
        await tapSettingsSwitch(tester, 'Voice prompts');
        await _tap(tester, 'Save changes');
        await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
        await tester.pumpAndSettle();
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, AppRole.elder.label);

        fake.calls.clear();
        await _tap(tester, 'Open reminder');
        expect(fake.speaks, isEmpty);
      },
    );
  });
}
