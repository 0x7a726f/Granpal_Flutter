import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

/// Call 112 simulation (Figma 182:7138). The plan simulates the 112 call, so
/// no call is placed. **End call** and Back return to E5.
class Call112SimulationScreen extends StatelessWidget {
  const Call112SimulationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const GranPalTopAppBar.subpage(title: 'Call simulation'),
      body: SafeArea(
        top: false,
        child: GranPalActionsLayout(
          content: const [
            GranPalInfoCard(
              title: 'Calling 112',
              subtitle: 'Simulated call',
              icon: Icons.call_outlined,
              largeText: true,
            ),
          ],
          actions: [
            GranPalActionButton(
              label: 'End call',
              style: ActionButtonStyle.emergency,
              size: ActionButtonSize.large,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}
