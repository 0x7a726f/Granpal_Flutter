import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/theme/theme.dart';
import 'package:granpal/widgets/atoms/granpal_action_button.dart';
import 'package:material_ui/material_ui.dart';

/// Puts [child] in a 364 dp wide column, like the content of a Figma screen.
Future<void> pumpInScreen(WidgetTester tester, Widget child) {
  return tester.pumpWidget(
    MaterialApp(
      theme: GranPalTheme.light(),
      home: Scaffold(
        body: Center(child: SizedBox(width: 364, child: child)),
      ),
    ),
  );
}

Finder get buttonFinder => find.byType(GranPalActionButton);

/// The Material surface that paints the button's fill, outline and shape.
Material buttonMaterial(WidgetTester tester) {
  return tester.widget<Material>(
    find.descendant(of: buttonFinder, matching: find.byType(Material)).first,
  );
}

/// The colour the label is painted with.
Color? labelColor(WidgetTester tester, String label) {
  final RichText text = tester.widget<RichText>(
    find.descendant(of: find.text(label), matching: find.byType(RichText)),
  );
  return text.text.style?.color;
}

void main() {
  group('GranPalActionButton sizes', () {
    testWidgets('Standard is 56 dp high and fills the width', (tester) async {
      await pumpInScreen(
        tester,
        GranPalActionButton(label: 'Save medication', onPressed: () {}),
      );
      expect(tester.getSize(buttonFinder), const Size(364, 56));
    });

    testWidgets('Large is 72 dp high (elder screens)', (tester) async {
      await pumpInScreen(
        tester,
        GranPalActionButton(
          label: 'I’ve taken it',
          size: ActionButtonSize.large,
          onPressed: () {},
        ),
      );
      expect(tester.getSize(buttonFinder).height, 72);
    });

    testWidgets('fullWidth: false hugs the label', (tester) async {
      await pumpInScreen(
        tester,
        Align(
          alignment: Alignment.centerLeft,
          child: GranPalActionButton(
            label: 'OK',
            fullWidth: false,
            onPressed: () {},
          ),
        ),
      );
      expect(tester.getSize(buttonFinder).width, lessThan(364));
    });

    testWidgets('labels use Label/Default and Label/Large', (tester) async {
      await pumpInScreen(
        tester,
        Column(
          children: [
            GranPalActionButton(label: 'Standard', onPressed: () {}),
            GranPalActionButton(
              label: 'Large',
              size: ActionButtonSize.large,
              onPressed: () {},
            ),
          ],
        ),
      );
      TextStyle styleOf(String label) => tester
          .widget<RichText>(
            find.descendant(
              of: find.text(label),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style!;

      expect(styleOf('Standard').fontSize, 16);
      expect(styleOf('Standard').fontWeight, FontWeight.w600);
      expect(styleOf('Large').fontSize, 20);
      expect(styleOf('Large').fontWeight, FontWeight.w600);
    });
  });

  group('GranPalActionButton taps', () {
    testWidgets('an enabled button calls onPressed', (tester) async {
      var taps = 0;
      await pumpInScreen(
        tester,
        GranPalActionButton(label: 'Save medication', onPressed: () => taps++),
      );
      await tester.tap(buttonFinder);
      expect(taps, 1);
    });

    testWidgets('a disabled button does nothing when tapped', (tester) async {
      await pumpInScreen(
        tester,
        const GranPalActionButton(label: 'Save medication', onPressed: null),
      );
      final ButtonStyleButton button = tester.widget<ButtonStyleButton>(
        find.descendant(
          of: buttonFinder,
          matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
        ),
      );
      expect(button.enabled, isFalse);
      await tester.tap(buttonFinder, warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 300));
      // Still the disabled look, never the pressed one.
      expect(buttonMaterial(tester).color, GranPalColors.disabledBg);
    });
  });

  // Expected Figma colours: (default fill, default text,
  // pressed fill, pressed text, disabled fill, disabled text).
  const Map<ActionButtonStyle, List<Color>> figmaColours = {
    ActionButtonStyle.primary: [
      GranPalColors.actionPrimary,
      GranPalColors.textOnAction,
      GranPalColors.actionPrimaryPressed,
      GranPalColors.textOnAction,
      GranPalColors.disabledBg,
      GranPalColors.disabledText,
    ],
    ActionButtonStyle.secondary: [
      Colors.transparent,
      GranPalColors.actionPrimary,
      GranPalColors.statePressed,
      GranPalColors.actionPrimaryPressed,
      Colors.transparent,
      GranPalColors.disabledText,
    ],
    ActionButtonStyle.tertiary: [
      Colors.transparent,
      GranPalColors.actionPrimary,
      GranPalColors.statePressed,
      GranPalColors.actionPrimaryPressed,
      GranPalColors.disabledBg,
      GranPalColors.disabledText,
    ],
    ActionButtonStyle.emergency: [
      GranPalColors.emergency,
      GranPalColors.textOnEmergency,
      GranPalColors.emergencyPressed,
      GranPalColors.textOnEmergency,
      GranPalColors.disabledBg,
      GranPalColors.disabledText,
    ],
  };

  for (final MapEntry<ActionButtonStyle, List<Color>> entry
      in figmaColours.entries) {
    final ActionButtonStyle style = entry.key;
    final List<Color> c = entry.value;

    group('${style.name} matches Figma', () {
      testWidgets('Default: colours and pill shape', (tester) async {
        await pumpInScreen(
          tester,
          GranPalActionButton(label: 'Label', style: style, onPressed: () {}),
        );
        final Material material = buttonMaterial(tester);
        expect(material.color, c[0]);
        expect(labelColor(tester, 'Label'), c[1]);
        expect(material.shape, isA<StadiumBorder>());
      });

      testWidgets('Pressed: darker colours and 16 dp corners', (tester) async {
        await pumpInScreen(
          tester,
          GranPalActionButton(label: 'Label', style: style, onPressed: () {}),
        );
        final TestGesture gesture = await tester.startGesture(
          tester.getCenter(buttonFinder),
        );
        // Material fades colours and the shape over 200 ms.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        final Material material = buttonMaterial(tester);
        expect(material.color, c[2]);
        expect(labelColor(tester, 'Label'), c[3]);
        expect(material.shape, isA<RoundedRectangleBorder>());
        expect(
          (material.shape! as RoundedRectangleBorder).borderRadius,
          const BorderRadius.all(Radius.circular(16)),
        );

        await gesture.up();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(buttonMaterial(tester).color, c[0]);
        expect(labelColor(tester, 'Label'), c[1]);
      });

      testWidgets('Disabled: pale colours', (tester) async {
        await pumpInScreen(
          tester,
          GranPalActionButton(label: 'Label', style: style, onPressed: null),
        );
        expect(buttonMaterial(tester).color, c[4]);
        expect(labelColor(tester, 'Label'), c[5]);
      });
    });
  }

  group('Secondary outline', () {
    BorderSide sideOf(WidgetTester tester) =>
        (buttonMaterial(tester).shape! as OutlinedBorder).side;

    testWidgets('1 dp action/primary when enabled', (tester) async {
      await pumpInScreen(
        tester,
        GranPalActionButton(
          label: 'Add medication',
          style: ActionButtonStyle.secondary,
          onPressed: () {},
        ),
      );
      expect(sideOf(tester).color, GranPalColors.actionPrimary);
      expect(sideOf(tester).width, 1);
    });

    testWidgets('1 dp border/subtle when disabled', (tester) async {
      await pumpInScreen(
        tester,
        const GranPalActionButton(
          label: 'Add medication',
          style: ActionButtonStyle.secondary,
          onPressed: null,
        ),
      );
      expect(sideOf(tester).color, GranPalColors.borderSubtle);
    });

    testWidgets('other styles have no outline', (tester) async {
      await pumpInScreen(
        tester,
        GranPalActionButton(label: 'Save medication', onPressed: () {}),
      );
      expect(sideOf(tester), BorderSide.none);
    });
  });

  testWidgets('optional leading icon uses the label colour', (tester) async {
    await pumpInScreen(
      tester,
      GranPalActionButton(
        label: 'Call family',
        icon: Icons.phone,
        style: ActionButtonStyle.secondary,
        onPressed: () {},
      ),
    );
    expect(find.byIcon(Icons.phone), findsOneWidget);
    final RichText iconText = tester.widget<RichText>(
      find.descendant(
        of: find.byIcon(Icons.phone),
        matching: find.byType(RichText),
      ),
    );
    expect(iconText.text.style!.color, GranPalColors.actionPrimary);
    expect(iconText.text.style!.fontSize, 24);
  });
}
