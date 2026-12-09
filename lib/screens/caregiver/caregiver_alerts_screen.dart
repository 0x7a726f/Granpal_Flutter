import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/caregiver_location_card.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../shared/contact_actions.dart';

/// C10 reads the same saved alerts as the dashboard and the elder SOS flow.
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
          return ListView(
            padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
            children: [
              if (alerts.isEmpty) const Text('No alerts yet.'),
              for (final (index, day) in days.values.indexed) ...[
                if (index != 0) const SizedBox(height: GranPalSpacing.space16),
                Text(
                  day.first.daySectionLabel(),
                  style: GranPalTextStyles.overline,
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
                      AlertTone.neutral => Icons.notifications_none,
                    },
                    tone: switch (alert.tone) {
                      AlertTone.danger => InfoCardTone.danger,
                      AlertTone.warning => InfoCardTone.warning,
                      AlertTone.success => InfoCardTone.success,
                      AlertTone.neutral => InfoCardTone.neutral,
                    },
                    trailing: alert.tone == AlertTone.danger
                        ? const Icon(Icons.chevron_right)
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

/// C5 looks up the selected event by ID so older alerts keep their own location.
class _CaregiverEmergencyScreen extends StatelessWidget {
  const _CaregiverEmergencyScreen({
    required this.repository,
    required this.alertId,
  });

  final GranPalRepository repository;
  final String alertId;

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
          return ListView(
            padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
            children: [
              GranPalInfoCard(
                overline: '${alert.formattedTime} · ${alert.type.bannerLabel}',
                title: alert.title,
                subtitle: alert.detailText ?? alert.subtitle,
                icon: Icons.warning_amber,
                tone: alert.tone == AlertTone.danger
                    ? InfoCardTone.danger
                    : InfoCardTone.neutral,
              ),
              const SizedBox(height: GranPalSpacing.space16),
              CaregiverLocationCard(location: location),
              const SizedBox(height: GranPalSpacing.space24),
              GranPalActionButton(
                label: 'Call ${elder.name}',
                icon: Icons.call_outlined,
                onPressed: phone == null
                    ? null
                    : () => openContactDialer(context, elder.name, phone),
              ),
              const SizedBox(height: GranPalSpacing.space8),
              GranPalActionButton(
                label: 'Get directions',
                icon: Icons.directions_outlined,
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
