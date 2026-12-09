import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/data.dart';
import '../../theme/theme.dart';
import '../../widgets/atoms/granpal_action_button.dart';
import '../../widgets/molecules/granpal_text_field.dart';
import '../../widgets/organisms/granpal_top_app_bar.dart';

Future<void> openCaregiverInvitation(
  BuildContext context,
  GranPalRepository repository, {
  required bool forOlderAdult,
}) async {
  final link = await Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (_) => _InvitationForm(
        title: forOlderAdult ? 'Add a person' : 'Invite caregiver',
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
    required this.nameHint,
    required this.relationshipHint,
    required this.onCreate,
  });

  final String title;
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
          child: ListView(
            padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
            children: [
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
              const SizedBox(height: GranPalSpacing.formFieldGap),
              GranPalTextField(
                label: 'Relationship',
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
              const SizedBox(height: GranPalSpacing.space24),
              GranPalActionButton(
                label: 'Create invitation',
                onPressed: _isSaving ? null : _submit,
              ),
              if (_saveError case final error?) ...[
                const SizedBox(height: GranPalSpacing.space8),
                Semantics(liveRegion: true, child: Text(error)),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class ConnectedPeopleScreen extends StatelessWidget {
  const ConnectedPeopleScreen({super.key, required this.repository});

  final GranPalRepository repository;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const GranPalTopAppBar.subpage(title: 'Connected people'),
    bottomNavigationBar: SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(
        GranPalSpacing.screenMargin,
        GranPalSpacing.space16,
        GranPalSpacing.screenMargin,
        GranPalSpacing.space24,
      ),
      child: GranPalActionButton(
        label: 'Invite caregiver',
        style: ActionButtonStyle.secondary,
        onPressed: () =>
            openCaregiverInvitation(context, repository, forOlderAdult: false),
      ),
    ),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(
        listenable: repository,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(GranPalSpacing.screenMargin),
          children: [
            Text(
              repository.activeElder.name,
              style: GranPalTextStyles.headline,
            ),
            const SizedBox(height: GranPalSpacing.space16),
            for (final caregiver in repository.activeElderCaregivers)
              ListTile(
                leading: CircleAvatar(child: Text(caregiver.initial)),
                title: Text(caregiver.displayName),
                subtitle: Text(
                  caregiver.isPendingInvitation
                      ? '${caregiver.relationship} · Invitation pending'
                      : caregiver.subtitle,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
