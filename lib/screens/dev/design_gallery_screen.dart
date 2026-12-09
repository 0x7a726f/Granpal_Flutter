import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_text_field.dart';
import 'medication_preview_screen.dart';

/// Temporary developer screen (not a Figma screen): shows the Stage 3 design
/// system — colours, text styles, Action Button and Text Field — so they can
/// be compared with the Figma "Our Assets" page on the emulator.
///
/// It is the app's home until S0 (role selection) is built in step 5.
class DesignGalleryScreen extends StatefulWidget {
  const DesignGalleryScreen({super.key});

  @override
  State<DesignGalleryScreen> createState() => _DesignGalleryScreenState();
}

class _DesignGalleryScreenState extends State<DesignGalleryScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _doseController = TextEditingController(
    text: '1 tablet',
  );
  final TextEditingController _disabledController = TextEditingController(
    text: 'Vitamin D',
  );
  bool _buttonsEnabled = true;
  String _lastTapped = 'nothing yet';
  String? _nameError;
  bool _switchValue = true;
  TimeOfDay _time = const TimeOfDay(hour: 14, minute: 0);

  @override
  void dispose() {
    _nameController.dispose();
    _doseController.dispose();
    _disabledController.dispose();
    super.dispose();
  }

  void _checkName() {
    setState(() {
      _nameError = _nameController.text.trim().isEmpty
          ? 'Enter a medication name'
          : null;
    });
  }

  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: _time,
      initialEntryMode: TimePickerEntryMode.input,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _time = picked);
  }

  @override
  Widget build(BuildContext context) {
    final String time =
        '${_time.hour.toString().padLeft(2, '0')}:'
        '${_time.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('GranPal · Design system')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          GranPalSpacing.screenMargin,
          GranPalSpacing.space24,
          GranPalSpacing.screenMargin,
          GranPalSpacing.space32,
        ),
        children: [
          GranPalActionButton(
            label: 'Medication preview',
            style: ActionButtonStyle.secondary,
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => const MedicationPreviewScreen(),
              ),
            ),
          ),
          const _SectionTitle('Colours'),
          const _ColourGrid(),
          const _SectionTitle('Text styles'),
          const _TextStyleList(),
          const _SectionTitle('Action Button'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            tileColor: Colors.transparent,
            title: const Text('Buttons enabled'),
            value: _buttonsEnabled,
            onChanged: (value) => setState(() => _buttonsEnabled = value),
          ),
          Text(
            'Last tapped: $_lastTapped',
            style: GranPalTextStyles.caption.copyWith(
              color: GranPalColors.textSecondary,
            ),
          ),
          const SizedBox(height: GranPalSpacing.space16),
          for (final ActionButtonSize size in ActionButtonSize.values)
            for (final ActionButtonStyle style in ActionButtonStyle.values)
              Padding(
                padding: const EdgeInsets.only(bottom: GranPalSpacing.space16),
                child: GranPalActionButton(
                  label: '${_name(style)} · ${_name(size)}',
                  style: style,
                  size: size,
                  onPressed: _buttonsEnabled
                      ? () => setState(
                          () => _lastTapped = '${_name(style)} ${_name(size)}',
                        )
                      : null,
                ),
              ),
          const _SectionTitle('Text Field'),
          GranPalTextField(
            label: 'Medication name',
            hint: 'Enter medication name',
            controller: _nameController,
            errorText: _nameError,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_nameError != null) setState(() => _nameError = null);
            },
            onSubmitted: (_) => _checkName(),
          ),
          const SizedBox(height: GranPalSpacing.formFieldGap),
          GranPalActionButton(
            label: 'Check the name',
            style: ActionButtonStyle.secondary,
            onPressed: _checkName,
          ),
          const SizedBox(height: GranPalSpacing.space24),
          GranPalTextField(
            label: 'Prescribed dose',
            controller: _doseController,
          ),
          const SizedBox(height: GranPalSpacing.formFieldGap),
          const GranPalTextField(
            label: 'Medication name',
            errorText: 'Enter a medication name',
          ),
          const SizedBox(height: GranPalSpacing.formFieldGap),
          GranPalTextField(
            label: 'Medication name',
            controller: _disabledController,
            enabled: false,
          ),
          const _SectionTitle('Other themed parts'),
          Row(
            children: [
              Switch(
                value: _switchValue,
                onChanged: (value) => setState(() => _switchValue = value),
              ),
              const SizedBox(width: GranPalSpacing.space8),
              const Switch(value: true, onChanged: null),
              const SizedBox(width: GranPalSpacing.space8),
              const Switch(value: false, onChanged: null),
            ],
          ),
          const SizedBox(height: GranPalSpacing.space16),
          GranPalActionButton(
            label: 'Time picker · $time',
            style: ActionButtonStyle.tertiary,
            onPressed: _pickTime,
          ),
        ],
      ),
    );
  }

  static String _name(Enum value) =>
      value.name[0].toUpperCase() + value.name.substring(1);
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(
        top: GranPalSpacing.space32,
        bottom: GranPalSpacing.space16,
      ),
      child: Text(text, style: Theme.of(context).textTheme.headlineMedium),
    );
  }
}

