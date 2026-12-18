import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Top App Bar (Figma 96:511 and 96:523).
class GranPalTopAppBar extends StatelessWidget implements PreferredSizeWidget {
  const GranPalTopAppBar({
    super.key,
    required this.title,
    this.onTitleLongPress,
    this.actions,
  }) : _showBack = false;

  const GranPalTopAppBar.subpage({super.key, required this.title, this.actions})
    : onTitleLongPress = null,
      _showBack = true;

  final String title;
  final VoidCallback? onTitleLongPress;
  final List<Widget>? actions;
  final bool _showBack;

  static const double _backInset = GranPalSpacing.space8;
  static const double _titleAfterBack =
      _backInset + GranPalSizes.iconButton + GranPalSpacing.space4;
  static const double _toolbarHeight = 64;

  @override
  Size get preferredSize =>
      const Size.fromHeight(_toolbarHeight + GranPalStrokes.stroke1);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: onTitleLongPress == null
          ? Text(title)
          : GestureDetector(onLongPress: onTitleLongPress, child: Text(title)),
      automaticallyImplyLeading: false,
      toolbarHeight: _toolbarHeight,
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(GranPalStrokes.stroke1),
        child: SizedBox(height: GranPalStrokes.stroke1),
      ),
      titleSpacing: _showBack ? 0 : null,
      leadingWidth: _showBack ? _titleAfterBack : null,
      leading: _showBack
          ? const Padding(
              padding: EdgeInsets.only(left: _backInset),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox.square(
                  dimension: GranPalSizes.iconButton,
                  child: BackButton(),
                ),
              ),
            )
          : null,
      actions: actions == null
          ? null
          : [...actions!, const SizedBox(width: _backInset)],
    );
  }
}
