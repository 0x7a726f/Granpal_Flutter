import 'package:material_ui/material_ui.dart';

import '../../data/models/medication.dart';
import '../../theme/theme.dart';
import 'granpal_select_field.dart';

/// Daily/Weekly selector (Figma 49:813).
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
          Material(
            color: GranPalColors.bgSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(GranPalRadii.radius12),
              side: const BorderSide(color: GranPalColors.borderSubtle),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final frequency in MedicationFrequency.values)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: GranPalSpacing.space16,
                    ),
                    minTileHeight: GranPalSizes.button,
                    titleTextStyle: GranPalTextStyles.bodyDefault.copyWith(
                      color: GranPalColors.textPrimary,
                    ),
                    title: Text(frequency.label),
                    selected: frequency == widget.value,
                    selectedTileColor: GranPalColors.stateSelected,
                    trailing: frequency == widget.value
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => _choose(frequency),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
