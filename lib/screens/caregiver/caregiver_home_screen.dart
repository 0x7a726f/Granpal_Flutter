import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_map_card.dart';
import '../../widgets/molecules/granpal_alert_banner.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/molecules/granpal_menu_row.dart';
import '../../widgets/organisms/caregiver_bottom_navigation.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_menu_list.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/organisms/medication_list.dart';
import '../shared/contact_actions.dart';
import 'add_medication_screen.dart';
import 'caregiver_alerts_screen.dart';
import 'caregiver_dashboard.dart';
import 'caregiver_invitations.dart';
import 'caregiver_settings_screen.dart';

/// The caregiver's tabs share one profile and the app repository.
class CaregiverHomeScreen extends StatefulWidget {
  const CaregiverHomeScreen({
    super.key,
    required this.repository,
    required this.onOpenDemoControls,
  });

  final GranPalRepository repository;
  final VoidCallback onOpenDemoControls;

  @override
  State<CaregiverHomeScreen> createState() => _CaregiverHomeScreenState();
}

class _CaregiverHomeScreenState extends State<CaregiverHomeScreen> {
  CaregiverDestination _destination = CaregiverDestination.home;
  bool _savingSuggestion = false;

  void _openPage(Widget page) {
    if (ModalRoute.isCurrentOf(context) != true) return;
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _selectDestination(CaregiverDestination destination) {
    setState(() => _destination = destination);
  }

  void _openEmergency(AlertEvent alert) {
    if (ModalRoute.isCurrentOf(context) != true) return;
    _selectDestination(CaregiverDestination.home);
    Navigator.of(context)
        .push(caregiverEmergencyRoute(widget.repository, alert.id));
  }

  Future<void> _respondToSuggestion(ReminderTimeSuggestion suggestion) async {
    if (_savingSuggestion || ModalRoute.isCurrentOf(context) != true) return;
    final decision = await showDialog<bool>(
      context: context,
      builder: (_) => GranPalActionDialog<bool>(
        title: suggestion.title,
        message: suggestion.detailMessage,
        choices: [
          (label: 'Use ${suggestion.suggestedTimeLabel}', value: true),
          (label: 'Keep ${suggestion.currentTimeLabel}', value: false),
        ],
      ),
    );
    if (decision == null || !mounted) return;

    setState(() => _savingSuggestion = true);
    try {
      if (decision) {
        await widget.repository.acceptReminderSuggestion(suggestion);
      } else {
        await widget.repository.dismissReminderSuggestion(
          suggestion.medicationId,
        );
      }
    } on Exception {
      if (!mounted) return;
      await showDialog<bool>(
        context: context,
        builder: (_) => const GranPalActionDialog<bool>(
          title: 'Could not save your choice',
          choices: [(label: 'Close', value: true)],
        ),
      );
    } finally {
      if (mounted) setState(() => _savingSuggestion = false);
    }
  }

  /// C2 Location (Figma 243:1092): a Large Map Card the caregiver can pan
  /// and zoom (F6), then Get directions.
  Widget _locationPage(String elderName, LocationSnapshot? location) =>
      ListView(
        padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
        children: [
          Text('$elderName’s location', style: GranPalTextStyles.headline),
          const SizedBox(height: GranPalSpacing.space16),
          GranPalMapCard(
            location: location,
            now: widget.repository.now,
            size: MapCardSize.large,
            interactive: true,
          ),
          const SizedBox(height: GranPalSpacing.space16),
          GranPalActionButton(
            label: 'Get directions',
            icon: Icons.near_me_outlined,
            onPressed: location == null
                ? null
                : () => openLocationDirections(context, location),
          ),
        ],
      );

  /// C6 More (Figma 243:1124): one Menu List with three rows.
  Widget _morePage(String elderName) => ListView(
    padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
    children: [
      const Text('More', style: GranPalTextStyles.headline),
      const SizedBox(height: GranPalSpacing.space16),
      GranPalMenuList(
        rows: [
          GranPalMenuRow(
            icon: Icons.people_outline,
            title: 'Connected people',
            subtitle: 'Invite caregivers',
            onTap: () =>
                _openPage(ConnectedPeopleScreen(repository: widget.repository)),
          ),
          GranPalMenuRow(
            icon: Icons.settings_outlined,
            title: '$elderName’s settings',
            subtitle: 'Voice and vibration',
            onTap: () => _openPage(
              CaregiverSettingsScreen(
                repository: widget.repository,
                page: CaregiverSettingsPage.elder,
              ),
            ),
          ),
          GranPalMenuRow(
            icon: Icons.notifications_none,
            title: 'Notifications',
            subtitle: 'Choose which alerts you get',
            onTap: () => _openPage(
              CaregiverSettingsScreen(
                repository: widget.repository,
                page: CaregiverSettingsPage.notifications,
              ),
            ),
          ),
        ],
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final repository = widget.repository;
    final elderName = repository.activeElder.name;
    final activeAlert = repository.activeEmergencyAlert;
    final suggestion = repository.reminderSuggestions.firstOrNull;

    // Android Back returns to the Home tab first, then leaves the app.
    return PopScope(
      canPop: _destination == CaregiverDestination.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectDestination(CaregiverDestination.home);
      },
      child: Scaffold(
        appBar: GranPalTopAppBar(
          // Figma: the brand on Home and More (C1, C6), the tab name on
          // Location and Medications (C2, C3).
          title: switch (_destination) {
            CaregiverDestination.home || CaregiverDestination.more => 'GranPal',
            _ => _destination.label,
          },
          onTitleLongPress: widget.onOpenDemoControls,
        ),
        bottomNavigationBar: CaregiverBottomNavigation(
          selectedDestination: _destination,
          onDestinationSelected: _selectDestination,
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (activeAlert != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    GranPalSpacing.screenMargin,
                    GranPalSpacing.space16,
                    GranPalSpacing.screenMargin,
                    0,
                  ),
                  child: GranPalInfoCard(
                    overline: activeAlert.type.bannerLabel,
                    title: activeAlert.title,
                    subtitle: activeAlert.subtitle,
                    icon: GranPalAlertBanner.iconFor(activeAlert.type),
                    tone: InfoCardTone.danger,
                    trailing: const Icon(
                      Icons.chevron_right,
                      color: GranPalColors.textSecondary,
                    ),
                    onTap: () => _openEmergency(activeAlert),
                  ),
                ),
              Expanded(
                child: IndexedStack(
                  index: _destination.index,
                  children: [
                    CaregiverDashboard(
                      repository: repository,
                      onViewLocation: () =>
                          _selectDestination(CaregiverDestination.location),
                      onViewAlerts: () => _openPage(
                        CaregiverAlertsScreen(repository: repository),
                      ),
                    ),
                    _locationPage(
                      elderName,
                      repository.activeElder.lastKnownLocation,
                    ),
                    MedicationList(
                      medications: repository.activeMedications,
                      elderName: elderName,
                      onAddMedication: () => _openPage(
                        AddMedicationScreen(repository: repository),
                      ),
                      suggestion: suggestion,
                      onSuggestionTap: suggestion == null || _savingSuggestion
                          ? null
                          : () => _respondToSuggestion(suggestion),
                    ),
                    _morePage(elderName),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
