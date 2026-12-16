import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/models/app_role.dart';
import '../../services/text_to_speech.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_role_card.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

/// S0 role selection (Figma 182:6674, reading state 182:6998): one Role Card
/// per role and an on-demand **Read this screen aloud** button backed by
/// Android text-to-speech.
class RoleSelectionScreen extends StatefulWidget {
  const RoleSelectionScreen({super.key, required this.onRoleSelected});

  /// Spoken overview read aloud when the user taps **Read this screen aloud**.
  static const String spokenPrompt =
      'Welcome! Who will use GranPal on this phone? '
      'Tap I want help and reminders for large buttons, SOS, fall checks '
      'and medication reminders. '
      'Or tap I look after a loved one to see their location, manage '
      'medication and receive alerts.';

  final ValueChanged<AppRole> onRoleSelected;

  @override
  State<RoleSelectionScreen> createState() => _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends State<RoleSelectionScreen> {
  bool _isReading = false;
  bool _startingRead = false;

  @override
  void dispose() {
    _startingRead = false;
    unawaited(TextToSpeech.stop(owner: this));
    super.dispose();
  }

  Future<void> _toggleReadAloud() async {
    if (_isReading || _startingRead) {
      _startingRead = false;
      if (_isReading) setState(() => _isReading = false);
      unawaited(TextToSpeech.stop(owner: this));
      return;
    }

    _startingRead = true;
    var finished = false;
    final started = await TextToSpeech.speak(
      RoleSelectionScreen.spokenPrompt,
      owner: this,
      onComplete: () {
        finished = true;
        _onReadingComplete();
      },
    );
    final stillStarting = _startingRead;
    _startingRead = false;
    if (!mounted || !stillStarting) {
      if (started && !finished) unawaited(TextToSpeech.stop(owner: this));
      return;
    }
    if (started && !finished) {
      setState(() => _isReading = true);
    }
  }

  void _onReadingComplete() {
    if (!mounted || !_isReading) return;
    setState(() => _isReading = false);
  }

  void _selectRole(AppRole role) {
    if (_isReading || _startingRead) {
      _startingRead = false;
      _isReading = false;
      unawaited(TextToSpeech.stop(owner: this));
    }
    widget.onRoleSelected(role);
  }

  @override
  Widget build(BuildContext context) {
    final muted = GranPalTextStyles.bodyDefault.copyWith(
      color: GranPalColors.textSecondary,
    );
    return Scaffold(
      appBar: const GranPalTopAppBar(title: 'GranPal'),
      body: SafeArea(
        top: false,
        child: GranPalActionsLayout(
          content: [
            Semantics(
              header: true,
              liveRegion: true,
              child: Text(
                // Figma 182:7003 uses the ellipsis character while reading.
                _isReading ? 'Reading aloud…' : 'Welcome!',
                style: GranPalTextStyles.headline,
              ),
            ),
            const SizedBox(height: GranPalSpacing.space8),
            Text(
              'Who will use GranPal on this phone?',
              style: GranPalTextStyles.bodyLarge.copyWith(
                color: GranPalColors.textSecondary,
              ),
            ),
            const SizedBox(height: GranPalSpacing.space24),
            GranPalRoleCard(
              icon: Icons.person_outline,
              title: AppRole.elder.label,
              description:
                  'Large buttons, SOS, fall checks and medication reminders.',
              onTap: () => _selectRole(AppRole.elder),
            ),
            const SizedBox(height: GranPalSpacing.space16),
            GranPalRoleCard(
              icon: Icons.people_outline,
              title: AppRole.caregiver.label,
              description:
                  'See their location, manage medication and receive alerts.',
              onTap: () => _selectRole(AppRole.caregiver),
            ),
          ],
          actions: [
            Text('Tap one option.', textAlign: TextAlign.center, style: muted),
            GranPalActionButton(
              label: 'Read this screen aloud',
              icon: Icons.volume_up_outlined,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: _toggleReadAloud,
            ),
          ],
        ),
      ),
    );
  }
}
