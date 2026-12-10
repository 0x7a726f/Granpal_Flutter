import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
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
  });

  final Medication medication;

  /// False when Grandpa opens a dose before its time (early confirmation).
  final bool isDue;
  final Future<void> Function() onConfirm;
  final Future<void> Function() onLater;

  @override
  State<MedicationReminderScreen> createState() =>
      _MedicationReminderScreenState();
}

class _MedicationReminderScreenState extends State<MedicationReminderScreen> {
  bool _isSaving = false;
  String? _errorText;

  Future<void> _openVoiceReply() async {
    final response = await showDialog<bool>(
      context: context,
      builder: (_) => const GranPalVoiceReplyDialog(
        choices: [
          (label: "I've taken it", value: true),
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
