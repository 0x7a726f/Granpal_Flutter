import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show
        AndroidNotificationAction,
        DidReceiveBackgroundNotificationResponseCallback;
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/main.dart';
import 'package:granpal/services/background_fall_service.dart';
import 'package:granpal/services/elder_location_service.dart';
import 'package:granpal/services/fall_detector.dart';
import 'package:granpal/services/granpal_notifications.dart';
import 'package:granpal/services/text_to_speech.dart';
import 'package:granpal/services/vibration.dart';

class _ShownItem {
  const _ShownItem({
    required this.id,
    required this.channel,
    required this.title,
    required this.body,
    required this.payload,
    required this.fullScreenIntent,
    required this.onlyAlertOnce,
    required this.ongoing,
    required this.actions,
  });

  final int id;
  final NotificationChannelKind channel;
  final String title;
  final String body;
  final String payload;
  final bool fullScreenIntent;
  final bool onlyAlertOnce;
  final bool ongoing;
  final List<AndroidNotificationAction> actions;
}

class _FakeNotifications implements NotificationEngine {
  _FakeNotifications({
    this.notificationsEnabled = true,
    this.fullScreenAllowed = true,
    this.launch,
  });

  bool notificationsEnabled;
  bool fullScreenAllowed;
  ({String payload, String? actionId})? launch;

  int requestNotificationPermissionCount = 0;
  int requestFullScreenCount = 0;
  final List<_ShownItem> shown = [];
  final List<int> cancelled = [];
  NotificationTapCallback? _onTap;
  NotificationEngine? _previous;

  void install() {
    _previous = GranPalNotifications.engine;
    GranPalNotifications.resetForTest();
    GranPalNotifications.engine = this;
  }

  void uninstall() {
    final prev = _previous;
    if (prev != null) GranPalNotifications.engine = prev;
    GranPalNotifications.resetForTest();
  }

  void tap(String payload, {String? actionId}) =>
      _onTap?.call(payload, actionId);

  @override
  Future<({String payload, String? actionId})?> initialize({
    required NotificationTapCallback onTap,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundResponse,
  }) async {
    _onTap = onTap;
    return launch;
  }

  @override
  Future<bool> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool> requestPermission() async {
    requestNotificationPermissionCount++;
    notificationsEnabled = true;
    return true;
  }

  @override
  Future<bool> canUseFullScreenIntent() async => fullScreenAllowed;

  @override
  Future<bool> requestFullScreenIntentPermission() async {
    requestFullScreenCount++;
    fullScreenAllowed = true;
    return true;
  }

  @override
  Future<void> show({
    required int id,
    required NotificationChannelKind channel,
    required String title,
    required String body,
    required String payload,
    bool fullScreenIntent = false,
    bool onlyAlertOnce = false,
    bool ongoing = false,
    List<AndroidNotificationAction> actions = const [],
  }) async {
    shown.add(
      _ShownItem(
        id: id,
        channel: channel,
        title: title,
        body: body,
        payload: payload,
        fullScreenIntent: fullScreenIntent,
        onlyAlertOnce: onlyAlertOnce,
        ongoing: ongoing,
        actions: actions,
      ),
    );
  }

  @override
  Future<void> schedule({
    required int id,
    required NotificationChannelKind channel,
    required DateTime scheduledAt,
    required String title,
    required String body,
    required String payload,
  }) async {}

  @override
  Future<void> cancel(int id) async => cancelled.add(id);

  @override
  Future<void> cancelAll() async {}
}

class _FakeBackgroundFallEngine implements BackgroundFallEngine {
  _FakeBackgroundFallEngine({
    this.locationAccess = BackgroundLocationAccess.always,
    this.ignoringBattery = true,
    this.startSucceeds = true,
    this.activeFallCheck,
    this.pendingSosAlertId,
  });

  BackgroundLocationAccess locationAccess;
  bool ignoringBattery;
  bool startSucceeds;
  PendingBackgroundFallCheck? activeFallCheck;
  String? pendingSosAlertId;
  String? notifiedEmergencyAlertId;

