import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';
import '../../state/server_config_provider.dart';
import 'section_header.dart';

final signupsProvider = FutureProvider.autoDispose<
    ({String mode, List<Invite> invites})>((ref) async {
  final api = ref.watch(settingsApiProvider);
  return (mode: await api.registrationMode(), invites: await api.invites());
});

/// Who may create an account here, and the codes that let people in when it
/// is invite-only.
class SignupsSection extends ConsumerWidget {
  const SignupsSection({super.key});

  static const _modes = {
    'open': 'Anyone',
    'invite': 'Invite only',
    'closed': 'Nobody',
  };

  /// The web page's link: it opens the sign-up form with the code filled in.
  Future<void> _copyLink(
      BuildContext context, WidgetRef ref, String code) async {
    final base = ref.read(currentServerUrlProvider) ?? '';
    final link = '$base/login?invite=${Uri.encodeComponent(code)}';
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) showToast(context, 'Invite link copied.');
  }

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    var uses = '1';
    var days = '7';
    var note = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New invite'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: uses,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Uses'),
                onChanged: (v) => uses = v,
              ),
              TextFormField(
                initialValue: days,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Days until it expires',
                    helperText: 'Empty for no expiry'),
                onChanged: (v) => days = v,
              ),
              TextFormField(
                decoration: const InputDecoration(labelText: 'Note'),
                maxLength: 120,
                onChanged: (v) => note = v,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    Invite? made;
    final ok = await runGuarded(context, () async {
      made = await ref.read(settingsApiProvider).createInvite(
            maxUses: int.tryParse(uses.trim()) ?? 1,
            expiresInDays: int.tryParse(days.trim()),
            note: note.trim(),
          );
    });
    if (!ok || !context.mounted) return;
    ref.invalidate(signupsProvider);
    await _copyLink(context, ref, made!.code);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(signupsProvider);

    Future<void> run(Future<void> Function() action) async {
      if (await runGuarded(context, action)) ref.invalidate(signupsProvider);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSectionHeader(
          'Sign-ups',
          subtitle: 'Existing accounts are never affected.',
          trailing: IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'New invite',
            onPressed: () => _create(context, ref),
          ),
        ),
        data.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          // An older server has no sign-up settings at all.
          error: (error, _) => ListTile(
            title: Text(ErrorState.messageFor(error)),
            onTap: () => ref.invalidate(signupsProvider),
          ),
          data: (data) => Column(
            children: [
              ListTile(
                title: const Text('Who can sign up'),
                trailing: DropdownButton<String>(
                  value: _modes.containsKey(data.mode) ? data.mode : 'open',
                  items: [
                    for (final mode in _modes.entries)
                      DropdownMenuItem(
                          value: mode.key, child: Text(mode.value)),
                  ],
                  onChanged: (mode) {
                    if (mode == null) return;
                    run(() => ref
                        .read(settingsApiProvider)
                        .setRegistrationMode(mode));
                  },
                ),
              ),
              for (final invite in data.invites)
                ListTile(
                  title: Text(invite.code),
                  subtitle: Text([
                    invite.status,
                    '${invite.uses}/${invite.maxUses} used',
                    if (invite.expiresAt != null)
                      'expires ${MaterialLocalizations.of(context).formatShortDate(invite.expiresAt!)}',
                    if (invite.note != null) invite.note!,
                  ].join(' · ')),
                  onTap: invite.status == 'active'
                      ? () => _copyLink(context, ref, invite.code)
                      : null,
                  trailing: invite.status == 'active'
                      ? IconButton(
                          icon: const Icon(Icons.block),
                          tooltip: 'Revoke',
                          onPressed: () => run(() => ref
                              .read(settingsApiProvider)
                              .revokeInvite(invite.id)),
                        )
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
