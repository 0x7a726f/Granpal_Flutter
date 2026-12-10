import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_toggle_row.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

enum CaregiverSettingsPage { elder, notifications }

class CaregiverSettingsScreen extends StatefulWidget {
  const CaregiverSettingsScreen({
    super.key,
    required this.repository,
    required this.page,
  });

  final GranPalRepository repository;
  final CaregiverSettingsPage page;

  @override
  State<CaregiverSettingsScreen> createState() =>
      _CaregiverSettingsScreenState();
}

class _CaregiverSettingsScreenState extends State<CaregiverSettingsScreen> {
  late bool _voicePrompts = widget.repository.settings.voicePromptsEnabled;
  late bool _vibration = widget.repository.settings.vibrationEnabled;
  late bool _missedMedication =
      widget.repository.settings.missedMedicationAlertsEnabled;
  late bool _reminderSuggestions =
      widget.repository.settings.reminderSuggestionsEnabled;
  bool _saving = false;
  String? _errorText;

  Future<void> _save() async {
    if (_saving || ModalRoute.isCurrentOf(context) != true) return;
    setState(() {
      _saving = true;
      _errorText = null;
    });
    try {
      switch (widget.page) {
        case CaregiverSettingsPage.elder:
          await widget.repository.updateElderSettings(
            voicePromptsEnabled: _voicePrompts,
            vibrationEnabled: _vibration,
          );
        case CaregiverSettingsPage.notifications:
          await widget.repository.updateNotificationSettings(
            missedMedicationAlertsEnabled: _missedMedication,
            reminderSuggestionsEnabled: _reminderSuggestions,
          );
      }
      if (mounted) Navigator.of(context).pop();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorText = 'Could not save your changes. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final elderSettings = widget.page == CaregiverSettingsPage.elder;
    final elderName = widget.repository.activeElder.name;

    final rows = elderSettings
        ? [
            GranPalToggleRow(
              icon: Icons.volume_up_outlined,
              title: 'Voice prompts',
              subtitle: 'Read reminders aloud',
              value: _voicePrompts,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _voicePrompts = value),
            ),
            GranPalToggleRow(
              icon: Icons.vibration,
              title: 'Vibration',
              subtitle: 'Vibrate with reminders',
              value: _vibration,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _vibration = value),
            ),
          ]
        : [
            // Always on: a disabled Switch that stays on (Figma C9).
            const GranPalToggleRow(
              icon: Icons.warning_amber,
              title: 'Fall alerts',
              subtitle: 'Always on for safety',
              value: true,
              onChanged: null,
            ),
            const GranPalToggleRow(
              icon: Icons.error_outline,
              title: 'SOS and help requests',
              subtitle: 'Always on for safety',
              value: true,
              onChanged: null,
            ),
            GranPalToggleRow(
              icon: Icons.medication_outlined,
              title: 'Missed medication',
              subtitle: 'A dose is not confirmed',
              value: _missedMedication,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _missedMedication = value),
            ),
            GranPalToggleRow(
              icon: Icons.schedule,
              title: 'Reminder suggestions',
              subtitle: 'A new reminder time is suggested',
              value: _reminderSuggestions,
              onChanged: _saving
                  ? null
                  : (value) => setState(() => _reminderSuggestions = value),
            ),
          ];

    final secondary = GranPalTextStyles.bodyDefault.copyWith(
      color: GranPalColors.textSecondary,
    );
    final title = elderSettings ? '$elderName’s settings' : 'Notifications';
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: GranPalTopAppBar.subpage(title: title),
        body: SafeArea(
          top: false,
          // C8 (Figma 243:1165) and C9 (243:1175): heading, intro, Toggle
          // Rows, and Save changes fixed at the bottom.
          child: GranPalActionsLayout(
            contentGap: GranPalSpacing.space16,
            content: [
              Text(title, style: GranPalTextStyles.headline),
              Text(
                elderSettings
                    ? 'Adjust the experience on $elderName’s phone.'
                    : 'Choose the alerts you receive about $elderName.',
                style: secondary,
              ),
              ...rows,
              if (!elderSettings)
                Text(
                  'Fall and SOS alerts can’t be turned off. The other alerts '
                  'apply only to your account.',
                  style: GranPalTextStyles.caption.copyWith(
                    color: GranPalColors.textSecondary,
                  ),
                ),
              if (_errorText case final error?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: GranPalTextStyles.bodyDefault.copyWith(
                      color: GranPalColors.statusDanger,
                    ),
                  ),
                ),
            ],
            actions: [
              GranPalActionButton(
                label: 'Save changes',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
