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
  static const double _toolbarHeight = 64;

  @override
  Size get preferredSize =>
      const Size.fromHeight(_toolbarHeight + GranPalStrokes.stroke1);

  @override
  Widget build(BuildContext context) {
    final tapSize = GranPalTapTarget.minOf(context);
    return AppBar(
      title: onTitleLongPress == null
          ? Text(title)
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onLongPress: onTitleLongPress,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minWidth: tapSize,
                  minHeight: tapSize,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(title),
                ),
              ),
            ),
      automaticallyImplyLeading: false,
      toolbarHeight: _toolbarHeight,
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(GranPalStrokes.stroke1),
        child: SizedBox(height: GranPalStrokes.stroke1),
      ),
      titleSpacing: _showBack ? 0 : null,
      leadingWidth: _showBack
          ? _backInset + tapSize + GranPalSpacing.space4
          : null,
      leading: _showBack
          ? Padding(
              padding: const EdgeInsets.only(left: _backInset),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SizedBox.square(
                  dimension: tapSize,
                  child: const BackButton(),
                ),
              ),
            )
          : null,
      actions: actions == null
          ? null
          : [
              for (final action in actions!)
                Center(
                  child: SizedBox.square(dimension: tapSize, child: action),
                ),
              const SizedBox(width: _backInset),
            ],
    );
  }
}
