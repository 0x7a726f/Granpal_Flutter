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
///
/// Only one field looks active at a time: opening the list takes focus from
/// the other fields (a focused text field loses its outline and keyboard),
/// and the list closes as soon as another field gets focus.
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

  /// Holds focus while the list is open. Skipped by keyboard traversal, which
  /// still reaches the field and options inside it.
  final FocusNode _focusNode = FocusNode(
    debugLabel: 'Frequency',
    skipTraversal: true,
  );

  @override
  void didUpdateWidget(MedicationFrequencyField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.onChanged == null) _isOpen = false;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _isOpen = !_isOpen);
    // A keyboard user already has focus on the field inside: keep it there.
    if (_isOpen && !_focusNode.hasFocus) _focusNode.requestFocus();
  }

  void _onFocusChange(bool hasFocus) {
    if (!hasFocus && _isOpen) setState(() => _isOpen = false);
  }

  void _choose(MedicationFrequency value) {
    setState(() => _isOpen = false);
    widget.onChanged?.call(value);
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      onFocusChange: _onFocusChange,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GranPalSelectField(
            label: 'Frequency',
            value: widget.value.label,
            isOpen: _isOpen,
            onPressed: widget.onChanged == null ? null : _toggle,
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
      ),
    );
  }
}
