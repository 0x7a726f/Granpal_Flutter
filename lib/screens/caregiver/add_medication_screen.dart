import 'package:material_ui/material_ui.dart';

import '../../data/repositories/granpal_repository.dart';
import '../../widgets/organisms/add_medication_form.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

/// Hosts the editable C4 draft and returns to C3 after a successful write.
class AddMedicationScreen extends StatefulWidget {
  const AddMedicationScreen({super.key, required this.repository});

  final GranPalRepository repository;

  @override
  State<AddMedicationScreen> createState() => _AddMedicationScreenState();
}

class _AddMedicationScreenState extends State<AddMedicationScreen> {
  bool _isSaving = false;
  String? _saveError;

  Future<void> _save(MedicationDraft draft) async {
    if (_isSaving || ModalRoute.isCurrentOf(context) != true) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _saveError = null;
    });

    try {
      await widget.repository.addMedication(
        name: draft.name,
        dosage: draft.dosage,
        scheduledHour: draft.reminderTime.hour,
        scheduledMinute: draft.reminderTime.minute,
        frequency: draft.frequency,
      );
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = 'Could not save medication. Try again.';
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
        appBar: const GranPalTopAppBar.subpage(title: 'Add medication'),
        body: AbsorbPointer(
          absorbing: _isSaving,
          child: AddMedicationForm(
            onSave: _isSaving ? null : _save,
            saveError: _saveError,
          ),
        ),
      ),
    );
  }
}
