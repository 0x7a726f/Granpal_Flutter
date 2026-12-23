import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/data/repositories/sqflite_granpal_database.dart';
import 'package:granpal/main.dart';
import 'package:granpal/screens/elder/fall_check_screen.dart';
import 'package:granpal/screens/elder/medication_reminder_screen.dart';
import 'package:granpal/screens/elder/voice_assistant_screen.dart';
import 'package:granpal/services/route_observer.dart';
import 'package:granpal/services/speech_recognition.dart';
import 'package:granpal/services/text_to_speech.dart';
import 'package:granpal/services/voice_intent_classifier.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/atoms/granpal_suggestion_chip.dart';
import 'package:granpal/widgets/molecules/granpal_voice_hints.dart';
import 'package:granpal/widgets/molecules/granpal_voice_indicator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/android_stand_ins.dart';

class _FakeTtsEngine implements SpeechEngine {
  final List<String> spoken = [];
  int stopCount = 0;
  String? activeId;
  bool autoComplete = true;

  @override
  void Function(String id)? onDone;

  @override
  Future<bool> speak(String id, String text) async {
    spoken.add(text);
    activeId = id;
    if (autoComplete) {
      Future<void>.microtask(() {
        if (activeId == id) {
          activeId = null;
          onDone?.call(id);
        }
      });
    }
    return true;
  }

  void completeActive() {
    final id = activeId;
    if (id != null) {
      activeId = null;
      onDone?.call(id);
    }
  }

  @override
  Future<void> stop() async {
    stopCount++;
    activeId = null;
  }
}

class _FakeSpeechRecognitionEngine implements SpeechRecognitionEngine {
  bool available = true;
  bool permission = true;
  int requestPermissionCount = 0;
  int startCount = 0;
  int cancelCount = 0;
  int stopCount = 0;
  bool isListening = false;
  bool allowPartialFallback = true;

  SpeechTranscriptCallback? _onResult;
  VoidCallback? _onNoMatch;
  void Function(String error)? _onError;
  VoidCallback? _onDone;

  @override
  Future<bool> hasPermission() async => permission;

  @override
  Future<bool> requestPermission() async {
    requestPermissionCount++;
    return permission;
  }

  @override
  Future<bool> startListening({
    required SpeechTranscriptCallback onResult,
    VoidCallback? onNoMatch,
    void Function(String error)? onError,
    VoidCallback? onDone,
    Duration listenFor = const Duration(seconds: 12),
    Duration pauseFor = const Duration(seconds: 3),
    bool allowPartialFallback = true,
  }) async {
    startCount++;
    if (!available || !permission) return false;
    isListening = true;
    this.allowPartialFallback = allowPartialFallback;
    _onResult = onResult;
    _onNoMatch = onNoMatch;
    _onError = onError;
    _onDone = onDone;
    return true;
  }

  void emitResult(String words, {bool isFinal = true}) {
    if (isFinal) isListening = false;
    _onResult?.call(words, isFinal: isFinal);
  }

  void emitNoMatch() {
    isListening = false;
    _onNoMatch?.call();
  }

  void emitError(String error) {
    isListening = false;
    _onError?.call(error);
  }

  void emitDone() {
    isListening = false;
    _onDone?.call();
  }

  @override
  Future<void> stop() async {
    stopCount++;
    isListening = false;
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
    isListening = false;
    _onResult = null;
    _onNoMatch = null;
    _onError = null;
    _onDone = null;
  }
}

void _setPhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 917);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<GranPalRepository> _elderRepo({bool voicePrompts = true}) async {
  final db = InMemoryGranPalDatabase();
  final repo = GranPalRepository(
    db,
    clock: () => DateTime(2026, 12, 18, 14, 5),
  );
  await repo.initialize();
  await repo.selectRole(AppRole.elder);
  if (!voicePrompts) {
    await repo.updateElderSettings(voicePromptsEnabled: false);
  }
  return repo;
}

