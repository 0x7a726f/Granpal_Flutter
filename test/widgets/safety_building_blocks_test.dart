import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/data/data.dart';
import 'package:granpal/services/sos_delivery_simulator.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/atoms/granpal_avatar.dart';
import 'package:granpal/widgets/atoms/granpal_status_badge.dart';
import 'package:granpal/widgets/atoms/granpal_status_icon.dart';
import 'package:granpal/widgets/molecules/granpal_contact_row.dart';
import 'package:granpal/widgets/molecules/granpal_countdown.dart';
import 'package:granpal/widgets/molecules/granpal_listening_bar.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _show(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: GranPalTheme.light(),
    home: Scaffold(body: Center(child: child)),
  ),
);

BoxDecoration _decorationOf(WidgetTester tester, Finder of) {
  final container = tester.widget<Container>(
    find.descendant(of: of, matching: find.byType(Container)).first,
  );
  return container.decoration! as BoxDecoration;
}

const _maria = AlertDeliveryReceipt(
  caregiverId: 'c1',
  caregiverName: 'Maria',
  caregiverInitial: 'M',
  relationship: 'Daughter',
  status: DeliveryStatus.sending,
);

void main() {
  testWidgets('status icon: three Figma types, 112 dp, own glyph each', (
    tester,
  ) async {
    for (final type in StatusIconType.values) {
      await _show(tester, GranPalStatusIcon(type: type));
      final icon = find.byType(GranPalStatusIcon);
      expect(tester.getSize(icon), const Size.square(112));
      final decoration = _decorationOf(tester, icon);
      expect(decoration.color, type.background);
      expect(decoration.border, Border.all(color: type.foreground, width: 2));
      expect(find.byIcon(type.icon), findsOneWidget);
    }
    expect(
      StatusIconType.values.map((type) => type.icon).toSet(),
      hasLength(3),
    );
  });

  testWidgets('status badge: four Figma tones', (tester) async {
    const expected = {
      StatusBadgeTone.neutral: (
        GranPalColors.statusNeutralBg,
        GranPalColors.textSecondary,
      ),
      StatusBadgeTone.success: (
        GranPalColors.statusOkBg,
        GranPalColors.statusOk,
      ),
      StatusBadgeTone.warning: (
        GranPalColors.statusWarningBg,
        GranPalColors.statusWarning,
      ),
      StatusBadgeTone.danger: (
        GranPalColors.statusDangerBg,
        GranPalColors.statusDanger,
      ),
    };
    for (final MapEntry(key: tone, value: colours) in expected.entries) {
      await _show(tester, GranPalStatusBadge(label: 'Status', tone: tone));
      final box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(GranPalStatusBadge),
          matching: find.byType(DecoratedBox),
        ),
      );
      expect((box.decoration as BoxDecoration).color, colours.$1);
      expect(tester.widget<Text>(find.text('Status')).style?.color, colours.$2);
    }
  });

  testWidgets('avatar: Small 40 dp and Large 56 dp', (tester) async {
    await _show(tester, const GranPalAvatar(initials: 'M'));
    expect(tester.getSize(find.byType(GranPalAvatar)), const Size.square(40));
    await _show(
      tester,
      const GranPalAvatar(initials: 'M', size: AvatarSize.large),
    );
    expect(tester.getSize(find.byType(GranPalAvatar)), const Size.square(56));
    expect(
      tester.widget<Text>(find.text('M')).style?.color,
      GranPalColors.actionPrimary,
    );
  });

  testWidgets('contact row: Sending and Delivered neutral, Seen success', (
    tester,
  ) async {
    for (final status in DeliveryStatus.values) {
      await _show(
        tester,
        SizedBox(
          width: 332,
          child: GranPalContactRow(receipt: _maria.copyWith(status: status)),
        ),
      );
      expect(find.text('Maria'), findsOneWidget);
      expect(find.text('Daughter'), findsOneWidget);
      final badge = tester.widget<GranPalStatusBadge>(
        find.byType(GranPalStatusBadge),
      );
      expect(badge.label, status.label);
      expect(
        badge.tone,
        status == DeliveryStatus.seen
            ? StatusBadgeTone.success
            : StatusBadgeTone.neutral,
      );
    }
  });

  testWidgets('listening bar: Listening and Not understood states', (
    tester,
  ) async {
    var taps = 0;
    await _show(
      tester,
      SizedBox(
        width: 364,
        child: GranPalListeningBar(
          hint: 'Say “I’m OK” or “Help”',
          onTap: () => taps++,
        ),
      ),
    );
    expect(find.text('Listening…'), findsOneWidget);
    expect(find.text('Say “I’m OK” or “Help”'), findsOneWidget);
    expect(
      _decorationOf(tester, find.byType(GranPalListeningBar)).color,
      GranPalColors.actionPrimary,
    );
    await tester.tap(find.byType(GranPalListeningBar));
    expect(taps, 1);

    await _show(
      tester,
      const SizedBox(
        width: 364,
        child: GranPalListeningBar(
          hint: 'Say “I’m OK” or “Help”',
          state: ListeningBarState.notUnderstood,
        ),
      ),
    );
    expect(find.text('Sorry, I didn’t catch that'), findsOneWidget);
    expect(
      _decorationOf(tester, find.byType(GranPalListeningBar)).color,
      GranPalColors.statusWarningBg,
    );
  });

  testWidgets('listening bar without a microphone asks for a tap', (
    tester,
  ) async {
    var taps = 0;
    await _show(
      tester,
      SizedBox(
        width: 364,
        child: GranPalListeningBar(
          hint: 'Say “I’m OK” or “Help”',
          state: ListeningBarState.unavailable,
          onTap: () => taps++,
        ),
      ),
    );
    expect(find.text('Listening…'), findsNothing);
    expect(find.text('Say “I’m OK” or “Help”'), findsNothing);
    await tester.tap(find.text('Tap to choose a reply'));
    expect(taps, 1);
  });

  testWidgets('countdown: Running above 5 s, Urgent from 5 s', (tester) async {
    await _show(tester, const GranPalCountdown(secondsLeft: 6));
    expect(find.text('6 seconds left'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('6 seconds left')).style?.color,
      GranPalColors.textPrimary,
    );
    await _show(tester, const GranPalCountdown(secondsLeft: 5));
    expect(
      tester.widget<Text>(find.text('5 seconds left')).style?.color,
      GranPalColors.statusDanger,
    );
    await _show(tester, const GranPalCountdown(secondsLeft: 1));
    expect(find.text('1 second left'), findsOneWidget);
  });

  testWidgets('delivery simulator: 1 s to Delivered; Seen comes from Maria', (
    tester,
  ) async {
    final repo = GranPalRepository(InMemoryGranPalDatabase());
    await repo.initialize();
    final alert = await repo.triggerSos();
    final simulator = SosDeliverySimulator(repo)..start(alert.id);
    addTearDown(simulator.dispose);
    List<DeliveryStatus> statuses() => repo.alerts
        .singleWhere((a) => a.id == alert.id)
        .deliveries
        .map((r) => r.status)
        .toList();

    await tester.pump(const Duration(milliseconds: 999));
    expect(statuses(), everyElement(DeliveryStatus.sending));
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(statuses(), everyElement(DeliveryStatus.delivered));
    // Seen is never simulated.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(statuses(), everyElement(DeliveryStatus.delivered));

    await repo.markAlertSeen(alert.id);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(statuses(), [DeliveryStatus.seen, DeliveryStatus.delivered]);

    await simulator.stop();
    await repo.cancelActiveSos(alertId: alert.id);
    expect(repo.activeEmergencyAlert, isNull);
  });
}
