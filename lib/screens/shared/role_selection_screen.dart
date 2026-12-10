import 'package:material_ui/material_ui.dart';

import '../../data/models/app_role.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_role_card.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

/// S0 role selection (Figma 182:6674): one Role Card per role.
/// **Read this screen aloud** gets its speech in Stage 10 (text-to-speech),
/// so it is shown disabled until then, like Voice assistant on E1.
class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key, required this.onRoleSelected});

  final ValueChanged<AppRole> onRoleSelected;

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
              child: const Text('Welcome!', style: GranPalTextStyles.headline),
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
              onTap: () => onRoleSelected(AppRole.elder),
            ),
            const SizedBox(height: GranPalSpacing.space16),
            GranPalRoleCard(
              icon: Icons.people_outline,
              title: AppRole.caregiver.label,
              description:
                  'See their location, manage medication and receive alerts.',
              onTap: () => onRoleSelected(AppRole.caregiver),
            ),
          ],
          actions: [
            Text('Tap one option.', textAlign: TextAlign.center, style: muted),
            const GranPalActionButton(
              label: 'Read this screen aloud',
              icon: Icons.volume_up_outlined,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: null,
            ),
          ],
        ),
      ),
    );
  }
}
