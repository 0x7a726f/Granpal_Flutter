import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../theme/theme.dart';
import 'granpal_select_field.dart';
import 'granpal_selection_option.dart';

/// Daily/Weekly selector (Figma 49:813).
///
/// Closed, it shows the chevron, as the component does (the C4 frame hides
/// it). Open, the field uses the Select Field's Focused state (49:740) with
/// an up chevron, and the choices are Selection Options (41:352) 8 dp below.
/// Both points are listed in the README differences.
class MedicationFrequencyField extends StatefulWidget {
  const MedicationFrequencyField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final MedicationFrequency value;
  final ValueChanged<MedicationFrequency>? onChanged;

  @override
  State<MedicationFrequencyField> createState() =>
      _MedicationFrequencyFieldState();
}

class _MedicationFrequencyFieldState extends State<MedicationFrequencyField> {
  bool _isOpen = false;

  @override
  void didUpdateWidget(MedicationFrequencyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null) _isOpen = false;
  }

  void _choose(MedicationFrequency value) {
    setState(() => _isOpen = false);
    widget.onChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GranPalSelectField(
          label: 'Frequency',
          value: widget.value.label,
          isOpen: _isOpen,
          onPressed: widget.onChanged == null
              ? null
              : () => setState(() => _isOpen = !_isOpen),
        ),
        if (_isOpen) ...[
          const SizedBox(height: GranPalSpacing.space8),
          for (final frequency in MedicationFrequency.values)
            GranPalSelectionOption(
              label: frequency.label,
              selected: frequency == widget.value,
              onTap: () => _choose(frequency),
            ),
        ],
      ],
    );
  }
}
