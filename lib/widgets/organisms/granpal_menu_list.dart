import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';
import '../molecules/granpal_menu_row.dart';

/// Menu List (Figma 96:601): Menu Rows with Dividers in one bordered card.
/// The More tab (C6) uses it for Connected people, settings and Notifications.
class GranPalMenuList extends StatelessWidget {
  const GranPalMenuList({super.key, required this.rows});

  final List<GranPalMenuRow> rows;

  @override
  Widget build(BuildContext context) => Material(
    color: GranPalColors.bgSurface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(GranPalRadii.radius16),
      side: const BorderSide(color: GranPalColors.borderSubtle),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const Divider(),
          row,
        ],
      ],
    ),
  );
}
