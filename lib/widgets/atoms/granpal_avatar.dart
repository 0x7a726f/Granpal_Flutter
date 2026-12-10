import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Figma Avatar sizes: Small (40 dp) for lists, Large (56 dp) for headers.
enum AvatarSize { small, large }

/// GranPal Avatar (Figma atom 92:434): a person's initials in a circle.
class GranPalAvatar extends StatelessWidget {
  const GranPalAvatar({
    super.key,
    required this.initials,
    this.size = AvatarSize.small,
  });

  final String initials;
  final AvatarSize size;

  @override
  Widget build(BuildContext context) {
    final large = size == AvatarSize.large;
    final dimension = large ? GranPalSizes.avatarLarge : GranPalSizes.avatar;
    return ExcludeSemantics(
      child: Container(
        width: dimension,
        height: dimension,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: GranPalColors.stateSelected,
          shape: BoxShape.circle,
        ),
        child: Text(
          initials,
          maxLines: 1,
          style:
              (large ? GranPalTextStyles.title : GranPalTextStyles.labelDefault)
                  .copyWith(color: GranPalColors.actionPrimary),
        ),
      ),
    );
  }
}
