import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import 'granpal_select_field.dart';

class ReminderTimeField extends StatelessWidget {
  const ReminderTimeField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final TimeOfDay value;
  final ValueChanged<TimeOfDay> onChanged;

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: value,
      initialEntryMode: TimePickerEntryMode.input,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (context.mounted && picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    return GranPalSelectField(
      label: 'Reminder time',
      value: formatTime24h(value.hour, value.minute),
      onPressed: () => _pickTime(context),
      showChevron: false,
    );
  }
}
