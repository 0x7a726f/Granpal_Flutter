import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../theme/theme.dart';
import '../atoms/granpal_action_button.dart';
import '../molecules/granpal_text_field.dart';
import '../molecules/medication_frequency_field.dart';
import '../molecules/reminder_time_field.dart';

typedef MedicationDraft = ({
  String name,
  String dosage,
  TimeOfDay reminderTime,
  MedicationFrequency frequency,
});

/// C4 content. The caller decides what to do with a valid draft.
class AddMedicationForm extends StatefulWidget {
  const AddMedicationForm({
    super.key,
    required this.onSave,
    this.initialDraft = sampleDraft,
    this.saveError,
  });

  static const MedicationDraft sampleDraft = (
    name: 'Calcium',
    dosage: '1 tablet',
    reminderTime: TimeOfDay(hour: 14, minute: 0),
    frequency: MedicationFrequency.daily,
  );

  final MedicationDraft initialDraft;
  final ValueChanged<MedicationDraft>? onSave;
  final String? saveError;

  @override
  State<AddMedicationForm> createState() => _AddMedicationFormState();
}

class _AddMedicationFormState extends State<AddMedicationForm> {
  late final _name = TextEditingController(text: widget.initialDraft.name);
  late final _dosage = TextEditingController(text: widget.initialDraft.dosage);
  late TimeOfDay _reminderTime = widget.initialDraft.reminderTime;
  late MedicationFrequency _frequency = widget.initialDraft.frequency;
  String? _nameError;
  String? _doseError;

  @override
  void dispose() {
    _name.dispose();
    _dosage.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    final dosage = _dosage.text.trim();
    setState(() {
      _nameError = name.isEmpty ? 'Enter a medication name' : null;
      _doseError = dosage.isEmpty ? 'Enter the prescribed dose' : null;
    });
    if (_nameError != null || _doseError != null) return;

    widget.onSave?.call((
      name: name,
      dosage: dosage,
      reminderTime: _reminderTime,
      frequency: _frequency,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
              children: [
                Text(
                  'Sample medication',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: GranPalSpacing.space24),
                GranPalTextField(
                  label: 'Medication name',
                  hint: 'Enter medication name',
                  controller: _name,
                  errorText: _nameError,
                  textInputAction: TextInputAction.next,
                  onChanged: (value) {
                    if (_nameError != null && value.trim().isNotEmpty) {
                      setState(() => _nameError = null);
                    }
                  },
                ),
                const SizedBox(height: GranPalSpacing.formFieldGap),
                GranPalTextField(
                  label: 'Prescribed dose',
                  hint: 'Enter prescribed dose',
                  controller: _dosage,
                  errorText: _doseError,
                  textInputAction: TextInputAction.done,
                  onChanged: (value) {
                    if (_doseError != null && value.trim().isNotEmpty) {
                      setState(() => _doseError = null);
                    }
                  },
                ),
                const SizedBox(height: GranPalSpacing.formFieldGap),
                ReminderTimeField(
                  value: _reminderTime,
                  onChanged: (time) => setState(() => _reminderTime = time),
                ),
                const SizedBox(height: GranPalSpacing.formFieldGap),
                MedicationFrequencyField(
                  value: _frequency,
                  onChanged: (frequency) =>
                      setState(() => _frequency = frequency),
                ),
              ],
            ),
          ),
          if (widget.saveError case final error?)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: GranPalSpacing.screenMargin,
              ),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              GranPalSpacing.screenMargin,
              GranPalSpacing.space16,
              GranPalSpacing.screenMargin,
              GranPalSpacing.space24,
            ),
            child: GranPalActionButton(
              label: 'Save medication',
              onPressed: widget.onSave == null ? null : _save,
            ),
          ),
        ],
      ),
    );
  }
}