  int startCount = 0;
  int stopCount = 0;
  int clearAllStateCount = 0;
  int requestAlwaysLocationCount = 0;
  int requestBatteryCount = 0;
  bool running = false;
  bool? lastUiResumed;
  final List<Map<String, Object?>> commands = [];
  final List<String> savedActions = [];
  final Set<String> resolvedIds = {};
  void Function(BackgroundFallEvent event)? _onEvent;
  BackgroundFallEngine? _previous;

  void install() {
    _previous = BackgroundFallService.engine;
    BackgroundFallService.engine = this;
  }

  void uninstall() {
    final prev = _previous;
    if (prev != null) BackgroundFallService.engine = prev;
  }

  void emitEvent(BackgroundFallEvent event) => _onEvent?.call(event);

  @override
  bool get isSupported => true;

  @override
  void initialize({required void Function(BackgroundFallEvent event) onEvent}) {
    _onEvent = onEvent;
  }

  @override
  void dispose() {
    _onEvent = null;
  }

  @override
  Future<bool> start() async {
    startCount++;
    running = startSucceeds;
    return startSucceeds;
  }

  @override
  Future<void> stop() async {
    stopCount++;
    running = false;
    await clearAllState();
  }

  @override
  Future<bool> isRunning() async => running;

  @override
  Future<BackgroundLocationAccess> checkLocationAccess() async =>
      locationAccess;

  @override
  Future<BackgroundLocationAccess> requestAlwaysLocation() async {
    requestAlwaysLocationCount++;
    locationAccess = BackgroundLocationAccess.always;
    return locationAccess;
  }

  @override
  Future<bool> isIgnoringBatteryOptimizations() async => ignoringBattery;

  @override
  Future<bool> requestIgnoreBatteryOptimization() async {
    requestBatteryCount++;
    ignoringBattery = true;
    return true;
  }

  @override
  Future<void> sendCommand(Map<String, Object?> command) async {
    commands.add(command);
  }

  @override
  Future<void> saveFallAction(String action) async {
    savedActions.add(action);
  }

  @override
  Future<void> setUiResumed(bool resumed) async {
    lastUiResumed = resumed;
  }

  @override
  Future<void> clearActiveFall() async {
    activeFallCheck = null;
  }

  @override
  Future<void> clearAllState() async {
    clearAllStateCount++;
    activeFallCheck = null;
    pendingSosAlertId = null;
    notifiedEmergencyAlertId = null;
    resolvedIds.clear();
  }

  @override
  Future<PendingBackgroundFallCheck?> readActiveFallCheck() async =>
      activeFallCheck;

  @override
  Future<String?> readNotifiedEmergencyAlertId() async =>
      notifiedEmergencyAlertId;

  @override
  Future<String?> takePendingSosAlertId() async {
    final id = pendingSosAlertId;
    pendingSosAlertId = null;
    return id;
  }

  @override
  Future<bool> claimFallResolution(String fallId) async =>
      resolvedIds.add(fallId);
}

class _SpyAccelerometerEngine implements AccelerometerEngine {
  int startCount = 0;
  AccelerometerEngine? _previous;

  void install() {
    _previous = FallDetectionService.engine;
    FallDetectionService.resetForTest();
    FallDetectionService.engine = this;
  }

  void uninstall() {
    final prev = _previous;
    if (prev != null) FallDetectionService.engine = prev;
    FallDetectionService.resetForTest();
  }

  @override
  Future<bool> start(void Function(AccelerometerSample sample) onSample) async {
    startCount++;
    return true;
  }

  @override
  Future<void> stop() async {}
}

class _FakeSpeech implements SpeechEngine {
  final List<String> spoken = [];
  int stopCount = 0;
  SpeechEngine? _previous;

  @override
  void Function(String id)? onDone;

  void install() {
    _previous = TextToSpeech.engine;
    TextToSpeech.resetForTest();
    TextToSpeech.engine = this;
  }

