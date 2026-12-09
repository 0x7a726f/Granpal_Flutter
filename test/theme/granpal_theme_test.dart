import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:granpal/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('Colour roles match the Figma variables', () {
    // Semantic role → hex value in Figma "01 · Tokens".
    const Map<String, (Color, int)> roles = {
      'bg/screen': (GranPalColors.bgScreen, 0xFFFFFAF4),
      'bg/surface': (GranPalColors.bgSurface, 0xFFFFFFFF),
      'bg/warm': (GranPalColors.bgWarm, 0xFFFCE8D6),
      'bg/inverse': (GranPalColors.bgInverse, 0xFF3E2723),
      'bg/scrim (48 %)': (GranPalColors.bgScrim, 0x7A24160F),
      'text/primary': (GranPalColors.textPrimary, 0xFF3E2723),
      'text/secondary': (GranPalColors.textSecondary, 0xFF6B5A4E),
      'text/on-action': (GranPalColors.textOnAction, 0xFFFFFFFF),
      'text/on-emergency': (GranPalColors.textOnEmergency, 0xFFFFFFFF),
      'text/inverse': (GranPalColors.textInverse, 0xFFFFFFFF),
      'text/inverse-action': (GranPalColors.textInverseAction, 0xFF95D5B2),
      'border/default': (GranPalColors.borderDefault, 0xFF8C7A6B),
      'border/subtle': (GranPalColors.borderSubtle, 0xFFEDE2D6),
      'action/primary': (GranPalColors.actionPrimary, 0xFF2D6A4F),
      'action/primary-pressed': (
        GranPalColors.actionPrimaryPressed,
        0xFF1B4332,
      ),
      'state/selected': (GranPalColors.stateSelected, 0xFFD8F3DC),
      'state/pressed': (GranPalColors.statePressed, 0xFFB7E4C7),
      'status/ok': (GranPalColors.statusOk, 0xFF2D6A4F),
      'status/ok-bg': (GranPalColors.statusOkBg, 0xFFEEF8F1),
      'status/warning': (GranPalColors.statusWarning, 0xFF7A4500),
      'status/warning-bg': (GranPalColors.statusWarningBg, 0xFFFFF4DE),
      'status/danger': (GranPalColors.statusDanger, 0xFFB3261E),
      'status/danger-bg': (GranPalColors.statusDangerBg, 0xFFFDECEA),
      'status/neutral-bg': (GranPalColors.statusNeutralBg, 0xFFF8F0E6),
      'emergency': (GranPalColors.emergency, 0xFFB3261E),
      'emergency-pressed': (GranPalColors.emergencyPressed, 0xFF8C1D18),
      'disabled/bg': (GranPalColors.disabledBg, 0xFFEDE2D6),
      'disabled/text': (GranPalColors.disabledText, 0xFF8C7A6B),
      'brand/accent': (GranPalColors.brandAccent, 0xFFE8674A),
      'map/base': (GranPalColors.mapBase, 0xFFEDE2D6),
      'map/road': (GranPalColors.mapRoad, 0xFFFFFFFF),
      'map/park': (GranPalColors.mapPark, 0xFFD8F3DC),
    };

    roles.forEach((name, value) {
      test(name, () => expect(value.$1, Color(value.$2)));
    });
  });

  group('Text styles match the Figma text styles', () {
    // name → (style, size, line height, weight, letter spacing in dp)
    const Map<String, (TextStyle, double, double, FontWeight, double)>
    styles = {
      'Display': (GranPalTextStyles.display, 36, 44, FontWeight.w700, -0.36),
      'Headline': (GranPalTextStyles.headline, 28, 36, FontWeight.w700, -0.28),
      'Title': (GranPalTextStyles.title, 20, 28, FontWeight.w600, 0),
      'Body/Large': (GranPalTextStyles.bodyLarge, 18, 26, FontWeight.w400, 0),
      'Body/Default': (
        GranPalTextStyles.bodyDefault,
        16,
        24,
        FontWeight.w400,
        0,
      ),
      'Label/Large': (GranPalTextStyles.labelLarge, 20, 28, FontWeight.w600, 0),
      'Label/Default': (
        GranPalTextStyles.labelDefault,
        16,
        24,
        FontWeight.w600,
        0,
      ),
      'Label/Small': (GranPalTextStyles.labelSmall, 14, 20, FontWeight.w600, 0),
      'Caption': (GranPalTextStyles.caption, 14, 20, FontWeight.w400, 0),
      'Overline': (GranPalTextStyles.overline, 14, 20, FontWeight.w600, 0.56),
    };

    styles.forEach((name, spec) {
      test(name, () {
        final (TextStyle style, size, lineHeight, weight, spacing) = spec;
        expect(style.fontFamily, 'Inter');
        expect(style.fontSize, size);
        expect(style.fontSize! * style.height!, closeTo(lineHeight, 0.001));
        expect(style.fontWeight, weight);
        expect(style.letterSpacing, closeTo(spacing, 0.001));
        expect(style.leadingDistribution, TextLeadingDistribution.even);
      });
    });
  });

  group('GranPalTheme.light()', () {
    final ThemeData theme = GranPalTheme.light();

    test('uses Material 3, the warm screen colour and standard density', () {
      expect(theme.useMaterial3, isTrue);
      expect(theme.scaffoldBackgroundColor, GranPalColors.bgScreen);
      expect(theme.visualDensity, VisualDensity.standard);
      expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
    });

    test('colour scheme uses the semantic roles', () {
      final ColorScheme scheme = theme.colorScheme;
      expect(scheme.primary, GranPalColors.actionPrimary);
      expect(scheme.onPrimary, GranPalColors.textOnAction);
      expect(scheme.error, GranPalColors.statusDanger);
      expect(scheme.surface, GranPalColors.bgSurface);
      expect(scheme.onSurface, GranPalColors.textPrimary);
      expect(scheme.onSurfaceVariant, GranPalColors.textSecondary);
      expect(scheme.outline, GranPalColors.borderDefault);
      expect(scheme.outlineVariant, GranPalColors.borderSubtle);
      expect(scheme.inverseSurface, GranPalColors.bgInverse);
    });

    test('Material text roles follow the Figma mapping', () {
      final TextTheme t = theme.textTheme;
      expect(t.displaySmall!.fontSize, 36);
      expect(t.headlineMedium!.fontSize, 28);
      expect(t.titleLarge!.fontSize, 20);
      expect(t.bodyLarge!.fontSize, 18);
      expect(t.bodyMedium!.fontSize, 16);
      expect(t.bodySmall!.fontSize, 14);
      expect(t.labelLarge!.fontWeight, FontWeight.w600);
      expect(t.labelLarge!.fontSize, 16);
      expect(t.labelMedium!.fontSize, 14);
      expect(t.labelSmall!.letterSpacing, closeTo(0.56, 0.001));
      for (final TextStyle? style in [
        t.displaySmall,
        t.headlineMedium,
        t.titleLarge,
        t.bodyLarge,
        t.bodyMedium,
        t.bodySmall,
        t.labelLarge,
      ]) {
        expect(style!.fontFamily, 'Inter');
        expect(style.color, GranPalColors.textPrimary);
      }
    });

    test('no Material text role is smaller than 14 dp', () {
      final TextTheme t = theme.textTheme;
      for (final TextStyle? style in [
        t.displayLarge,
        t.displayMedium,
        t.displaySmall,
        t.headlineLarge,
        t.headlineMedium,
        t.headlineSmall,
        t.titleLarge,
        t.titleMedium,
        t.titleSmall,
        t.bodyLarge,
        t.bodyMedium,
        t.bodySmall,
        t.labelLarge,
        t.labelMedium,
        t.labelSmall,
      ]) {
        expect(style!.fontSize, greaterThanOrEqualTo(14));
      }
    });

    test('floating field label is drawn at Caption size (14 dp)', () {
      final TextStyle label = WidgetStateProperty.resolveAs(
        theme.inputDecorationTheme.floatingLabelStyle!,
        <WidgetState>{},
      );
      expect(
        label.fontSize! * GranPalTheme.floatingLabelScale,
        closeTo(14, 0.001),
      );
      expect(label.color, GranPalColors.textSecondary);
    });

    test('field outlines follow the Figma Text Field states', () {
      final InputDecorationThemeData input = theme.inputDecorationTheme;
      OutlineInputBorder border(InputBorder? b) => b! as OutlineInputBorder;

      expect(
        border(input.enabledBorder).borderSide.color,
        GranPalColors.borderDefault,
      );
      expect(border(input.enabledBorder).borderSide.width, 1);
      expect(
        border(input.focusedBorder).borderSide.color,
        GranPalColors.actionPrimary,
      );
      expect(border(input.focusedBorder).borderSide.width, 2);
      expect(
        border(input.errorBorder).borderSide.color,
        GranPalColors.statusDanger,
      );
      expect(
        border(input.disabledBorder).borderSide.color,
        GranPalColors.borderSubtle,
      );
      expect(
        border(input.enabledBorder).borderRadius,
        const BorderRadius.all(Radius.circular(12)),
      );
    });
  });

  group('Material components inside the GranPal theme', () {
    Future<void> pumpApp(WidgetTester tester, Widget home) {
      return tester.pumpWidget(
        MaterialApp(theme: GranPalTheme.light(), home: home),
      );
    }

    testWidgets('plain Material buttons size to their label', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Row(
            children: [
              TextButton(onPressed: () {}, child: const Text('Cancel')),
              FilledButton(onPressed: () {}, child: const Text('OK')),
            ],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(TextButton)).width, lessThan(200));
      expect(tester.getSize(find.byType(FilledButton)).height, 56);
    });

    testWidgets('time picker (typing mode) lays out like Figma 49:814', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showTimePicker(
                context: context,
                initialTime: const TimeOfDay(hour: 14, minute: 0),
                initialEntryMode: TimePickerEntryMode.input,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(alwaysUse24HourFormat: true),
                  child: child!,
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // No layout overflow, and Cancel and OK sit side by side.
      expect(tester.takeException(), isNull);
      expect(find.text('Enter time'), findsOneWidget);
      final Rect cancel = tester.getRect(find.text('Cancel'));
      final Rect ok = tester.getRect(find.text('OK'));
      expect(cancel.top, ok.top);
      expect(cancel.right, lessThan(ok.left));

      // Tapping the hour selects it: state/selected fill and a 2 dp green
      // outline with 12 dp corners.
      // The hour and minute boxes are the two text fields of the dialog.
      InputDecorator box(int index) => tester.widget<InputDecorator>(
        find.descendant(
          of: find.byType(TextField).at(index),
          matching: find.byType(InputDecorator),
        ),
      );
      await tester.tap(find.byType(TextField).at(0));
      await tester.pumpAndSettle();
      final InputDecorator hour = box(0);
      expect(hour.isFocused, isTrue);
      expect(hour.decoration.fillColor, GranPalColors.stateSelected);
      final OutlineInputBorder focused =
          hour.decoration.focusedBorder! as OutlineInputBorder;
      expect(focused.borderSide.color, GranPalColors.actionPrimary);
      expect(focused.borderSide.width, 2);
      expect(focused.borderRadius, const BorderRadius.all(Radius.circular(12)));

      final InputDecorator minute = box(1);
      expect(minute.decoration.fillColor, GranPalColors.bgScreen);
    });
  });

  group('Inter font is bundled with the app', () {
    TestWidgetsFlutterBinding.ensureInitialized();

    test('Regular, Semi Bold and Bold are in the font manifest', () async {
      final String manifest = await rootBundle.loadString('FontManifest.json');
      final List<dynamic> families = jsonDecode(manifest) as List<dynamic>;
      final Map<String, dynamic> inter = families
          .cast<Map<String, dynamic>>()
          .firstWhere((family) => family['family'] == 'Inter');
      final List<dynamic> fonts = inter['fonts'] as List<dynamic>;
      final Map<int, String> byWeight = {
        for (final dynamic font in fonts)
          (font as Map<String, dynamic>)['weight'] as int:
              font['asset'] as String,
      };
      expect(byWeight.keys, containsAll(<int>[400, 600, 700]));
      for (final String asset in byWeight.values) {
        final ByteData data = await rootBundle.load(asset);
        expect(data.lengthInBytes, greaterThan(100000));
      }
    });

    test('the Inter licence is bundled', () async {
      final String licence = await rootBundle.loadString(interLicenseAsset);
      expect(licence, contains('SIL Open Font License'));
    });
  });
}
