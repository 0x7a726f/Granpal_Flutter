import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_info_card.dart';
import '../../widgets/molecules/granpal_text_field.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';
import '../../widgets/templates/granpal_actions_layout.dart';

Future<void> openCaregiverInvitation(
  BuildContext context,
  GranPalRepository repository, {
  required bool forOlderAdult,
}) async {
  final link = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => _InvitationForm(
        title: forOlderAdult ? 'Add a person' : 'Invite caregiver',
        intro: forOlderAdult
            ? 'Connect another older adult you look after.'
            : 'Invite someone to help care for ${repository.activeElder.name}.',
        relationshipLabel: forOlderAdult
            ? 'Their relationship to you'
            : 'Relationship to ${repository.activeElder.name}',
        shareText: forOlderAdult
            ? 'Create an invitation and open it on their phone to connect '
                  'them to you.'
            : 'Create an invitation to share with the person you want to add.',
        nameHint: forOlderAdult
            ? GranPalDemoConstants.addPersonNameHint
            : GranPalDemoConstants.inviteCaregiverNameHint,
        relationshipHint: forOlderAdult
            ? GranPalDemoConstants.addPersonRelationshipHint
            : GranPalDemoConstants.inviteCaregiverRelationshipHint,
        onCreate: (name, relationship) async {
          if (forOlderAdult) {
            final person = await repository.inviteOlderAdult(
              name: name,
              relationship: relationship,
            );
            return person.invitationLink!;
          }
          final caregiver = await repository.inviteCaregiver(
            name: name,
            relationship: relationship,
          );
          return caregiver.invitationLink!;
        },
      ),
    ),
  );
  if (!context.mounted || link == null) return;

  try {
    await Clipboard.setData(ClipboardData(text: link));
  } on PlatformException {
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invitation link'),
        content: SelectableText(link),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    return;
  }
  if (!context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    const SnackBar(
      padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      margin: EdgeInsets.fromLTRB(
        GranPalSpacing.screenMargin,
        0,
        GranPalSpacing.screenMargin,
        GranPalSpacing.space8,
      ),
      content: Row(
        children: [
          Icon(Icons.check_circle_outline, color: GranPalColors.textInverse),
          SizedBox(width: GranPalSpacing.space12),
          Expanded(
            child: Text(GranPalDemoConstants.invitationLinkCopiedMessage),
          ),
        ],
      ),
    ),
  );
}

class _InvitationForm extends StatefulWidget {
  const _InvitationForm({
    required this.title,
    required this.intro,
    required this.relationshipLabel,
    required this.shareText,
    required this.nameHint,
    required this.relationshipHint,
    required this.onCreate,
  });

  final String title;
  final String intro;
  final String relationshipLabel;

  /// Body of the "Share an invitation" Info Card.
  final String shareText;
  final String nameHint;
  final String relationshipHint;
  final Future<String> Function(String, String) onCreate;

  @override
  State<_InvitationForm> createState() => _InvitationFormState();
}

class _InvitationFormState extends State<_InvitationForm> {
  final _name = TextEditingController();
  final _relationship = TextEditingController();
  bool _isSaving = false;
  bool _missingName = false;
  bool _missingRelationship = false;
  String? _saveError;

  @override
  void dispose() {
    _name.dispose();
    _relationship.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving || ModalRoute.isCurrentOf(context) != true) return;
    final name = _name.text.trim();
    final relationship = _relationship.text.trim();
    setState(() {
      _missingName = name.isEmpty;
      _missingRelationship = relationship.isEmpty;
      _isSaving = !_missingName && !_missingRelationship;
      _saveError = null;
    });
    if (!_isSaving) return;
    FocusScope.of(context).unfocus();