  void uninstall() {
    final prev = _previous;
    if (prev != null) TextToSpeech.engine = prev;
    TextToSpeech.resetForTest();
  }

  @override
  Future<bool> speak(String id, String text) async {
    spoken.add(text);
    return true;
  }

  @override
  Future<void> stop() async => stopCount++;
}

class _FakeVibration implements VibrationEngine {
  final List<VibrationPattern> patterns = [];
  int cancelCount = 0;
  VibrationEngine? _previous;

  void install() {
    _previous = GranPalVibration.engine;
    GranPalVibration.resetForTest();
    GranPalVibration.engine = this;
  }

  void uninstall() {
    final prev = _previous;
    if (prev != null) GranPalVibration.engine = prev;
    GranPalVibration.resetForTest();
  }

  @override
  Future<bool> vibrate(VibrationPattern pattern) async {
    patterns.add(pattern);
    return true;
  }

  @override
  Future<void> cancel() async => cancelCount++;
}

const _elderRoleLabel = 'I want help and reminders';
const _caregiverRoleLabel = 'I look after a loved one';

Future<void> _tap(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder.first);
  await tester.pumpAndSettle();
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

Future<void> _chooseDemoAction(WidgetTester tester, String label) async {
  await tester.longPress(find.text('GranPal'));
  await tester.pumpAndSettle();
  await _tap(tester, label);
}

