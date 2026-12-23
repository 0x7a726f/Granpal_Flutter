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
import '../../widgets/templates/granpal_actions_layout.dart';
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

  /// Shortest C2 page (dp) on which the map shrinks to fit. It leaves room
  /// for the heading, the place name and Get directions (each may take two
  /// lines at 130 % text) and a map of at least Figma's Small 152 dp.
  static const double locationFitMinHeight = 504;
  final VoidCallback onOpenDemoControls;

  @override
  State<CaregiverHomeScreen> createState() => CaregiverHomeScreenState();
}

class CaregiverHomeScreenState extends State<CaregiverHomeScreen> {
  CaregiverDestination _destination = CaregiverDestination.home;
  bool _savingSuggestion = false;

  /// Whether the Location tab has been opened. The tabs stay built in the
  /// IndexedStack, so without this the hidden C2 map would download map
  /// tiles before anyone looks at it (OpenStreetMap's tile policy asks apps
  /// not to). Once opened it stays built, so its pan and zoom are kept.
  bool _locationOpened = false;

  /// Keeps the C2 map widget (and its pan, zoom and tile provider) alive when
  /// the page switches between its fitted Column and scrollable ListView
  /// layouts (for example when an alert banner appears or disappears).
  final GlobalKey _locationMapKey = GlobalKey();

  void _openPage(Widget page) {
    if (ModalRoute.isCurrentOf(context) != true) return;
    Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  }

  void _selectDestination(CaregiverDestination destination) {
    setState(() {
      _destination = destination;
      if (destination == CaregiverDestination.location) {
        _locationOpened = true;
      }
    });
  }

  /// Switches the active caregiver tab (used when routing from a notification).
  void selectDestination(CaregiverDestination destination) =>
      _selectDestination(destination);

  /// Switches to the Medications tab (C3) and opens the C3a suggestion dialog
  /// for [medicationId] when that suggestion is still active.
  Future<void> openSuggestionForMedication(String medicationId) async {
    _selectDestination(CaregiverDestination.medications);
    final suggestion = widget.repository.reminderSuggestions
        .where((item) => item.medicationId == medicationId)
        .firstOrNull;
    if (suggestion != null) {
      await _respondToSuggestion(suggestion);
    }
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
  ///
  /// The page does not scroll: the map gives up height so Get directions
  /// stays on screen, for example under an alert banner. Figma's 464 dp is
  /// the most it gets. (Dragging on a map moves the map, so scrolling past a
  /// big map was hard.) With large text (over 130 %, as in
  /// [GranPalActionsLayout]) or a page shorter than
  /// [CaregiverHomeScreen.locationFitMinHeight], the page scrolls instead,
  /// with Figma's Medium map.
  Widget _locationPage(String elderName, LocationSnapshot? location) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final heading = Text(
            '$elderName’s location',
            style: GranPalTextStyles.headline,
          );
          final directions = GranPalActionButton(
            label: 'Get directions',
            icon: Icons.near_me_outlined,
            onPressed: location == null
                ? null
                : () => openLocationDirections(context, location),
          );
          final fit =
              MediaQuery.textScalerOf(context).scale(1) <=
                  GranPalActionsLayout.fixedActionsMaxScale &&
              constraints.maxHeight >= CaregiverHomeScreen.locationFitMinHeight;
          final card = GranPalMapCard(
            key: _locationMapKey,
            location: location,
            now: widget.repository.now,
            size: fit ? MapCardSize.large : MapCardSize.medium,
            interactive: true,
            fitHeight: fit,
          );
          if (!fit) {
            return ListView(
              physics: const ScrollPhysics(),
              padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
              children: [
                heading,
                const SizedBox(height: GranPalSpacing.space16),
                card,
                const SizedBox(height: GranPalSpacing.space16),
                directions,
              ],
            );
          }
          return Padding(
            padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: GranPalSpacing.space16),
                Flexible(child: card),
                const SizedBox(height: GranPalSpacing.space16),
                directions,
              ],
            ),
          );
        },
      );

  /// C6 More (Figma 243:1124): one Menu List with three rows.
  Widget _morePage(String elderName) => ListView(
    physics: const ScrollPhysics(),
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
                    if (_locationOpened)
                      _locationPage(
                        elderName,
                        repository.activeElder.lastKnownLocation,
                      )
                    else
                      const SizedBox.shrink(),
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
