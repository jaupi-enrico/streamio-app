import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';
import '../../state/auth_providers.dart';
import 'auth_scaffold.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.redirectTo});

  final String? redirectTo;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _displayName = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _busy = false;
  bool _obscure = true;
  String? _error;

  final _invite = TextEditingController();

  /// `open`, `invite` or `closed` — only shapes the form; the server enforces.
  String _mode = 'open';

  @override
  void initState() {
    super.initState();
    ref.read(authApiProvider).registrationMode().then((mode) {
      if (mounted) setState(() => _mode = mode);
    });
  }

  @override
  void dispose() {
    _invite.dispose();
    _displayName.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref.read(authProvider.notifier).register(
            _email.text.trim(),
            _password.text,
            displayName: _displayName.text.trim(),
            inviteCode: _invite.text.trim(),
          );
      if (!mounted) return;
      showToast(context, 'Account created. Check your email to verify it.');
      final target = widget.redirectTo;
      context.go(target != null && target.isNotEmpty ? target : '/');
    } catch (err) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = ErrorState.messageFor(err);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'Create an account',
      subtitle: _mode == 'closed'
          ? 'This server isn\'t taking new accounts.'
          : 'Your watchlist, ratings and history follow you across devices.',
      error: _error,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _displayName,
              enabled: !_busy,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Display name (optional)',
                prefixIcon: Icon(Icons.badge_outlined),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              enabled: !_busy,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.alternate_email),
                border: OutlineInputBorder(),
              ),
              validator: (value) =>
                  (value == null || !value.contains('@')) ? 'Enter your email.' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _password,
              enabled: !_busy,
              obscureText: _obscure,
              onFieldSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Password',
                helperText: 'At least 8 characters.',
                prefixIcon: const Icon(Icons.lock_outline),
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              // Matches the backend's own minimum (auth.router.ts) so the
              // round-trip isn't wasted on a rejection we can predict.
              validator: (value) => (value == null || value.length < 8)
                  ? 'Use at least 8 characters.'
                  : null,
            ),
            if (_mode == 'invite') ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _invite,
                enabled: !_busy,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Invite code',
                  prefixIcon: Icon(Icons.vpn_key_outlined),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => (value == null || value.trim().isEmpty)
                    ? 'This server is invite-only.'
                    : null,
              ),
              // A first Google/Discord sign-in creates an account too, so it
              // has to take the code along.
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        final code = _invite.text.trim();
                        context.go(Uri(path: '/login', queryParameters: {
                          if (code.isNotEmpty) 'invite': code,
                          if (widget.redirectTo != null)
                            'redirect': widget.redirectTo!,
                        }).toString());
                      },
                child: const Text('Use Google or Discord with this code'),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy || _mode == 'closed' ? null : _submit,
              style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16)),
              child: _busy
                  ? const SizedBox(
                      width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Create account'),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('Already have an account?'),
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => context.canPop() ? context.pop() : context.go('/login'),
                  child: const Text('Sign in'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
