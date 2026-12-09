import 'package:material_ui/material_ui.dart';

import '../../data/models/app_role.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

/// S0 role choices for the first-run flow.
class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key, required this.onRoleSelected});

  final ValueChanged<AppRole> onRoleSelected;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const GranPalTopAppBar(title: 'GranPal'),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
          children: [
            Text(
              'Choose your role',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: GranPalSpacing.space24),
            GranPalActionButton(
              label: AppRole.elder.label,
              icon: Icons.person_outline,
              size: ActionButtonSize.large,
              onPressed: () => onRoleSelected(AppRole.elder),
            ),
            const SizedBox(height: GranPalSpacing.space16),
            GranPalActionButton(
              label: AppRole.caregiver.label,
              icon: Icons.people_outline,
              style: ActionButtonStyle.secondary,
              size: ActionButtonSize.large,
              onPressed: () => onRoleSelected(AppRole.caregiver),
            ),
          ],
        ),
      ),
    );
  }
}