class _ColourGrid extends StatelessWidget {
  const _ColourGrid();

  static const List<(String, Color)> _roles = [
    ('bg/screen', GranPalColors.bgScreen),
    ('bg/surface', GranPalColors.bgSurface),
    ('bg/warm', GranPalColors.bgWarm),
    ('bg/inverse', GranPalColors.bgInverse),
    ('text/primary', GranPalColors.textPrimary),
    ('text/secondary', GranPalColors.textSecondary),
    ('border/default', GranPalColors.borderDefault),
    ('border/subtle', GranPalColors.borderSubtle),
    ('action/primary', GranPalColors.actionPrimary),
    ('action/primary-pressed', GranPalColors.actionPrimaryPressed),
    ('state/selected', GranPalColors.stateSelected),
    ('state/pressed', GranPalColors.statePressed),
    ('status/ok-bg', GranPalColors.statusOkBg),
    ('status/warning', GranPalColors.statusWarning),
    ('status/warning-bg', GranPalColors.statusWarningBg),
    ('status/danger', GranPalColors.statusDanger),
    ('status/danger-bg', GranPalColors.statusDangerBg),
    ('status/neutral-bg', GranPalColors.statusNeutralBg),
    ('emergency-pressed', GranPalColors.emergencyPressed),
    ('disabled/bg', GranPalColors.disabledBg),
    ('brand/accent', GranPalColors.brandAccent),
    ('text/inverse-action', GranPalColors.textInverseAction),
  ];

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: GranPalSpacing.space8,
      runSpacing: GranPalSpacing.space8,
      children: [
        for (final (String name, Color color) in _roles)
          SizedBox(
            width: 112,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: const BorderRadius.all(
                      Radius.circular(GranPalRadii.radius12),
                    ),
                    border: Border.all(color: GranPalColors.borderSubtle),
                  ),
                ),
                const SizedBox(height: GranPalSpacing.space4),
                Text(
                  name,
                  style: GranPalTextStyles.caption.copyWith(
                    color: GranPalColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TextStyleList extends StatelessWidget {
  const _TextStyleList();

  static const List<(String, TextStyle)> _styles = [
    ('Display · Bold 36/44', GranPalTextStyles.display),
    ('Headline · Bold 28/36', GranPalTextStyles.headline),
    ('Title · Semi Bold 20/28', GranPalTextStyles.title),
    ('Body/Large · Regular 18/26', GranPalTextStyles.bodyLarge),
    ('Body/Default · Regular 16/24', GranPalTextStyles.bodyDefault),
    ('Label/Large · Semi Bold 20/28', GranPalTextStyles.labelLarge),
    ('Label/Default · Semi Bold 16/24', GranPalTextStyles.labelDefault),
    ('Label/Small · Semi Bold 14/20', GranPalTextStyles.labelSmall),
    ('Caption · Regular 14/20', GranPalTextStyles.caption),
    ('OVERLINE · SEMI BOLD 14/20', GranPalTextStyles.overline),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (String name, TextStyle style) in _styles)
          Padding(
            padding: const EdgeInsets.only(bottom: GranPalSpacing.space12),
            child: Text(
              name,
              style: style.copyWith(color: GranPalColors.textPrimary),
            ),
          ),
      ],
    );
  }
}