/// Opens E3 above an empty home page, so that closing it can be checked.
Future<void> _openVoiceAssistant(
  WidgetTester tester,
  GranPalRepository repo,
) async {
  final navKey = GlobalKey<NavigatorState>();
  await tester.pumpWidget(
    MaterialApp(
      navigatorKey: navKey,
      theme: GranPalTheme.light(),
      home: const SizedBox(),
    ),
  );
  unawaited(
    navKey.currentState!.push<VoiceAssistantOutcome>(
      MaterialPageRoute(
        builder: (_) => VoiceAssistantScreen(
          repository: repo,
          onCallFamily: (_, _) async {},
          processingDelay: Duration.zero,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void _pauseApp(WidgetTester tester) => const [
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
].forEach(tester.binding.handleAppLifecycleStateChanged);

void _resumeApp(WidgetTester tester) => const [
  AppLifecycleState.hidden,
  AppLifecycleState.inactive,
  AppLifecycleState.resumed,
].forEach(tester.binding.handleAppLifecycleStateChanged);

void main() {
  tearDown(() {
    useAndroidStandIns();
    TextToSpeech.resetForTest();
    SpeechRecognition.resetForTest();
  });

  group('VoiceIntentClassifier (bundled on-device ML model)', () {
    test('automatic SOS requires a complete emergency request', () {
      for (final phrase in [
        'Help',
        'I need help',
        'Send a help alert',
        'Please send an SOS right now',
        'I fell and cannot get up',
        "I can't breathe",
        'S.O.S.',
      ]) {
        expect(
          VoiceIntentClassifier.classify(phrase).intent,
          VoiceIntent.sendSos,
          reason: phrase,
        );
        expect(
          VoiceIntentClassifier.isClearSos(phrase),
          isTrue,
          reason: phrase,
        );
      }
      for (final phrase in [
        'Stop SOS',
        'I fell asleep on the sofa',
        'I do not want to send an alert',
        'Help me find my glasses',
        'Can you help me remember my dinner',
        'Help me set an alarm',
        'Help I cannot find my phone',
        'I need help finding my keys',
        'She said I need help',
        'How do I send SOS?',
        'Can you help me?',
        'I need help with my medication',
        'I fell in love',
      ]) {
        expect(
          VoiceIntentClassifier.isClearSos(phrase),
          isFalse,
          reason: phrase,
        );
      }
      for (final phrase in [
        'Stop SOS',
        'Help me find my glasses',
        'I fell asleep on the sofa',
        'I do not want to send an alert',
      ]) {
        expect(
          VoiceIntentClassifier.classify(phrase).intent,
          isNot(VoiceIntent.sendSos),
          reason: phrase,
        );
      }
      expect(VoiceIntentClassifier.isSosCancellation('Stop SOS'), isTrue);
      expect(
        VoiceIntentClassifier.isSosCancellation('Do not cancel SOS'),
        isFalse,
      );
      expect(VoiceIntentClassifier.confirmsSos('yes'), isTrue);
      expect(VoiceIntentClassifier.confirmsSos('yes, the TV is on'), isFalse);
    });

    test('classifies Figma chip phrases with high confidence', () {
      expect(
        VoiceIntentClassifier.classify('Call my daughter').intent,
        VoiceIntent.callFamily,
      );
      expect(
        VoiceIntentClassifier.classify('Send a help alert').intent,
        VoiceIntent.sendSos,
      );
      expect(
        VoiceIntentClassifier.classify('I’m fine').intent,
        VoiceIntent.confirmOk,
      );
    });

    test(
      'handles unseen negation phrases safely ("I\'m not fine" -> sendSos)',
      () {
        for (final phrase in const [
          "I'm not fine",
          'I am not fine at all',
          "I'm not okay",
          "I don't feel well",
          "I'm not alright",
        ]) {
          final pred = VoiceIntentClassifier.classify(phrase);
          expect(
            pred.intent,
            VoiceIntent.sendSos,
            reason: '$phrase should classify as sendSos, got ${pred.intent}',
          );
          expect(pred.confidence, greaterThanOrEqualTo(0.50));
        }

        // Negated SOS / false alarm phrases must NOT trigger SOS.
        for (final phrase in const [
          'Do not send SOS, it was a false alarm',
          "I don't need help, everything is alright",
          'All good here, no problem',
          "No worries, I'm totally fine",
        ]) {
          final pred = VoiceIntentClassifier.classify(phrase);
          expect(
            pred.intent,
            VoiceIntent.confirmOk,
            reason: '$phrase should classify as confirmOk, got ${pred.intent}',
          );
        }
      },
    );

    test('isClearOk accepts only plain OK words, and never a question', () {
      for (final phrase in const [
        "I don't think I'm okay",
        'I don’t think I’m okay',
        "I'm fine but my leg hurts",
        "I'm ok but I hurt my arm",
        "I'm okay no wait I need help",
        'I aint fine',
        'I am far from okay',
        "don't send help",
        "I'm okay I broke my hip",
        "I'm fine I'm on the floor",
        "I'm okay I hit my head",
        "I am okay I'm injured",
        "I'm okay I need someone",
        'okay emergency',
        "maybe I'm okay",
        "I'm not fine",
        'okay 112',
        'okay βοήθεια',
        'am I okay',
        'GranPal, am I okay?',
        '',
      ]) {
        expect(
          VoiceIntentClassifier.isClearOk(phrase),
          isFalse,
          reason: phrase,
        );
      }
      for (final phrase in const [
        "I'm fine",
        'I’m fine',
        "I'm OK",
        "I'm OK thank you",
        "yes I'm okay thank you",
        'okay',
        'all good',
        'I feel fine',
        'it was a false alarm',
      ]) {
        expect(VoiceIntentClassifier.isClearOk(phrase), isTrue, reason: phrase);
        expect(
          VoiceIntentClassifier.classify(phrase).intent,
          VoiceIntent.confirmOk,
          reason: phrase,
        );
      }
    });

    test('isClearTaken blocks questions, plans and wrong doses', () {
      for (final phrase in const [
        'should I take it',
        'did I take it',
        'I took half',
        'I took the wrong pill',
        'Maria took it',
        'I think I took it',
        'I took two',
        'I took it yesterday',
        'I probably took it',
        'nobody took it',
      ]) {
        expect(
          VoiceIntentClassifier.isClearTaken(phrase),
          isFalse,
          reason: phrase,
        );
      }
      for (final phrase in const [
        'I took it',
        "I've taken it",
        "yes, I've taken my pill",
        'done',
      ]) {
        expect(
          VoiceIntentClassifier.isClearTaken(phrase),
          isTrue,
          reason: phrase,
        );
        expect(
          VoiceIntentClassifier.classifyMedicationReply(phrase).intent,
          MedicationVoiceIntent.confirmTaken,
          reason: phrase,
        );
      }
    });

    test('generalizes to unseen SOS, call family, and unrelated requests', () {
      for (final phrase in const [
        'Please send an SOS right now',
        'I slipped in the bathroom and hurt my knee',
        'Alert my family immediately',
        'I feel really dizzy and might collapse',
        'Can someone help me I fell',
      ]) {
        expect(
          VoiceIntentClassifier.classify(phrase).intent,
          VoiceIntent.sendSos,
          reason: phrase,
        );
      }

      for (final phrase in const [
        'Could you ring Maria for me',
        'Please dial my daughter',
        'I would like to speak with Nikos',
        'Put my son on the phone',
        'Give my family a call',
      ]) {
        expect(
          VoiceIntentClassifier.classify(phrase).intent,
          VoiceIntent.callFamily,
          reason: phrase,
        );
      }

      for (final phrase in const [
        "What's the forecast for the weekend",
        'Play classical piano music',
        'How many hours until sunset',
        'Turn down the television volume',
        'Order groceries for tomorrow',
        'What year was Athens founded',
        '',
        '   ',
        'qwerty zxcvbn',
      ]) {
        expect(
          VoiceIntentClassifier.classify(phrase).intent,
          VoiceIntent.unknown,
          reason: phrase,
        );
      }
    });

    test('classifies E4 medication replies including negated phrases', () {
      expect(
        VoiceIntentClassifier.classifyMedicationReply(
          'Yes I already swallowed my pill',
        ).intent,
        MedicationVoiceIntent.confirmTaken,
      );
      expect(
        VoiceIntentClassifier.classifyMedicationReply('I just took the vitamin')
            .intent,
        MedicationVoiceIntent.confirmTaken,
      );
      expect(
        VoiceIntentClassifier.classifyMedicationReply(
          "I haven't taken my tablet yet",
        ).intent,
        MedicationVoiceIntent.snoozeLater,
      );
      expect(
        VoiceIntentClassifier.classifyMedicationReply(
          "No I didn't take my medicine",
        ).intent,
        MedicationVoiceIntent.snoozeLater,
      );
      expect(
        VoiceIntentClassifier.classifyMedicationReply(
          'Remind me again in fifteen minutes',
        ).intent,
        MedicationVoiceIntent.snoozeLater,
      );
      expect(
        VoiceIntentClassifier.classifyMedicationReply(
          'What is the weather forecast',
        ).intent,
        MedicationVoiceIntent.unknown,
      );
    });

    test(
      'rejects OOV first-person distress and non-confirmation phrases safely',
      () {
        // Emergency phrases and dotted/apostrophe-less inputs.
        for (final phrase in const [
          "I'm choking please help",
          'I am having a heart attack',
          "I'm stuck and can't walk",
          'Please call 911',
          'S.O.S.',
        ]) {
          expect(
            VoiceIntentClassifier.classify(phrase).intent,
            VoiceIntent.sendSos,
            reason: phrase,
          );
        }

        // Apostrophe-less negation and negated injury must NOT trigger SOS.
        for (final phrase in const [
          'dont send sos',
          'o.k.',
          "I'm not hurt at all",
        ]) {
          expect(
            VoiceIntentClassifier.classify(phrase).intent,
            VoiceIntent.confirmOk,
            reason: phrase,
          );
        }

        // OOV first-person utterances and bare stopwords must NEVER classify as
        // confirmOk or sendSos.
        for (final phrase in const [
          "I'm hallucinating",
          'I',
          'I am',
          'Good evening GranPal',
        ]) {
          expect(
            VoiceIntentClassifier.classify(phrase).intent,
            VoiceIntent.unknown,
            reason: phrase,
          );
        }

        // E4 medication safety: dropped, lost, distress, or bare stopwords must
        // NEVER confirm a dose as taken!
        for (final phrase in const [
          'I dropped my tablet on the floor',
          'I misplaced it',
          'Skip it',
          'I am out of pills',
          'I feel dizzy and need help',
          'it',
          'I',
        ]) {
          expect(
            VoiceIntentClassifier.classifyMedicationReply(phrase).intent,
            MedicationVoiceIntent.unknown,
            reason: phrase,
          );
        }
        expect(
          VoiceIntentClassifier.classifyMedicationReply(
            'I forgot to take my medicine',
          ).intent,
          MedicationVoiceIntent.snoozeLater,
        );
      },
    );
  });

  group('SpeechRecognition owner isolation', () {
    testWidgets(
      'device partial results cannot become final in strict sessions',
      (tester) async {
        const channel = MethodChannel('plugin.csdcorp.com/speech_to_text');
        final messenger = tester.binding.defaultBinaryMessenger;
        Future<void> fromAndroid(String method, String value) =>
            messenger.handlePlatformMessage(
              channel.name,
              const StandardMethodCodec().encodeMethodCall(
                MethodCall(method, value),
              ),
              (_) {},
            );
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'listen') {
            await fromAndroid('notifyStatus', 'listening');
          }
          return true;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        final engine = PackageSpeechRecognitionEngine();
        final finals = <String>[];
        var noMatches = 0;
        Future<void> start({required bool strict}) async {
          // The public SpeechRecognition wrapper ends the previous session
          // before starting another, including the plugin's own listen timer.
          await engine.cancel();
          expect(
            await engine.startListening(
              allowPartialFallback: !strict,
              onResult: (words, {required isFinal}) {
                if (isFinal) finals.add(words);
              },
              onNoMatch: () => noMatches++,
            ),
            isTrue,
          );
        }

        Future<void> words(String text, int resultType) => fromAndroid(
          'textRecognition',
          jsonEncode({
            'alternates': [
              {'recognizedWords': text, 'confidence': 0.9},
            ],
            'resultType': resultType,
          }),
        );

        await start(strict: true);
        await words('Help me', 0);
        await engine.stop();
        await tester.pump(const Duration(seconds: 3));
        expect(
          finals,
          isEmpty,
        ); // The package itself must not promote partials.
        await fromAndroid('notifyStatus', 'notListening');
        await tester.pump(const Duration(milliseconds: 1300));
        expect(
          finals,
          isEmpty,
        ); // GranPal's fallback must not promote them either.
        expect(noMatches, 1);

        await start(strict: true);
        await words('I do not want to send', 0);
        await fromAndroid('notifyStatus', 'doneNoResult');
        expect(finals, isEmpty);
        expect(noMatches, 2);

        await start(strict: true);
        await words('I need help', 2);
        expect(finals, ['I need help']);

        await start(strict: false);
        await words('I am okay', 0);
        await fromAndroid('notifyStatus', 'doneNoResult');
        expect(finals, ['I need help', 'I am okay']); // E2/E4 fallback remains.
        await engine.cancel();
      },
    );

    test('outgoing owner cancel does not stop newer owner session', () async {
      final fake = _FakeSpeechRecognitionEngine();
      SpeechRecognition.engine = fake;
      final oldOwner = Object();
      final newOwner = Object();
      final received = <String>[];

      await SpeechRecognition.startListening(
        owner: oldOwner,
        onResult: (words, {required isFinal}) => received.add('old:$words'),
      );
      await SpeechRecognition.startListening(
        owner: newOwner,
        onResult: (words, {required isFinal}) => received.add('new:$words'),
      );

      // Stale owner calls cancel -> must be ignored.
      await SpeechRecognition.cancel(owner: oldOwner);
      expect(fake.isListening, isTrue);

      fake.emitResult('I am fine');
      expect(received, ['new:I am fine']);
    });
  });

  group('Stage 11 Figma atoms & molecules', () {
    testWidgets('GranPalSuggestionChip is 44 dp high, pill, 20 dp mic icon', (
      tester,
    ) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: Scaffold(
            body: Center(
              child: GranPalSuggestionChip(
                label: '“Call my daughter”',
                onTap: () => tapped = true,
              ),
            ),
          ),
        ),
      );

      final chipRect = tester.getRect(find.byType(GranPalSuggestionChip));
      expect(chipRect.height, equals(44));
      final icon = tester.widget<Icon>(find.byIcon(Icons.mic_none));
      expect(icon.size, equals(20));

      final material = tester.widget<Material>(
        find.descendant(
          of: find.byType(GranPalSuggestionChip),
          matching: find.byType(Material),
        ),
      );
      expect(material.shape, isA<StadiumBorder>());

      await tester.tap(find.byType(GranPalSuggestionChip));
      expect(tapped, isTrue);
    });

    testWidgets('GranPalVoiceIndicator renders 170 dp circle and 3 states', (
      tester,
    ) async {
      for (final (state, expectedText) in const [
        (VoiceIndicatorState.listening, 'Listening…'),
        (VoiceIndicatorState.processing, 'Processing…'),
        (VoiceIndicatorState.notUnderstood, 'Please repeat'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            home: Scaffold(
              body: Center(child: GranPalVoiceIndicator(state: state)),
            ),
          ),
        );
        expect(find.text(expectedText), findsOneWidget);
        final rect = tester.getRect(find.byType(GranPalVoiceIndicator));
        expect(rect.width, equals(170));
        expect(rect.height, equals(170));
      }
    });

    testWidgets('GranPalVoiceHints displays overline and 3 tappable chips', (
      tester,
    ) async {
      VoicePromptOption? chosen;
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: Scaffold(
            body: GranPalVoiceHints(
              options: GranPalDemoConstants.voiceAssistantOptions,
              onOptionSelected: (option) => chosen = option,
            ),
          ),
        ),
      );

      expect(find.text('YOU CAN SAY'), findsOneWidget);
      expect(find.text('“Call my daughter”'), findsOneWidget);
      expect(find.text('“Send a help alert”'), findsOneWidget);
      expect(find.text('“I’m fine”'), findsOneWidget);

      await tester.tap(find.text('“Send a help alert”'));
      expect(chosen?.action, VoiceCommandAction.sendSos);
    });
  });

  group('E3 Voice Assistant screen & end-to-end flows', () {
    testWidgets(
      'waits for TTS greeting before listening, and "I\'m fine" shows Processing then returns to E1',
      (tester) async {
        _setPhoneSize(tester);
        final tts = _FakeTtsEngine()..autoComplete = false;
        final stt = _FakeSpeechRecognitionEngine();
        TextToSpeech.engine = tts;
        SpeechRecognition.engine = stt;

        final repo = await _elderRepo();
        VoiceAssistantOutcome? outcome;
        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    outcome = await Navigator.of(context)
                        .push<VoiceAssistantOutcome>(
                          MaterialPageRoute(
                            builder: (_) => VoiceAssistantScreen(
                              repository: repo,
                              onCallFamily: (_, _) async {},
                              processingDelay: const Duration(
                                milliseconds: 200,
                              ),
                            ),
                          ),
                        );
                  },
                  child: const Text('Open E3'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open E3'));
        await tester.pumpAndSettle();

        expect(tts.spoken, ['How can I help?']);
        // Mic waits until TTS greeting finishes so Android does not hear itself.
        expect(stt.startCount, 0);

        tts.completeActive();
        await tester.pump();
        expect(stt.startCount, 1);
        expect(find.text('Listening…'), findsOneWidget);

        // Speak "I'm fine" -> Processing… -> returns confirmOk with spoken reply.
        stt.emitResult("I'm fine");
        await tester.pump();
        expect(find.text('Processing…'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 250));
        await tester.pumpAndSettle();

        expect(outcome, VoiceAssistantOutcome.confirmOk);
        expect(tts.spoken.last, 'Glad you’re okay. Returning home.');
        expect(repo.activeEmergencyAlert, isNull);
      },
    );

    testWidgets(
      'chip "Send a help alert" and bottom Send SOS always confirm first; cancelling sends nothing',
      (tester) async {
        _setPhoneSize(tester);
        final tts = _FakeTtsEngine();
        final stt = _FakeSpeechRecognitionEngine();
        TextToSpeech.engine = tts;
        SpeechRecognition.engine = stt;

        final repo = await _elderRepo();
        final initialAlertCount = repo.alerts.length;
        VoiceAssistantOutcome? outcome;

        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    outcome = await Navigator.of(context)
                        .push<VoiceAssistantOutcome>(
                          MaterialPageRoute(
                            builder: (_) => VoiceAssistantScreen(
                              repository: repo,
                              onCallFamily: (_, _) async {},
                              processingDelay: const Duration(milliseconds: 50),
                            ),
                          ),
                        );
                  },
                  child: const Text('Open E3'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open E3'));
        await tester.pumpAndSettle();

        // Tap the Figma suggestion chip -> Processing -> confirmation dialog.
        await tester.tap(find.text('“Send a help alert”'));
        await tester.pump();
        expect(find.text('Processing…'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.pumpAndSettle();

        expect(find.text('Send SOS to Maria and Nikos?'), findsOneWidget);

        // Cancel inside the dialog -> sends nothing, stays on E3.
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Cancel'),
          ),
        );
        await tester.pumpAndSettle();

        expect(outcome, isNull);
        expect(repo.alerts.length, initialAlertCount);
        expect(find.text('SOS cancelled. Nothing was sent.'), findsOneWidget);

        // Bottom emergency Send SOS button also asks for confirmation first.
        await tester.ensureVisible(find.text('Send SOS'));
        await tester.tap(find.text('Send SOS'));
        await tester.pumpAndSettle();
        expect(find.text('Send SOS to Maria and Nikos?'), findsOneWidget);

        // Confirm -> returns sendSos.
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Send SOS'),
          ),
        );
        await tester.pumpAndSettle();

        expect(outcome, VoiceAssistantOutcome.sendSos);
        expect(tts.spoken.last, 'Sending SOS alert now.');
      },
    );

    for (final phrase in ['Send a help alert', 'I need help']) {
      testWidgets(
        'spoken "$phrase" sends SOS after five seconds without a tap',
        (tester) async {
          _setPhoneSize(tester);
          final tts = _FakeTtsEngine();
          final stt = _FakeSpeechRecognitionEngine();
          TextToSpeech.engine = tts;
          SpeechRecognition.engine = stt;

          final db = InMemoryGranPalDatabase();
          DateTime clock() => DateTime(2026, 12, 18, 14, 5);
          await tester.pumpWidget(GranPalApp(database: db, clock: clock));
          await tester.pumpAndSettle();
          await tester.tap(find.text(AppRole.elder.label));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text('Voice assistant'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Voice assistant'));
          await tester.pumpAndSettle();
          expect(stt.isListening, isTrue);
          expect(stt.allowPartialFallback, isFalse);

          // A partial transcription must not act on the request.
          stt.emitResult(phrase, isFinal: false);
          await tester.pump(const Duration(milliseconds: 500));
          expect(find.text('How can I help?'), findsOneWidget);
          expect(
            (await db.getAlerts()).where((alert) => alert.isActive),
            isEmpty,
          );

          // The final spoken request starts a hands-free cancellation window.
          stt.emitResult(phrase);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pumpAndSettle();
          expect(find.byType(Dialog), findsNothing);
          expect(
            find.textContaining('Sending SOS in 5 seconds'),
            findsOneWidget,
          );
          expect(stt.isListening, isTrue);
          await tester.pump(const Duration(seconds: 4));
          expect(
            (await db.getAlerts()).where((alert) => alert.isActive),
            isEmpty,
          );
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(find.text('SOS sent'), findsOneWidget);
          expect(tts.spoken, contains('Sending SOS alert now.'));
          expect(stt.isListening, isFalse);

          final alert = (await db.getAlerts())
              .where((alert) => alert.isActive)
              .single;
          expect(alert.type, AlertType.sosSent);
          expect(
            alert.detailText,
            'Asked for help through the voice assistant.',
          );
        },
      );
    }

    testWidgets(
      'SOS countdown waits for speech and can be cancelled by voice',
      (tester) async {
        _setPhoneSize(tester);
        final tts = _FakeTtsEngine()..autoComplete = false;
        final stt = _FakeSpeechRecognitionEngine();
        TextToSpeech.engine = tts;
        SpeechRecognition.engine = stt;
        final repo = await _elderRepo();
        await _openVoiceAssistant(tester, repo);
        tts.completeActive(); // Greeting.
        await tester.pumpAndSettle();
        stt.emitResult('Send SOS');
        await tester.pumpAndSettle();
        expect(
          tts.spoken.last,
          'Sending SOS in five seconds. Say cancel to stop.',
        );
        await tester.pump(
          const Duration(seconds: 5),
        ); // Announcement still playing.
        expect(find.text('How can I help?'), findsOneWidget);
        expect(stt.isListening, isFalse);
        tts.completeActive();
        await tester.pumpAndSettle();
        expect(stt.isListening, isTrue);
        expect(find.textContaining('Sending SOS in 5 seconds'), findsOneWidget);
        stt.emitResult('Stop SOS');
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 6));
        expect(find.text('SOS cancelled. Nothing was sent.'), findsOneWidget);
        expect(find.text('How can I help?'), findsOneWidget);
        expect(repo.activeEmergencyAlert, isNull);
      },
    );

    testWidgets(
      'ambiguous distress requires a genuine spoken yes before the countdown',
      (tester) async {
        _setPhoneSize(tester);
        final tts = _FakeTtsEngine();
        final stt = _FakeSpeechRecognitionEngine();
        TextToSpeech.engine = tts;
        SpeechRecognition.engine = stt;
        final repo = await _elderRepo();
        await _openVoiceAssistant(tester, repo);
        stt.emitResult("I'm not fine");
        await tester.pumpAndSettle();
        expect(
          find.text('Do you need emergency help? Say yes or no.'),
          findsOneWidget,
        );
        expect(stt.isListening, isTrue);
        stt.emitResult('yes', isFinal: false);
        await tester.pump(const Duration(seconds: 5));
        expect(find.textContaining('Sending SOS in'), findsNothing);
        expect(repo.activeEmergencyAlert, isNull);
        stt.emitResult('yes');
        await tester.pumpAndSettle();
        expect(find.textContaining('Sending SOS in 5 seconds'), findsOneWidget);
        stt.emitResult('cancel');
        await tester.pumpAndSettle();
        expect(find.text('SOS cancelled. Nothing was sent.'), findsOneWidget);
        expect(repo.activeEmergencyAlert, isNull);
      },
    );

    for (final phrase in ['Stop SOS', 'Help me find my glasses', 'I fell asleep on the sofa']) {
      testWidgets('spoken ordinary or negative request "$phrase" never starts SOS', (tester) async {
        _setPhoneSize(tester);
        TextToSpeech.engine = _FakeTtsEngine();
        final stt = _FakeSpeechRecognitionEngine();
        SpeechRecognition.engine = stt;
        final repo = await _elderRepo();
        await _openVoiceAssistant(tester, repo);

        stt.emitResult(phrase);
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 6));
        expect(find.text('How can I help?'), findsOneWidget);
        expect(find.textContaining('Sending SOS in'), findsNothing);
        expect(repo.activeEmergencyAlert, isNull);
      });
    }

    testWidgets('inconclusive spoken help request times out without an SOS', (tester) async {
      _setPhoneSize(tester);
      TextToSpeech.engine = _FakeTtsEngine();
      final stt = _FakeSpeechRecognitionEngine();
      SpeechRecognition.engine = stt;
      final repo = await _elderRepo();
      await _openVoiceAssistant(tester, repo);
      // This is a genuine false-positive of the retrained classifier. The
      // full-phrase guard must prevent an automatic countdown.
      stt.emitResult('I need help assembling a chair');
      await tester.pumpAndSettle();
      expect(find.text('Do you need emergency help? Say yes or no.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      expect(find.text('No SOS was sent.'), findsOneWidget);
      expect(find.text('How can I help?'), findsOneWidget);
      expect(repo.activeEmergencyAlert, isNull);
    });

    testWidgets(
      'typed "I\'m not fine" -> confirm SOS -> opens E5 and C5 shows voice-assistant explanation',
      (tester) async {
        _setPhoneSize(tester);
        final db = InMemoryGranPalDatabase();
        DateTime clock() => DateTime(2026, 12, 18, 14, 5);
        await tester.pumpWidget(GranPalApp(database: db, clock: clock));
        await tester.pumpAndSettle();

        // Pick elder role on S0.
        await tester.tap(find.text(AppRole.elder.label));
        await tester.pumpAndSettle();

        // Tap Voice assistant on E1.
        await tester.ensureVisible(find.text('Voice assistant'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Voice assistant'));
        await tester.pumpAndSettle();
        expect(find.text('How can I help?'), findsOneWidget);

        // Tap the top-bar keyboard action and type "I'm not fine".
        await tester.tap(find.byTooltip('Type a phrase'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), "I'm not fine");
        await tester.tap(find.text('Send'));
        await tester.pump();
        expect(find.text('Processing…'), findsOneWidget);

        // Wait for processing delay -> confirmation dialog appears.
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(find.text('Send SOS to Maria and Nikos?'), findsOneWidget);

        // Confirm Send SOS -> E5 opens with a voice-SOS alert.
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Send SOS'),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('SOS sent'), findsOneWidget);

        // Switch role to Caregiver via Demo Controls and inspect C5 banner.
        // Pop back to E1 first (Android Back), then open Demo Controls.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.longPress(find.text('GranPal'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Switch role (keep data)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text(AppRole.caregiver.label));
        await tester.pumpAndSettle();

        // Tap the active emergency card on C1 to open C5.
        await tester.tap(find.text('Grandpa needs help'));
        await tester.pumpAndSettle();

        expect(
          find.text('Asked for help through the voice assistant.'),
          findsOneWidget,
        );
        expect(find.text('Held the SOS button for 2 seconds.'), findsNothing);
      },
    );

    testWidgets('unrelated phrase shows Please repeat and sends nothing', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final tts = _FakeTtsEngine();
      final stt = _FakeSpeechRecognitionEngine();
      TextToSpeech.engine = tts;
      SpeechRecognition.engine = stt;

      final repo = await _elderRepo();
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: VoiceAssistantScreen(
            repository: repo,
            onCallFamily: (_, _) async {},
            processingDelay: const Duration(milliseconds: 50),
          ),
        ),
      );
      await tester.pumpAndSettle();

      stt.emitResult('What is the weather tomorrow?');
      await tester.pump();
      expect(find.text('Processing…'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pump();

      expect(find.text('Please repeat'), findsOneWidget);
      expect(repo.activeEmergencyAlert, isNull);
    });

    testWidgets('call family via speech opens dialer for Maria', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final tts = _FakeTtsEngine();
      final stt = _FakeSpeechRecognitionEngine();
      TextToSpeech.engine = tts;
      SpeechRecognition.engine = stt;

      final repo = await _elderRepo();
      Caregiver? calledCaregiver;
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          home: VoiceAssistantScreen(
            repository: repo,
            onCallFamily: (_, caregiver) async {
              calledCaregiver = caregiver;
            },
            processingDelay: const Duration(milliseconds: 50),
          ),
        ),
      );
      await tester.pumpAndSettle();

      stt.emitResult('Could you ring Maria for me');
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pumpAndSettle();

      expect(calledCaregiver?.name, 'Maria');
      expect(tts.spoken, contains('Calling Maria.'));
      expect(find.text('Please repeat'), findsNothing);
      expect(find.text('Tap or type a phrase'), findsOneWidget);

      // The microphone stays off, or GranPal would hear "Calling Maria" and
      // dial again. Grandpa restarts it with the button.
      expect(stt.isListening, isFalse);
      await tester.pump(const Duration(seconds: 3));
      expect(stt.isListening, isFalse);
      await tester.tap(find.text('Listen again'));
      await tester.pump();
      expect(stt.isListening, isTrue);
    });

    testWidgets('"I’m fine" closes E3, but a doubtful OK is not understood', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final tts = _FakeTtsEngine();
      final stt = _FakeSpeechRecognitionEngine();
      TextToSpeech.engine = tts;
      SpeechRecognition.engine = stt;
      final repo = await _elderRepo();
      await _openVoiceAssistant(tester, repo);

      stt.emitResult("I'm fine but my leg hurts");
      await tester.pumpAndSettle();
      expect(find.text('How can I help?'), findsOneWidget);
      expect(tts.spoken, isNot(contains('Glad you’re okay. Returning home.')));

      await tester.pump(const Duration(milliseconds: 1300)); // Listens again.
      stt.emitResult("I'm fine");
      await tester.pumpAndSettle();
      expect(find.text('How can I help?'), findsNothing);
      expect(tts.spoken.last, 'Glad you’re okay. Returning home.');
    });

    testWidgets('"I’m fine" during an open SOS says that the SOS is open', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final tts = _FakeTtsEngine();
      final stt = _FakeSpeechRecognitionEngine();
      TextToSpeech.engine = tts;
      SpeechRecognition.engine = stt;
      final repo = await _elderRepo();
      await repo.triggerSos();
      await _openVoiceAssistant(tester, repo);

      stt.emitResult("I'm fine");
      await tester.pumpAndSettle();
      expect(find.text('How can I help?'), findsNothing);
      expect(tts.spoken.last, startsWith('Your SOS is still open.'));
      expect(repo.activeEmergencyAlert, isNotNull);
    });

    testWidgets('E3 stops listening while GranPal is not on screen', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final stt = _FakeSpeechRecognitionEngine();
      SpeechRecognition.engine = stt;
      await _openVoiceAssistant(tester, await _elderRepo(voicePrompts: false));
      expect(stt.isListening, isTrue);

      _pauseApp(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(stt.isListening, isFalse);

      _resumeApp(tester);
      await tester.pump();
      expect(stt.isListening, isTrue);
    });

    testWidgets('respects C8 Voice prompts off and scales cleanly at 1.6x', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final tts = _FakeTtsEngine();
      final stt = _FakeSpeechRecognitionEngine();
      TextToSpeech.engine = tts;
      SpeechRecognition.engine = stt;

      final repo = await _elderRepo(voicePrompts: false);
      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: VoiceAssistantScreen(
            repository: repo,
            onCallFamily: (_, _) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tts.spoken, isEmpty);
      expect(stt.startCount, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('E2 and E4 listening bar speech wiring', () {
    testWidgets('E2 keeps counting on a doubtful OK, and a call means help', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final stt = _FakeSpeechRecognitionEngine();
      SpeechRecognition.engine = stt;
      FallResponse? result;
      final navKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navKey,
          theme: GranPalTheme.light(),
          home: const SizedBox(),
        ),
      );
      Future<void> openFallCheck() async {
        result = null;
        navKey.currentState!
            .push<FallResponse>(
              MaterialPageRoute(
                builder: (_) => const FallCheckScreen(
                  alertRecipients: 'Maria and Nikos',
                  voicePromptsEnabled: false,
                  vibrationEnabled: false,
                ),
              ),
            )
            .then((value) => result = value);
        await tester.pumpAndSettle();
      }

      await openFallCheck();
      for (final phrase in const [
        "I'm fine but my leg hurts",
        "I'm okay I broke my hip",
        'okay 112',
      ]) {
        stt.emitResult(phrase);
        await tester.pump();
        expect(find.text('Are you okay?'), findsOneWidget, reason: phrase);
        expect(find.text('Sorry, I didn’t catch that'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1300));
      }
      // One network problem does not end the voice answer either.
      final startsBeforeError = stt.startCount;
      stt.emitError('error_network');
      await tester.pump(const Duration(milliseconds: 1300));
      expect(stt.startCount, startsBeforeError + 1);
      stt.emitResult("I'm OK thank you");
      await tester.pumpAndSettle();
      expect(result, FallResponse.okay);

      await openFallCheck();
      stt.emitResult('Call my daughter');
      await tester.pumpAndSettle();
      expect(result, FallResponse.help);
    });

    testWidgets('only E3 asks for the microphone, never E2 or E4', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final stt = _FakeSpeechRecognitionEngine()..permission = false;
      SpeechRecognition.engine = stt;
      final repo = await _elderRepo(voicePrompts: false);
      Future<void> show(Widget screen) async {
        await tester.pumpWidget(
          MaterialApp(
            key: UniqueKey(),
            theme: GranPalTheme.light(),
            home: screen,
          ),
        );
        await tester.pumpAndSettle();
      }

      await show(
        const FallCheckScreen(
          alertRecipients: 'Maria and Nikos',
          voicePromptsEnabled: false,
          vibrationEnabled: false,
        ),
      );
      await show(
        MedicationReminderScreen(
          medication: repo.medications[1],
          voicePromptsEnabled: false,
          vibrationEnabled: false,
          onConfirm: () async {},
          onLater: () async {},
        ),
      );
      // Starting the recognizer is what makes Android ask.
      expect(stt.startCount, 0);
      expect(find.text('Listening…'), findsNothing);
      expect(find.text('Tap to choose a reply'), findsOneWidget);

      await show(
        VoiceAssistantScreen(repository: repo, onCallFamily: (_, _) async {}),
      );
      expect(stt.startCount, 1);
      expect(find.text('Listening…'), findsNothing);
      expect(find.text('Tap or type a phrase'), findsOneWidget);

      // The keyboard opens at once in the typing box.
      await tester.tap(find.byTooltip('Type a phrase'));
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets(
      'E2 shows "Sorry, I didn’t catch that" on unknown speech and resolves on "I\'m not fine" or "I\'m OK"',
      (tester) async {
        _setPhoneSize(tester);
        final stt = _FakeSpeechRecognitionEngine();
        SpeechRecognition.engine = stt;

        FallResponse? result;
        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<FallResponse>(
                      MaterialPageRoute(
                        builder: (_) => const FallCheckScreen(
                          alertRecipients: 'Maria and Nikos',
                          voicePromptsEnabled: false,
                          vibrationEnabled: false,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open E2'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open E2'));
        await tester.pumpAndSettle();
        expect(stt.startCount, 1);

        // Unrecognized phrase turns listening bar to "Sorry, I didn’t catch that".
        stt.emitResult('Play some radio');
        await tester.pump();
        expect(find.text('Sorry, I didn’t catch that'), findsOneWidget);

        // Wait for silent relisten, then say "I'm not fine" -> FallResponse.help.
        await tester.pump(const Duration(milliseconds: 1300));
        expect(stt.startCount, 2);
        stt.emitResult("I'm not fine");
        await tester.pumpAndSettle();
        expect(result, FallResponse.help);
      },
    );

    testWidgets(
      'E4 shows "Sorry, I didn’t catch that" on unknown speech, snoozes on negation, and confirms on taken',
      (tester) async {
        _setPhoneSize(tester);
        final stt = _FakeSpeechRecognitionEngine();
        SpeechRecognition.engine = stt;

        final medication = GranPalSeedData.build(
          referenceTime: DateTime(2026, 12, 18, 14, 5),
        ).medications[1];
        var confirmed = 0;
        var snoozed = 0;

        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => MedicationReminderScreen(
                          medication: medication,
                          voicePromptsEnabled: false,
                          vibrationEnabled: false,
                          onConfirm: () async => confirmed++,
                          onLater: () async => snoozed++,
                        ),
                      ),
                    );
                  },
                  child: const Text('Open E4'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open E4'));
        await tester.pumpAndSettle();
        expect(stt.startCount, 1);

        // Unrelated speech -> "Sorry, I didn’t catch that".
        stt.emitResult('What time is it');
        await tester.pump();
        expect(find.text('Sorry, I didn’t catch that'), findsOneWidget);

        // Wait for relisten -> negated phrase must snooze, NOT confirm!
        await tester.pump(const Duration(milliseconds: 1300));
        stt.emitResult("I haven't taken my tablet yet");
        await tester.pumpAndSettle();
        expect(confirmed, 0);
        expect(snoozed, 1);

        // A question or a wrong dose must not be saved as taken.
        await tester.tap(find.text('Open E4'));
        await tester.pumpAndSettle();
        stt.emitResult('I took the wrong pill');
        await tester.pumpAndSettle();
        expect(confirmed, 0);
        expect(find.text('Sorry, I didn’t catch that'), findsOneWidget);

        // The microphone is off while another app is in front.
        await tester.pump(const Duration(milliseconds: 1300));
        expect(stt.isListening, isTrue);
        _pauseApp(tester);
        await tester.pump();
        expect(stt.isListening, isFalse);
        _resumeApp(tester);
        await tester.pump();
        expect(stt.isListening, isTrue);
        Navigator.of(tester.element(find.byType(MedicationReminderScreen)))
            .pop();
        await tester.pumpAndSettle();

        // Reopen and say "Yes I already swallowed my pill" -> confirms!
        await tester.tap(find.text('Open E4'));
        await tester.pumpAndSettle();
        stt.emitResult('Yes I already swallowed my pill');
        await tester.pumpAndSettle();
        expect(confirmed, 1);
      },
    );

    testWidgets(
      'silent doneNoResult recovers on E3 (with 2-retry cap + Listen again) and fatal errors stop looping on E2/E4',
      (tester) async {
        _setPhoneSize(tester);
        final stt = _FakeSpeechRecognitionEngine();
        SpeechRecognition.engine = stt;

        final repo = await _elderRepo(voicePrompts: false);
        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            navigatorObservers: [granPalRouteObserver],
            home: VoiceAssistantScreen(
              repository: repo,
              onCallFamily: (_, _) async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(stt.startCount, 1);

        // First silent done -> Please repeat + schedules 1 retry after 1.2 s.
        stt.emitDone();
        await tester.pump();
        expect(find.text('Please repeat'), findsOneWidget);
        expect(find.text('Listen again'), findsNothing);

        await tester.pump(const Duration(milliseconds: 1300));
        expect(stt.startCount, 2);

        // Second silent done -> hits 2-retry cap, stops auto-retrying, shows
        // Listen again button.
        stt.emitDone();
        await tester.pump();
        expect(find.text('Listen again'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        expect(stt.startCount, 2);

        // Tapping Listen again restarts the mic cleanly.
        await tester.tap(find.text('Listen again'));
        await tester.pump();
        expect(stt.startCount, 3);
        expect(find.text('Listening…'), findsOneWidget);

        // On E4 a passing problem uses the same limited retries; a missing
        // microphone permission stops for good.
        final med = repo.medications[1];
        await tester.pumpWidget(
          MaterialApp(
            theme: GranPalTheme.light(),
            navigatorObservers: [granPalRouteObserver],
            home: MedicationReminderScreen(
              medication: med,
              voicePromptsEnabled: false,
              vibrationEnabled: false,
              onConfirm: () async {},
              onLater: () async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        final countBeforeError = stt.startCount;
        stt.emitError('error_network');
        await tester.pump();
        expect(find.text('Sorry, I didn’t catch that'), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1300));
        expect(stt.startCount, countBeforeError + 1);
        stt.emitError(SpeechRecognition.permissionError);
        await tester.pump(const Duration(seconds: 5));
        expect(stt.startCount, countBeforeError + 1);
      },
    );

    testWidgets(
      'E2 pushed over E3 during processing cancels E3 safely and E3 resumes listening when E2 returns OK',
      (tester) async {
        _setPhoneSize(tester);
        final stt = _FakeSpeechRecognitionEngine();
        SpeechRecognition.engine = stt;
        final repo = await _elderRepo(voicePrompts: false);
        final navKey = GlobalKey<NavigatorState>();

        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: navKey,
            navigatorObservers: [granPalRouteObserver],
            theme: GranPalTheme.light(),
            home: VoiceAssistantScreen(
              repository: repo,
              onCallFamily: (_, _) async {},
              processingDelay: const Duration(milliseconds: 400),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(stt.startCount, 1);

        // Start processing "I'm fine" on E3 (400 ms delay).
        stt.emitResult("I'm fine");
        await tester.pump();
        expect(find.text('Processing…'), findsOneWidget);

        // A fall pushes E2 on top of E3 mid-processing.
        FallResponse? fallResult;
        navKey.currentState!
            .push<FallResponse>(
              MaterialPageRoute(
                builder: (_) => const FallCheckScreen(
                  alertRecipients: 'Maria and Nikos',
                  voicePromptsEnabled: false,
                  vibrationEnabled: false,
                ),
              ),
            )
            .then((value) => fallResult = value);
        await tester.pumpAndSettle();
        expect(find.text('Are you okay?'), findsOneWidget);

        // Advance well past E3's 400 ms processing delay: E2 must stay open with
        // no _TypeError crash and E3 must NOT steal the mic.
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Are you okay?'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Answer "I'm OK" on E2 -> pops cleanly back to E3 and resumes E3 mic.
        final startsBeforePop = stt.startCount;
        await tester.tap(find.text('I’m OK'));
        await tester.pumpAndSettle();
        expect(fallResult, FallResponse.okay);
        expect(find.text('How can I help?'), findsOneWidget);
        expect(stt.startCount, greaterThan(startsBeforePop));
      },
    );

    testWidgets('E4 restarts speech listening after a save error', (
      tester,
    ) async {
      _setPhoneSize(tester);
      final stt = _FakeSpeechRecognitionEngine();
      SpeechRecognition.engine = stt;
      final med = GranPalSeedData.build(
        referenceTime: DateTime(2026, 12, 18, 14, 5),
      ).medications[1];

      await tester.pumpWidget(
        MaterialApp(
          theme: GranPalTheme.light(),
          navigatorObservers: [granPalRouteObserver],
          home: MedicationReminderScreen(
            medication: med,
            voicePromptsEnabled: false,
            vibrationEnabled: false,
            onConfirm: () async => throw Exception('db busy'),
            onLater: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(stt.startCount, 1);

      stt.emitResult('I took it');
      await tester.pumpAndSettle();
      expect(
        find.text('Could not save your response. Try again.'),
        findsOneWidget,
      );
      expect(stt.startCount, 2);
    });

    test('voice SOS explanation persists cleanly through SQLite', () async {
      sqfliteFfiInit();
      final db = SqfliteGranPalDatabase(
        factory: databaseFactoryFfi,
        path: inMemoryDatabasePath,
        singleInstance: false,
      );
      addTearDown(db.close);
      final repo = GranPalRepository(
        db,
        clock: () => DateTime(2026, 12, 18, 14, 10),
      );
      await repo.initialize();

      final saved = await repo.triggerSos(viaVoice: true);
      expect(saved.type, AlertType.sosSent);
      expect(saved.subtitle, 'Emergency SOS sent by voice');
      expect(saved.detailText, 'Asked for help through the voice assistant.');

      await repo.reload();
      final reloaded = repo.alerts.firstWhere((a) => a.id == saved.id);
      expect(
        reloaded.detailText,
        'Asked for help through the voice assistant.',
      );
      expect(reloaded.subtitle, 'Emergency SOS sent by voice');
    });
  });
}
