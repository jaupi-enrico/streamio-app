import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/tv.dart';
import '../../../shared/widgets/async_states.dart';
import '../../../state/api_providers.dart';
import '../../../state/auth_providers.dart';
import '../../../state/server_config_provider.dart';

/// Display name / avatar, sign-out, and account deletion.
class ProfileTab extends ConsumerStatefulWidget {
  const ProfileTab({super.key});

  @override
  ConsumerState<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends ConsumerState<ProfileTab> {
  final _displayName = TextEditingController();
  final _avatarUrl = TextEditingController();
  bool _initialized = false;
  bool _saving = false;

  @override
  void dispose() {
    _displayName.dispose();
    _avatarUrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final ok = await runGuarded(
      context,
      () => ref.read(accountApiProvider).updateProfile(
            displayName: _displayName.text.trim(),
            avatarUrl: _avatarUrl.text.trim(),
          ),
      successMessage: 'Profile saved',
    );
    if (ok) await ref.read(authProvider.notifier).refresh();
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _approveTv() async {
    final code = await showDialog<String>(
      context: context,
      builder: (context) => const _TvCodeDialog(),
    );
    if (code == null || code.isEmpty || !mounted) return;
    await runGuarded(
      context,
      () => ref.read(authApiProvider).claimDeviceLogin(code),
      successMessage: 'Your TV is signed in.',
    );
  }

  Future<void> _resendVerification(String email) => runGuarded(
        context,
        () => ref.read(authApiProvider).resendVerification(email),
        successMessage: 'If that account needs verifying, a new link was sent.',
      );

  Future<void> _signOut() async {
    await ref.read(authProvider.notifier).logout();
    if (mounted) context.go('/');
  }

  Future<void> _deleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'Your watchlist, favorites, ratings, history and social connections '
          'are deleted from this server. This can\'t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final ok = await runGuarded(
      context,
      () => ref.read(accountApiProvider).deleteAccount(),
      successMessage: 'Account deleted',
    );
    if (ok) {
      await ref.read(authProvider.notifier).logout();
      if (mounted) context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final serverUrl = ref.watch(currentServerUrlProvider);

    // Seed the fields once from the loaded user, then leave them to the user.
    if (!_initialized && user != null) {
      _displayName.text = user.displayName ?? '';
      _avatarUrl.text = user.avatarUrl ?? '';
      _initialized = true;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (user != null && !user.emailVerified)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.mark_email_unread_outlined),
            title: const Text('Email not verified'),
            subtitle: Text(user.email),
            trailing: TextButton(
              onPressed: () => _resendVerification(user.email),
              child: const Text('Resend link'),
            ),
          ),
        TextField(
          controller: _displayName,
          decoration: const InputDecoration(
            labelText: 'Display name',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _avatarUrl,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: const InputDecoration(
            labelText: 'Avatar URL',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save profile'),
        ),
        const Divider(height: 40),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.dns_outlined),
          title: const Text('Server'),
          subtitle: Text(serverUrl ?? 'Not configured'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/server'),
        ),
        // Approving is the phone's half; a TV is the one showing the code.
        if (!isTv(context))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.tv),
            title: const Text('Sign in a TV'),
            subtitle: const Text('Enter the code your TV is showing'),
            onTap: _approveTv,
          ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.logout),
          title: const Text('Sign out'),
          onTap: _signOut,
        ),
        const Divider(height: 40),
        Text('Danger zone',
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(color: Theme.of(context).colorScheme.error)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _deleteAccount,
          icon: const Icon(Icons.delete_forever_outlined),
          label: const Text('Delete account'),
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
        ),
        const SizedBox(height: 32),
      ],
    );
  }
}

class _TvCodeDialog extends StatefulWidget {
  const _TvCodeDialog();

  @override
  State<_TvCodeDialog> createState() => _TvCodeDialogState();
}

class _TvCodeDialogState extends State<_TvCodeDialog> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() => Navigator.of(context).pop(_code.text.trim());

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Sign in a TV'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Only enter a code from a TV in front of you: that device '
              'gets full access to your account.'),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            autofocus: true,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            onSubmitted: (_) => _submit(),
            decoration: const InputDecoration(
              hintText: 'ABCD-EFGH',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Sign in the TV')),
      ],
    );
  }
}
