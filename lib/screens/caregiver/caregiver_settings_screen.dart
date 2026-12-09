import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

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

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: GranPalTopAppBar.subpage(
          title: elderSettings ? "$elderName's settings" : 'Notifications',
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
            children: [
              if (elderSettings) ...[
                SwitchListTile(
                  title: const Text('Voice prompts'),
                  subtitle: const Text('Read reminders aloud'),
                  value: _voicePrompts,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _voicePrompts = value),
                ),
                SwitchListTile(
                  title: const Text('Vibration'),
                  subtitle: const Text('Vibrate with reminders'),
                  value: _vibration,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _vibration = value),
                ),
              ] else ...[
                const ListTile(
                  title: Text('Fall alerts'),
                  subtitle: Text('Always on for safety'),
                  trailing: Icon(Icons.lock_outline),
                ),
                const ListTile(
                  title: Text('SOS and help requests'),
                  subtitle: Text('Always on for safety'),
                  trailing: Icon(Icons.lock_outline),
                ),
                SwitchListTile(
                  title: const Text('Missed medication'),
                  subtitle: const Text('A dose is not confirmed'),
                  value: _missedMedication,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _missedMedication = value),
                ),
                SwitchListTile(
                  title: const Text('Reminder suggestions'),
                  subtitle: const Text('A new reminder time is suggested'),
                  value: _reminderSuggestions,
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _reminderSuggestions = value),
                ),
              ],
              const SizedBox(height: GranPalSpacing.space24),
              GranPalActionButton(
                label: 'Save changes',
                onPressed: _saving ? null : _save,
              ),
              if (_errorText case final error?) ...[
                const SizedBox(height: GranPalSpacing.space8),
                Semantics(liveRegion: true, child: Text(error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
