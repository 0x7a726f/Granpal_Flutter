import 'package:material_ui/material_ui.dart';

import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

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
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  GranPalSpacing.screenMargin,
                  GranPalSpacing.space24,
                  GranPalSpacing.screenMargin,
                  0,
                ),
                children: const [
                  GranPalInfoCard(
                    title: 'Calling 112',
                    subtitle: 'Simulated call',
                    icon: Icons.call_outlined,
                    largeText: true,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                GranPalSpacing.screenMargin,
                GranPalSpacing.space16,
                GranPalSpacing.screenMargin,
                GranPalSpacing.space24,
              ),
              child: GranPalActionButton(
                label: 'End call',
                style: ActionButtonStyle.emergency,
                size: ActionButtonSize.large,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
