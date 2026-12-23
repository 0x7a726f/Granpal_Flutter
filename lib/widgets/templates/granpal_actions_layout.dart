import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';

/// Screen body used by the Figma frames that end in an "Actions" block (S0,
/// E1, E2, E4, E5, Call 112, and the caregiver C1b, C5, C7a, C8, C9):
/// content at the top, or centred, and the buttons at the bottom (24 dp
/// margins, 16 dp above, 12 dp between).
///
/// On a phone held upright with Android's font size up to 130 %, the buttons
/// stay fixed at the bottom, as in Figma, and only the content scrolls. With
/// larger text, or less than 600 dp of height (small phone, landscape), fixed
/// buttons would take half the screen, so the content and the buttons
/// scroll together.
///
/// The on-screen keyboard does not count towards the height: opening it
/// must not switch the layout, because switching rebuilds the form and the
/// text field would lose focus (the keyboard closed again at once on C7a).
class GranPalActionsLayout extends StatelessWidget {
  const GranPalActionsLayout({
    super.key,
    required this.content,
    required this.actions,
    this.centerContent = false,
    this.contentGap = 0,
    this.middle,
    this.fixActions = true,
  });

  /// Widgets of the Figma "Content" block, top to bottom.
  final List<Widget> content;

  /// Widgets of the Figma "Actions" block, top to bottom (12 dp apart).
  final List<Widget> actions;

  /// Centres the content in the free space (E2, E4), as in Figma.
  final bool centerContent;

  /// Space added between the content widgets (Figma gap).
  final double contentGap;

  /// Optional widget centred in the free space between the content and the
  /// actions, like the SOS button on E1 (Figma "SOS area").
  final Widget? middle;

  /// False keeps the buttons in the scrolling page on every phone. E1 uses
  /// it so three buttons never hide the SOS circle; when everything fits the
  /// buttons still sit at the bottom as in Figma.
  final bool fixActions;

  /// Largest text scale that keeps the buttons fixed (Android "130 %").
  static const double fixedActionsMaxScale = 1.3;

  /// Smallest body height that keeps the buttons fixed.
  static const double fixedActionsMinHeight = 600;

  @override
  Widget build(BuildContext context) {
    // Android 14+ scales large text less than body text, so measure the
    // 16 dp body size that most screen text uses.
    const body = 16.0;
    final scale = MediaQuery.textScalerOf(context).scale(body) / body;
    return LayoutBuilder(
      builder: (context, constraints) {
        // The Scaffold shrinks the body by the keyboard's height and hides
        // that height from the body's MediaQuery, so read it from the
        // window, in the app's own scale (see GranPalScreenFit). The body's
        // new size rebuilds this builder.
        final view = View.of(context);
        final keyboard =
            view.viewInsets.bottom / MediaQuery.devicePixelRatioOf(context);
        return _build(
          scrollTogether:
              !fixActions ||
              scale > fixedActionsMaxScale ||
              constraints.maxHeight + keyboard < fixedActionsMinHeight,
        );
      },
    );
  }

  Widget _build({required bool scrollTogether}) {
    final actionsBlock = Padding(
      padding: const EdgeInsets.fromLTRB(
        GranPalSpacing.screenMargin,
        GranPalSpacing.space16,
        GranPalSpacing.screenMargin,
        GranPalSpacing.space24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, action) in actions.indexed) ...[
            if (index > 0) const SizedBox(height: GranPalSpacing.space12),
            action,
          ],
        ],
      ),
    );

    final scrolling = CustomScrollView(
      // Flutter's default also drags a page that fits.
      physics: const ScrollPhysics(),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (centerContent) const Spacer(),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  GranPalSpacing.screenMargin,
                  GranPalSpacing.space24,
                  GranPalSpacing.screenMargin,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, widget) in content.indexed) ...[
                      if (index > 0 && contentGap > 0)
                        SizedBox(height: contentGap),
                      widget,
                    ],
                  ],
                ),
              ),
              if (middle case final centred?)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: GranPalSpacing.space24),
                    child: Center(child: centred),
                  ),
                )
              else
                const Spacer(),
              if (scrollTogether) actionsBlock,
            ],
          ),
        ),
      ],
    );

    // The same widget tree in both cases, so a switch (for example on
    // rotating the phone) keeps the scroll position and the focused field.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: scrolling),
        if (!scrollTogether) actionsBlock,
      ],
    );
  }
}