    try {
      final link = await widget.onCreate(name, relationship);
      if (mounted) Navigator.of(context).pop(link);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _saveError = 'Could not create the invitation. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_isSaving,
    child: Scaffold(
      appBar: GranPalTopAppBar.subpage(title: widget.title),
      body: SafeArea(
        top: false,
        child: AbsorbPointer(
          absorbing: _isSaving,
          // C1b / C7a: heading, intro, two fields, the "Share an invitation"
          // card, and Create invitation fixed at the bottom.
          child: GranPalActionsLayout(
            contentGap: GranPalSpacing.space16,
            content: [
              Text(widget.title, style: GranPalTextStyles.headline),
              Text(
                widget.intro,
                style: GranPalTextStyles.bodyDefault.copyWith(
                  color: GranPalColors.textSecondary,
                ),
              ),
              GranPalTextField(
                label: 'Name',
                hint: widget.nameHint,
                controller: _name,
                textInputAction: TextInputAction.next,
                errorText: _missingName ? 'Enter a name' : null,
                onChanged: (value) {
                  if (_missingName && value.trim().isNotEmpty) {
                    setState(() => _missingName = false);
                  }
                },
              ),
              GranPalTextField(
                label: widget.relationshipLabel,
                hint: widget.relationshipHint,
                controller: _relationship,
                textInputAction: TextInputAction.done,
                errorText: _missingRelationship ? 'Enter a relationship' : null,
                onChanged: (value) {
                  if (_missingRelationship && value.trim().isNotEmpty) {
                    setState(() => _missingRelationship = false);
                  }
                },
              ),
              GranPalInfoCard(
                title: 'Share an invitation',
                subtitle: widget.shareText,
                icon: Icons.person_add_outlined,
              ),
              if (_saveError case final error?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error,
                    style: GranPalTextStyles.bodyDefault.copyWith(
                      color: GranPalColors.statusDanger,
                    ),
                  ),
                ),
            ],
            actions: [
              GranPalActionButton(
                label: 'Create invitation',
                onPressed: _isSaving ? null : _submit,
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// C7 Connected people (Figma 243:1131): the older adult in a green card,
/// then one card per caregiver, and Invite caregiver fixed at the bottom.
class ConnectedPeopleScreen extends StatelessWidget {
  const ConnectedPeopleScreen({super.key, required this.repository});

  final GranPalRepository repository;

  @override
  Widget build(BuildContext context) {
    const appBar = GranPalTopAppBar.subpage(title: 'Connected people');
    // Match GranPalActionsLayout's threshold (measure 16 dp body text for
    // Android 14+ nonlinear font scaling).
    const bodyText = 16.0;
    final scale = MediaQuery.textScalerOf(context).scale(bodyText) / bodyText;
    // Use viewPaddingOf so transient keyboard dismissal insets while popping
    // C7a do not briefly flip pinButton on short viewports.
    final padding = MediaQuery.viewPaddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final bodyHeight =
            constraints.maxHeight -
            padding.top -
            padding.bottom -
            appBar.preferredSize.height;
        final pinButton =
            scale <= GranPalActionsLayout.fixedActionsMaxScale &&
            bodyHeight >= GranPalActionsLayout.fixedActionsMinHeight;
        final inviteButton = GranPalActionButton(
          label: 'Invite caregiver',
          onPressed: () => openCaregiverInvitation(
            context,
            repository,
            forOlderAdult: false,
          ),
        );
        return Scaffold(
          appBar: appBar,
          // At normal scale, keep the button in the bottom bar so the C7b
          // snackbar appears just above it. With larger text or short screens,
          // let it scroll with the page instead so it never eats half the view.
          bottomNavigationBar: pinButton
              ? SafeArea(
                  top: false,
                  minimum: const EdgeInsets.fromLTRB(
                    GranPalSpacing.screenMargin,
                    GranPalSpacing.space16,
                    GranPalSpacing.screenMargin,
                    GranPalSpacing.space24,
                  ),
                  child: inviteButton,
                )
              : null,
          body: SafeArea(
            top: false,
            child: ListenableBuilder(
              listenable: repository,
              builder: (context, _) {
                final elder = repository.activeElder;
                final caregivers = repository.activeElderCaregivers;
                final hasCaregivers = caregivers.any(
                  (c) => !c.isPendingInvitation,
                );
                final content = [
                  const Text(
                    'Connected people',
                    style: GranPalTextStyles.headline,
                  ),
                  Text(
                    'People connected to ${elder.name}.',
                    style: GranPalTextStyles.bodyDefault.copyWith(
                      color: GranPalColors.textSecondary,
                    ),
                  ),
                  GranPalInfoCard(
                    title: elder.name,
                    subtitle: hasCaregivers
                        ? 'Sharing care with ${repository.activeCaregiversSummary}'
                        : 'No caregivers yet',
                    icon: Icons.person_outline,
                    tone: InfoCardTone.success,
                  ),
                  for (final caregiver in caregivers)
                    GranPalInfoCard(
                      title: caregiver.displayName,
                      subtitle: caregiver.isPendingInvitation
                          ? '${caregiver.relationship} · Invitation pending'
                          : caregiver.subtitle,
                      icon: Icons.person_outline,
                    ),
                ];
                if (!pinButton) {
                  return GranPalActionsLayout(
                    fixActions: false,
                    contentGap: GranPalSpacing.space16,
                    content: content,
                    actions: [inviteButton],
                  );
                }
                return ListView(
                  physics: const ScrollPhysics(),
                  padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
                  children: [
                    for (final (index, item) in content.indexed) ...[
                      if (index > 0)
                        const SizedBox(height: GranPalSpacing.space16),
                      item,
                    ],
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}
