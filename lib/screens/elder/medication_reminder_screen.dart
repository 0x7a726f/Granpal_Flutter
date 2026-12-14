import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../services/text_to_speech.dart';
import '../../services/vibration.dart';
import '../../widgets/organisms/elder_medication_reminder.dart';
import '../../widgets/organisms/granpal_action_dialog.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

/// E4 medication reminder (Figma 182:6726).
class MedicationReminderScreen extends StatefulWidget {
  const MedicationReminderScreen({
    super.key,
    required this.medication,
    required this.onConfirm,
    required this.onLater,
    this.isDue = true,
    this.voicePromptsEnabled = true,
    this.vibrationEnabled = true,
  });

  /// Spoken reminder read aloud when C8 **Voice prompts** is enabled.
  static String spokenPrompt(Medication medication, {required bool isDue}) =>
      isDue
      ? 'It’s time for your medication. ${medication.name}, '
            '${medication.dosage}. Say I’ve taken it or Later.'
      : 'Your next medication is ${medication.name}, '
            '${medication.dosage}, at ${medication.formattedTime}.';

  final Medication medication;

  /// False when Grandpa opens a dose before its time (early confirmation).
  final bool isDue;

  /// Mirrors Grandpa's C8 **Voice prompts** preference.
  final bool voicePromptsEnabled;

  /// Mirrors Grandpa's C8 **Vibration** preference.
  final bool vibrationEnabled;
  final Future<void> Function() onConfirm;
  final Future<void> Function() onLater;

  @override
  State<MedicationReminderScreen> createState() =>
      _MedicationReminderScreenState();
}

class _MedicationReminderScreenState extends State<MedicationReminderScreen> {
  bool _isSaving = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    if (widget.voicePromptsEnabled) {
      unawaited(
        TextToSpeech.speak(
          MedicationReminderScreen.spokenPrompt(
            widget.medication,
            isDue: widget.isDue,
          ),
          owner: this,
        ),
      );
    }
    if (widget.vibrationEnabled) {
      unawaited(
        GranPalVibration.vibrate(
          VibrationPattern.medicationReminder,
          owner: this,
        ),
      );
    }
  }

  @override
  void dispose() {
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
    super.dispose();
  }

  Future<void> _openVoiceReply() async {
    unawaited(TextToSpeech.stop(owner: this));
    final response = await showDialog<bool>(
      context: context,
      builder: (_) => const GranPalVoiceReplyDialog(
        choices: [
          (label: 'I’ve taken it', value: true),
          (label: 'Later', value: false),
        ],
      ),
    );
    if (mounted && response != null) {
      await _save(response ? widget.onConfirm : widget.onLater);
    }
  }

  Future<void> _save(Future<void> Function() action) async {
    if (_isSaving || ModalRoute.isCurrentOf(context) != true) return;
    unawaited(TextToSpeech.stop(owner: this));
    unawaited(GranPalVibration.cancel(owner: this));
    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      await action();
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = 'Could not save your response. Try again.';
      });
      return;
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: Scaffold(
        // Figma E4 has no Back arrow; Android Back still closes it.
        appBar: const GranPalTopAppBar(title: 'Medication reminder'),
        body: SafeArea(
          top: false,
          child: ElderMedicationReminder(
            medication: widget.medication,
            isDue: widget.isDue,
            onConfirm: _isSaving ? null : () => _save(widget.onConfirm),
            onLater: _isSaving ? null : () => _save(widget.onLater),
            onVoiceReply: _isSaving ? null : _openVoiceReply,
            errorText: _errorText,
          ),
        ),
      ),
    );
  }
}
