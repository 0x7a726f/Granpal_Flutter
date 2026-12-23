import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_map_card.dart';
import '../../widgets/molecules/granpal_alert_banner.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';
import '../shared/contact_actions.dart';

/// C10 Alerts (Figma 243:1065). It reads the same saved alerts as the
/// dashboard and the elder SOS flow, grouped by day, newest first.
class CaregiverAlertsScreen extends StatelessWidget {
  const CaregiverAlertsScreen({super.key, required this.repository});

  final GranPalRepository repository;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const GranPalTopAppBar.subpage(title: 'Alerts'),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: repository,
        builder: (context, _) {
          final alerts = repository.activeElderAlerts;
          final days = <DateTime, List<AlertEvent>>{};
          for (final alert in alerts) {
            final day = DateUtils.dateOnly(alert.timestamp.toLocal());
            (days[day] ??= []).add(alert);
          }
          final elderName = repository.activeElder.name;
          return ListView(
            physics: const ScrollPhysics(),
            padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
            children: [
              Text('$elderName’s alerts', style: GranPalTextStyles.headline),
              const SizedBox(height: GranPalSpacing.space16),
              Text(
                'Falls, SOS and missed doses.',
                style: GranPalTextStyles.bodyDefault.copyWith(
                  color: GranPalColors.textSecondary,
                ),
              ),
              if (alerts.isEmpty) ...[
                const SizedBox(height: GranPalSpacing.space16),
                const Text(
                  'No alerts yet.',
                  style: GranPalTextStyles.bodyDefault,
                ),
              ],
              for (final day in days.values) ...[
                const SizedBox(height: GranPalSpacing.space16),
                Text(
                  day.first.daySectionLabel(referenceTime: repository.now),
                  style: GranPalTextStyles.overline.copyWith(
                    color: GranPalColors.textSecondary,
                  ),
                ),
                for (final alert in day) ...[
                  const SizedBox(height: GranPalSpacing.space8),
                  GranPalInfoCard(
                    overline: alert.historyHeader,
                    title: alert.title,
                    subtitle: alert.subtitle,
                    icon: switch (alert.tone) {
                      AlertTone.danger => Icons.warning_amber,
                      AlertTone.warning => Icons.medication_outlined,
                      AlertTone.success => Icons.check_circle_outline,
                      AlertTone.neutral => Icons.close,
                    },
                    tone: switch (alert.tone) {
                      AlertTone.danger => InfoCardTone.danger,
                      AlertTone.warning => InfoCardTone.warning,
                      AlertTone.success => InfoCardTone.success,
                      AlertTone.neutral => InfoCardTone.neutral,
                    },
                    trailing: alert.tone == AlertTone.danger
                        ? const Icon(
                            Icons.chevron_right,
                            color: GranPalColors.textSecondary,
                          )
                        : null,
                    onTap: alert.tone == AlertTone.danger
                        ? () => Navigator.of(context)
                              .pushReplacement<void, void>(
                                caregiverEmergencyRoute(repository, alert.id),
                              )
                        : null,
                  ),
                ],
              ],
            ],
          );
        },
      ),
    ),
  );
}

MaterialPageRoute<void> caregiverEmergencyRoute(
  GranPalRepository repository,
  String alertId,
) => MaterialPageRoute(
  builder: (_) =>
      _CaregiverEmergencyScreen(repository: repository, alertId: alertId),
);

/// C5 Emergency alert (Figma 243:1081). It looks the event up by ID, so an
/// older alert keeps its own place and time.
///
/// An open or past fall/SOS shows the red Alert Banner and a red **Call
/// Grandpa**. If Grandpa cancels while Maria is looking, the screen updates
/// to the "False alarm" card and the call button turns green.
///
/// Opening an open alert here is what Grandpa sees as Maria's **Seen** on
/// SOS sent.
class _CaregiverEmergencyScreen extends StatefulWidget {
  const _CaregiverEmergencyScreen({
    required this.repository,
    required this.alertId,
  });

  final GranPalRepository repository;
  final String alertId;

  @override
  State<_CaregiverEmergencyScreen> createState() =>
      _CaregiverEmergencyScreenState();
}

class _CaregiverEmergencyScreenState extends State<_CaregiverEmergencyScreen> {
  GranPalRepository get repository => widget.repository;
  String get alertId => widget.alertId;

  @override
  void initState() {
    super.initState();
    unawaited(_markSeen());
  }

  Future<void> _markSeen() async {
    try {
      await repository.markAlertSeen(alertId);
    } on Exception {
      // Seen is only a courtesy for Grandpa's screen; C5 works without it.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const GranPalTopAppBar.subpage(title: 'Emergency alert'),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: repository,
        builder: (context, _) {
          final alert = repository.activeElderAlerts
              .where((event) => event.id == alertId)
              .firstOrNull;
          if (alert == null) {
            return const Center(child: Text('Alert unavailable.'));
          }
          final elder = repository.activeElder;
          final phone = elder.phoneNumber;
          final location = alert.location;
          final danger = alert.tone == AlertTone.danger;
          return GranPalActionsLayout(
            contentGap: GranPalSpacing.space16,
            content: [
              if (danger)
                GranPalAlertBanner.forAlert(alert)
              else
                GranPalInfoCard(
                  overline: alert.historyHeader,
                  title: alert.title,
                  subtitle: alert.subtitle,
                  icon: Icons.close,
                ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Last known location',
                    style: GranPalTextStyles.overline.copyWith(
                      color: GranPalColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: GranPalSpacing.space8),
                  GranPalMapCard(
                    location: location,
                    now: repository.now,
                    size: MapCardSize.medium,
                  ),
                ],
              ),
            ],
            actions: [
              GranPalActionButton(
                label: 'Call ${elder.name}',
                icon: Icons.call_outlined,
                style: danger
                    ? ActionButtonStyle.emergency
                    : ActionButtonStyle.primary,
                onPressed: phone == null
                    ? null
                    : () => openContactDialer(context, elder.name, phone),
              ),
              GranPalActionButton(
                label: 'Get directions',
                icon: Icons.near_me_outlined,
                style: ActionButtonStyle.secondary,
                onPressed: location == null
                    ? null
                    : () => openLocationDirections(context, location),
              ),
            ],
          );
        },
      ),
    ),
  );
}
