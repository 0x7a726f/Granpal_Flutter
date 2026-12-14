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

  /// Largest text size inside the time picker. Flutter's dialog grows only up
  /// to 110 % text, so with Android's largest font (200 %) the OK button was
  /// pushed out of the dialog. At 150 % everything still fits.
  static const double maxTextScale = 1.5;

  /// Shared with the Design gallery: 24-hour typing mode and the text size
  /// limit above.
  static Widget pickerBuilder(BuildContext context, Widget? child) {
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        alwaysUse24HourFormat: true,
        textScaler: MediaQuery.textScalerOf(context)
            .clamp(maxScaleFactor: maxTextScale),
      ),
      child: child!,
    );
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: value,
      initialEntryMode: TimePickerEntryMode.input,
      builder: pickerBuilder,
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