void main() {
  group('Fall check notification payload & action parsing (Stage 10)', () {
    test('parses fall_check payload and I’m OK / I need help actions', () {
      const target = NotificationTapTarget.elderFallCheck(
        'bgfall_1',
        deadlineEpochMs: 1797500020000,
      );
      final encoded = target.encode();
      expect(encoded, 'fall_check:bgfall_1:1797500020000');
      expect(NotificationTapTarget.tryParse(encoded), target);

      expect(
        NotificationTapTarget.fromResponse(
          payload: encoded,
          actionId: granpalFallCheckActionOk,
        ),
        const NotificationTapTarget.elderFallCheckOk('bgfall_1'),
      );
      expect(
        NotificationTapTarget.fromResponse(
          payload: encoded,
          actionId: granpalFallCheckActionHelp,
        ),
        const NotificationTapTarget.elderFallCheckHelp('bgfall_1'),
      );
    });
  });

  group('BackgroundFallCountdownController (Stage 10)', () {
    testWidgets(
      'runs 20 s countdown with full-screen alert, banner actions, urgent 5 s vibration, fresh GPS, and timeout SOS + Maria alert',
      (tester) async {
        final fakeNotifications = _FakeNotifications()..install();
        final fakeSpeech = _FakeSpeech()..install();
        final fakeVibration = _FakeVibration()..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeSpeech.uninstall();
          fakeVibration.uninstall();
        });

        var now = DateTime(2026, 12, 18, 11, 0);
        final db = InMemoryGranPalDatabase();
        final repo = GranPalRepository(db, clock: () => now);
        await repo.initialize();
        await repo.selectRole(AppRole.elder);

        final callOrder = <String>[];
        String? savedPendingSos;
        String? savedNotifiedEmergency;
        String? emittedSosId;
        final resolved = <String>{};

        final controller = BackgroundFallCountdownController(
          openRepository: () async => repo,
          readExternalAction: () async => null,
          saveActiveFall: (_, _) async {},
          clearActiveFall: () async {},
          claimResolution: (id) async => resolved.add(id),
          savePendingSosAlertId: (id) async => savedPendingSos = id,
          saveNotifiedEmergencyAlertId: (id) async =>
              savedNotifiedEmergency = id,
          fetchFreshLocation: () async => const ElderLocationFix(
            latitude: 37.9838,
            longitude: 23.7275,
            label: 'Omonia Square, Athens',
          ),
          onWakeScreen: () {
            if (fakeNotifications.shown.isNotEmpty) {
              callOrder.add('shown_before_wake');
            }
            callOrder.add('wake');
          },
          onSosSent: (id) => emittedSosId = id,
          clock: () => now,
        );
        addTearDown(() => controller.dispose());

        await controller.startFallCheck(fallId: 'fall_timeout_1');

        // Full-screen notification must be posted BEFORE wakeUpScreen().
        expect(callOrder, ['shown_before_wake', 'wake']);
        expect(fakeSpeech.spoken, hasLength(1));
        expect(fakeVibration.patterns, [VibrationPattern.fallCheck]);
        expect(fakeNotifications.shown, hasLength(1));

        final opening = fakeNotifications.shown.first;
        expect(opening.channel, NotificationChannelKind.fallCheck);
        expect(opening.fullScreenIntent, isTrue);
        expect(opening.onlyAlertOnce, isFalse);
        expect(opening.ongoing, isTrue);
        expect(opening.actions.map((a) => a.id), [
          granpalFallCheckActionHelp,
          granpalFallCheckActionOk,
        ]);

        // Advance clock + timer 15 s -> reaches 5 s left and fires urgent vibration.
        for (var i = 0; i < 15; i++) {
          now = now.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(controller.secondsRemaining, 5);
        expect(fakeVibration.patterns, [
          VibrationPattern.fallCheck,
          VibrationPattern.fallCheckUrgent,
        ]);
        expect(fakeNotifications.shown.last.fullScreenIntent, isFalse);
        expect(fakeNotifications.shown.last.onlyAlertOnce, isTrue);

        // Advance to 1 second left -> singular grammar ("1 second left").
        for (var i = 0; i < 4; i++) {
          now = now.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        expect(fakeNotifications.shown.last.body, startsWith('1 second left'));

        // Final second -> timeout saves SOS with fresh place & notifies Maria.
        now = now.add(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();

        expect(controller.isActive, isFalse);
        expect(savedPendingSos, isNotNull);
        expect(savedNotifiedEmergency, savedPendingSos);
        expect(emittedSosId, savedPendingSos);
        expect(
          repo.activeEmergencyAlert?.type,
          AlertType.possibleFallNoResponse,
        );
        expect(
          repo.activeEmergencyAlert?.location?.label,
          'Omonia Square, Athens',
        );
        expect(
          fakeNotifications.cancelled,
          contains(GranPalNotifications.fallCheckNotificationId),
        );
        final mariaAlert = fakeNotifications.shown.last;
        expect(mariaAlert.channel, NotificationChannelKind.emergency);
        expect(mariaAlert.title, 'Grandpa needs help');
      },
    );

    testWidgets(
      'keeps last saved place when background GPS is unavailable, ignores fall during active SOS, respects C8 voice/vibration off, and is idempotent on OK',
      (tester) async {
        final fakeNotifications = _FakeNotifications()..install();
        final fakeSpeech = _FakeSpeech()..install();
        final fakeVibration = _FakeVibration()..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeSpeech.uninstall();
          fakeVibration.uninstall();
        });

        var now = DateTime(2026, 12, 18, 11, 0);
        final db = InMemoryGranPalDatabase();
        final repo = GranPalRepository(db, clock: () => now);
        await repo.initialize();
        await repo.selectRole(AppRole.elder);
        await repo.updateElderSettings(
          voicePromptsEnabled: false,
          vibrationEnabled: false,
        );

        final resolved = <String>{};
        final controller = BackgroundFallCountdownController(
          openRepository: () async => repo,
          readExternalAction: () async => null,
          saveActiveFall: (_, _) async {},
          clearActiveFall: () async {},
          claimResolution: (id) async => resolved.add(id),
          savePendingSosAlertId: (_) async {},
          fetchFreshLocation: () async => null,
          clock: () => now,
        );
        addTearDown(() => controller.dispose());

        await controller.startFallCheck(fallId: 'fall_no_gps');
        expect(fakeSpeech.spoken, isEmpty);
        expect(fakeVibration.patterns, isEmpty);

        for (var i = 0; i < 20; i++) {
          now = now.add(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
        }
        await tester.pump();

        expect(
          repo.activeEmergencyAlert?.location?.label,
          'Near Syntagma, Athens',
        );

        // A second background fall while an SOS is already open is ignored.
        final shownBeforeSecondFall = fakeNotifications.shown.length;
        await controller.startFallCheck(fallId: 'fall_while_sos_open');
        expect(controller.isActive, isFalse);
        expect(fakeNotifications.shown.length, shownBeforeSecondFall);

        // Idempotent resolveOk: calling twice records only one new fall-OK event.
        final beforeOkCount = repo.alerts
            .where((a) => a.type == AlertType.possibleFallOk)
            .length;
        await controller.resolveOk('fall_ok_once');
        await controller.resolveOk('fall_ok_once');
        expect(
          repo.alerts.where((a) => a.type == AlertType.possibleFallOk),
          hasLength(beforeOkCount + 1),
        );
      },
    );
  });

  group('GranPalApp background fall service, permissions, and handoff (Stage 10)', () {
    testWidgets(
      'starts service for Grandpa, stops for Maria, and shows short permission explanations once',
      (tester) async {
        final fakeNotifications = _FakeNotifications(
          notificationsEnabled: false,
          fullScreenAllowed: false,
        )..install();
        final fakeBg = _FakeBackgroundFallEngine(
          locationAccess: BackgroundLocationAccess.whileInUse,
          ignoringBattery: false,
        )..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeBg.uninstall();
        });

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 18, 10, 0)),
        );
        await tester.pumpAndSettle();

        // Choosing Grandpa starts the permanent foreground service and walks
        // through the 4 explained permission prompts sequentially.
        await _tap(tester, _elderRoleLabel);
        expect(fakeBg.running, isTrue);
        expect(fakeBg.startCount, greaterThanOrEqualTo(1));

        // 1. Background location explanation ("Allow all the time")
        expect(find.text('Allow location all the time?'), findsOneWidget);
        await _tap(tester, 'Open Settings');
        expect(fakeBg.requestAlwaysLocationCount, 1);

        // 2. Notifications explanation
        expect(find.text('Allow GranPal notifications?'), findsOneWidget);
        await _tap(tester, 'Continue');
        expect(fakeNotifications.requestNotificationPermissionCount, 1);

        // 3. Full-screen safety alerts explanation
        expect(find.text('Allow full-screen safety alerts?'), findsOneWidget);
        await _tap(tester, 'Open Settings');
        expect(fakeNotifications.requestFullScreenCount, 1);

        // 4. Battery optimisation explanation (test refusing with "Not now")
        expect(find.text('Keep fall detection running?'), findsOneWidget);
        await _tap(tester, 'Not now');
        expect(fakeBg.requestBatteryCount, 0);

        // Switching to Maria stops the background fall service.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, _caregiverRoleLabel);
        expect(fakeBg.running, isFalse);
        expect(fakeBg.stopCount, greaterThanOrEqualTo(1));

        // Switching back to Grandpa restarts the service without re-prompting.
        await _chooseDemoAction(tester, 'Switch role (keep data)');
        await _tap(tester, _elderRoleLabel);
        expect(fakeBg.running, isTrue);
        expect(find.text('Keep fall detection running?'), findsNothing);
      },
    );

    testWidgets(
      'tapping full-screen fall notification hands off remaining countdown to E2, and banner actions resolve OK / Help',
      (tester) async {
        final fakeNotifications = _FakeNotifications()..install();
        final fakeBg = _FakeBackgroundFallEngine()..install();
        final fakeSpeech = _FakeSpeech()..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeBg.uninstall();
          fakeSpeech.uninstall();
        });

        final now = DateTime(2026, 12, 18, 12, 0);
        await tester.pumpWidget(GranPalApp(clock: () => now));
        await tester.pumpAndSettle();
        await _tap(tester, _elderRoleLabel);

        // Tap full-screen fall notification with 12 seconds remaining.
        final deadlineMs = now
            .add(const Duration(seconds: 12))
            .millisecondsSinceEpoch;
        fakeNotifications.tap(
          NotificationTapTarget.elderFallCheck(
            'bgfall_handoff',
            deadlineEpochMs: deadlineMs,
          ).encode(),
        );
        await tester.pumpAndSettle();

        expect(find.text('Are you okay?'), findsOneWidget);
        expect(find.text('12 seconds left'), findsOneWidget);
        // Handed off from background alert -> does not double-speak on mount.
        expect(fakeSpeech.spoken, isEmpty);
        expect(fakeBg.savedActions, contains('handoff:bgfall_handoff'));

        await _tap(tester, 'I’m OK');
        expect(find.text('Are you okay?'), findsNothing);

        // Banner "I need help" action opens E5 directly and notifies Maria.
        fakeNotifications.tap(
          'fall_check:bgfall_help:$deadlineMs',
          actionId: granpalFallCheckActionHelp,
        );
        await tester.pumpAndSettle();
        expect(find.text('Help is on the way'), findsOneWidget);
        expect(fakeBg.savedActions, contains('help:bgfall_help'));
      },
    );

    testWidgets(
      'opening GranPal after an unanswered background fall opens E5 automatically',
      (tester) async {
        final now = DateTime(2026, 12, 18, 12, 5);
        final db = InMemoryGranPalDatabase();
        final seedRepo = GranPalRepository(db, clock: () => now);
        await seedRepo.initialize();
        await seedRepo.selectRole(AppRole.elder);
        final sos = await seedRepo.triggerSos(
          type: AlertType.possibleFallNoResponse,
        );

        final fakeNotifications = _FakeNotifications()..install();
        final fakeBg = _FakeBackgroundFallEngine(pendingSosAlertId: sos.id)
          ..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeBg.uninstall();
        });

        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        expect(find.text('Help is on the way'), findsOneWidget);
        expect(fakeBg.pendingSosAlertId, isNull);
      },
    );

    testWidgets(
      'opening GranPal directly while a background countdown is still ticking hands off to E2',
      (tester) async {
        final now = DateTime(2026, 12, 18, 12, 10);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          (await db.getSettings()).copyWith(selectedRole: AppRole.elder),
        );

        final fakeNotifications = _FakeNotifications()..install();
        final fakeBg = _FakeBackgroundFallEngine(
          activeFallCheck: PendingBackgroundFallCheck(
            fallId: 'bgfall_live',
            deadlineEpochMs: now
                .add(const Duration(seconds: 9))
                .millisecondsSinceEpoch,
          ),
        )..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeBg.uninstall();
        });

        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        expect(find.text('Are you okay?'), findsOneWidget);
        expect(find.text('9 seconds left'), findsOneWidget);
        expect(fakeBg.savedActions, contains('handoff:bgfall_live'));
      },
    );

    testWidgets(
      'cold-launching GranPal via full-screen fall notification with activeFallCheck set opens one E2 cleanly',
      (tester) async {
        final now = DateTime(2026, 12, 18, 12, 15);
        final deadlineMs = now
            .add(const Duration(seconds: 14))
            .millisecondsSinceEpoch;
        final fakeNotifications = _FakeNotifications(
          launch: (
            payload: NotificationTapTarget.elderFallCheck(
              'bgfall_cold',
              deadlineEpochMs: deadlineMs,
            ).encode(),
            actionId: null,
          ),
        )..install();
        final fakeBg = _FakeBackgroundFallEngine(
          // Real Android state: SharedPreferences also holds activeFallCheck.
          activeFallCheck: PendingBackgroundFallCheck(
            fallId: 'bgfall_cold',
            deadlineEpochMs: deadlineMs,
          ),
        )..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeBg.uninstall();
        });

        await tester.pumpWidget(GranPalApp(clock: () => now));
        await tester.pumpAndSettle();

        expect(find.text('Are you okay?'), findsOneWidget);
        expect(find.text('14 seconds left'), findsOneWidget);
        expect(fakeBg.savedActions, contains('handoff:bgfall_cold'));
        expect(fakeBg.activeFallCheck, isNull);
      },
    );

    testWidgets(
      'background SOS reload does not duplicate Maria notification, and tapping Maria alert reloads SQLite to open C5',
      (tester) async {
        final now = DateTime(2026, 12, 18, 12, 20);
        final db = InMemoryGranPalDatabase();
        await db.initialize(referenceTime: now);
        await db.saveSettings(
          (await db.getSettings()).copyWith(selectedRole: AppRole.elder),
        );

        final fakeNotifications = _FakeNotifications()..install();
        final fakeBg = _FakeBackgroundFallEngine()..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeBg.uninstall();
        });

        await tester.pumpWidget(GranPalApp(database: db, clock: () => now));
        await tester.pumpAndSettle();

        // Simulate the background isolate saving an unanswered fall SOS to the
        // shared database and posting Maria's emergency notification.
        final bgRepo = GranPalRepository(db, clock: () => now);
        await bgRepo.initialize();
        final bgSos = await bgRepo.triggerSos(
          type: AlertType.possibleFallNoResponse,
          alertId: backgroundFallSosAlertId('bgfall_no_dup'),
        );
        fakeBg.notifiedEmergencyAlertId = bgSos.id;
        fakeBg.pendingSosAlertId = bgSos.id;

        // Emit fallSosSent -> main isolate reloads and opens E5, WITHOUT firing
        // a duplicate "Grandpa needs help" emergency notification.
        fakeBg.emitEvent(
          BackgroundFallEvent(
            type: BackgroundFallEventType.fallSosSent,
            alertId: bgSos.id,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Help is on the way'), findsOneWidget);
        expect(
          fakeNotifications.shown.where(
            (n) => n.channel == NotificationChannelKind.emergency,
          ),
          isEmpty,
        );

        // Now simulate a fresh background SOS written directly to DB before
        // Maria taps her notification (main isolate has not reloaded yet).
        final bgSos2 = AlertEvent(
          id: 'alert_bg_maria_tap',
          elderId: 'grandpa',
          type: AlertType.possibleFallNoResponse,
          tone: AlertTone.danger,
          title: 'Grandpa needs help',
          subtitle: 'No answer to the safety check',
          detailText: 'No answer to the safety check within 20 seconds.',
          timestamp: now.add(const Duration(seconds: 5)),
          isActive: true,
        );
        await db.upsertAlert(bgSos2);
        fakeNotifications.tap(
          NotificationTapTarget.caregiverEmergency(bgSos2.id).encode(),
        );
        await tester.pumpAndSettle();
        expect(find.text('Emergency alert'), findsOneWidget);
        expect(find.text('Possible fall · no response'), findsOneWidget);
      },
    );

    testWidgets(
      'falls back to in-app FallDetectionService when background service fails to start, and Demo Reset clears state',
      (tester) async {
        final fakeNotifications = _FakeNotifications()..install();
        final fakeBg = _FakeBackgroundFallEngine(startSucceeds: false)
          ..install();
        final spyAccel = _SpyAccelerometerEngine()..install();
        addTearDown(() {
          fakeNotifications.uninstall();
          fakeBg.uninstall();
          spyAccel.uninstall();
        });

        await tester.pumpWidget(
          GranPalApp(clock: () => DateTime(2026, 12, 18, 10, 0)),
        );
        await tester.pumpAndSettle();

        await _tap(tester, _elderRoleLabel);
        expect(fakeBg.startCount, 1);
        expect(spyAccel.startCount, 1);

        await _chooseDemoAction(tester, 'Reset demo data');
        await _tap(tester, 'Reset');
        expect(fakeBg.clearAllStateCount, greaterThanOrEqualTo(1));
      },
    );
  });
}
