import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';
import '../molecules/granpal_menu_row.dart';
import '../molecules/granpal_selection_option.dart';

/// One older adult in the open Elder Selector.
typedef ElderSelectorPerson = ({String label, bool selected});

/// Elder Selector (Figma 46:464) on C1: the caregiver sees whose dashboard
/// this is, and opens the list of connected older adults (C1a).
///
/// * Closed: a 92 dp card with the person icon, the name, a status line
///   ("Connected · Updated 2 min ago") and a down chevron.
/// * Open: the same card, then one Selection Option per person, a Divider
///   and the "Add a person" Menu Row.
///
/// Only the selected person can be tapped (it closes the list): the others
/// are shown at 72 % opacity, because the demo has no person switching.
class GranPalElderSelector extends StatefulWidget {
  const GranPalElderSelector({
    super.key,
    required this.name,
    required this.status,
    required this.people,
    required this.onAddPerson,
    this.initiallyOpen = false,
  });

  final String name;
  final String status;
  final List<ElderSelectorPerson> people;
  final VoidCallback onAddPerson;
  final bool initiallyOpen;

  static const double headerHeight = 92;

  @override
  State<GranPalElderSelector> createState() => _GranPalElderSelectorState();
}

class _GranPalElderSelectorState extends State<GranPalElderSelector> {
  late bool _open = widget.initiallyOpen;

  void _toggle() => setState(() => _open = !_open);

  void _addPerson() {
    setState(() => _open = false);
    widget.onAddPerson();
  }

  @override
  Widget build(BuildContext context) {
    final header = Semantics(
      button: true,
      hint: _open ? 'Close the list of people' : 'Choose a person',
      child: Material(
        color: GranPalColors.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(GranPalRadii.radius12),
          side: const BorderSide(color: GranPalColors.borderDefault),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _toggle,
          highlightColor: GranPalColors.statePressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: GranPalElderSelector.headerHeight,
            ),
            child: Padding(
              padding: const EdgeInsets.all(GranPalSpacing.space16),
              child: Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: GranPalSizes.icon,
                    color: GranPalColors.textSecondary,
                  ),
                  const SizedBox(width: GranPalSpacing.space12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.name,
                          style: GranPalTextStyles.title.copyWith(
                            color: GranPalColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: GranPalSpacing.space4),
                        Text(
                          widget.status,
                          style: GranPalTextStyles.caption.copyWith(
                            color: GranPalColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: GranPalSpacing.space12),
                  // Figma keeps the down chevron in the open state too.
                  const Icon(
                    Icons.keyboard_arrow_down,
                    size: GranPalSizes.icon,
                    color: GranPalColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (_open) ...[
          const SizedBox(height: GranPalSpacing.space8),
          for (final person in widget.people)
            person.selected
                ? GranPalSelectionOption(
                    label: person.label,
                    selected: true,
                    onTap: _toggle,
                  )
                : Opacity(
                    opacity: 0.72,
                    child: GranPalSelectionOption(
                      label: person.label,
                      selected: false,
                      onTap: null,
                    ),
                  ),
          const Divider(),
          GranPalMenuRow(
            icon: Icons.person_add_outlined,
            title: 'Add a person',
            subtitle: 'Connect another older adult',
            onTap: _addPerson,
          ),
        ],
      ],
    );
  }
}
