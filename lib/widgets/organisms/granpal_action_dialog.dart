import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';
import '../atoms/granpal_action_button.dart';
import '../molecules/granpal_listening_bar.dart';

/// A themed confirmation or choice dialog with full-width action buttons.
class GranPalActionDialog<T> extends StatelessWidget {
  const GranPalActionDialog({
    super.key,
    required this.title,
    required this.choices,
    this.message,
    this.content,
    this.elderSized = false,
  });

  final String title;
  final List<({String label, T value})> choices;
  final String? message;
  final Widget? content;
  final bool elderSized;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      elevation: 0,
      backgroundColor: Colors.transparent,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: GranPalColors.bgSurface,
          borderRadius: BorderRadius.circular(GranPalRadii.radius20),
          boxShadow: GranPalShadows.elevation2,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(GranPalSpacing.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: GranPalTextStyles.title),
              ),
              if (message case final body?) ...[
                const SizedBox(height: GranPalSpacing.space8),
                Text(
                  body,
                  style: elderSized
                      ? GranPalTextStyles.bodyLarge
                      : GranPalTextStyles.bodyDefault,
                ),
              ],
              if (content case final element?) ...[
                const SizedBox(height: GranPalSpacing.space12),
                element,
              ],
              const SizedBox(height: GranPalSpacing.space16),
              for (final (index, choice) in choices.indexed) ...[
                if (index > 0) const SizedBox(height: GranPalSpacing.space8),
                GranPalActionButton(
                  label: choice.label,
                  size: elderSized
                      ? ActionButtonSize.large
                      : ActionButtonSize.standard,
                  style: index == 0
                      ? ActionButtonStyle.primary
                      : ActionButtonStyle.secondary,
                  onPressed: () => Navigator.pop(context, choice.value),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The demonstration uses explicit choices in place of speech input.
class GranPalVoiceReplyDialog<T> extends StatelessWidget {
  const GranPalVoiceReplyDialog({super.key, required this.choices});

  final List<({String label, T value})> choices;

  @override
  Widget build(BuildContext context) {
    return GranPalActionDialog<T>(
      title: 'Voice reply demo',
      content: const GranPalListeningBar(
        label: 'Choose a response to simulate speech.',
      ),
      choices: choices,
      elderSized: true,
    );
  }
}
