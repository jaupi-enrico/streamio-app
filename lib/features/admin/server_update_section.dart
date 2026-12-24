import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';
import 'section_header.dart';

final serverUpdateProvider =
    FutureProvider.autoDispose<ServerUpdateStatus>((ref) async {
  return ref.watch(settingsApiProvider).updateStatus();
});

final updateHistoryProvider =
    FutureProvider.autoDispose<List<ServerUpdateRun>>((ref) async {
  return ref.watch(settingsApiProvider).updateHistory();
});

/// The server updating itself: check, install, cancel and what happened.
class ServerUpdateSection extends ConsumerStatefulWidget {
  const ServerUpdateSection({super.key});

  @override
  ConsumerState<ServerUpdateSection> createState() =>
      _ServerUpdateSectionState();
}

class _ServerUpdateSectionState extends ConsumerState<ServerUpdateSection> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String message) async {
    setState(() => _busy = true);
    await runGuarded(context, action, successMessage: message);
    if (!mounted) return;
    ref
      ..invalidate(serverUpdateProvider)
      ..invalidate(updateHistoryProvider);
    setState(() => _busy = false);
  }

  Future<void> _install(ServerUpdateStatus status) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Install the update?'),
        content: Text(
          'The server goes from ${status.currentVersion} to '
          '${status.latestVersion}. It restarts while installing, so anyone '
          'watching is interrupted.',
        ),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Install'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(ref.read(settingsApiProvider).applyUpdate, 'Update requested');
  }

  Future<void> _settings(ServerUpdateStatus status) async {
    final result = await showDialog<_UpdateDraft>(
      context: context,
      builder: (context) => _UpdateSettingsDialog(status: status),
    );
    if (result == null || !mounted) return;
    await _run(
      () => ref.read(settingsApiProvider).setUpdateSettings(
            enabled: result.enabled,
            autoApply: result.autoApply,
            repo: result.repo,
          ),
      'Update settings saved',
    );
  }

  static String _describe(ServerUpdateStatus s) {
    if (!s.enabled) {
      return 'Running ${s.currentVersion}. Update checks are off.';
    }
    if (s.checkError != null) {
      return 'Running ${s.currentVersion}. Check failed: ${s.checkError}';
    }
    if (s.pending) {
      return 'Waiting to install ${s.latestVersion ?? 'the update'}'
          '${s.requestedBy == null ? '' : ', requested by ${s.requestedBy}'}.';
    }
    if (s.updateAvailable) {
      return '${s.latestVersion} is available (running ${s.currentVersion}).';
    }
    return 'Up to date on ${s.currentVersion}.';
  }

  @override
  Widget build(BuildContext context) {
    final status = ref.watch(serverUpdateProvider);
    final history = ref.watch(updateHistoryProvider).value ?? const [];
    final api = ref.read(settingsApiProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSectionHeader(
          'Server updates',
          trailing: status.hasValue
              ? IconButton(
                  icon: const Icon(Icons.tune),
                  tooltip: 'Update settings',
                  onPressed: _busy ? null : () => _settings(status.value!),
                )
              : null,
        ),
        status.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => ListTile(
            title: Text(ErrorState.messageFor(error)),
            onTap: () => ref.invalidate(serverUpdateProvider),
          ),
          data: (s) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ListTile(title: Text(_describe(s))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: _busy || !s.enabled
                          ? null
                          : () => _run(api.checkForUpdate, 'Checked'),
                      child: const Text('Check now'),
                    ),
                    if (s.enabled && s.updateAvailable && !s.pending)
                      FilledButton(
                        onPressed: _busy ? null : () => _install(s),
                        child: const Text('Install update'),
                      ),
                    if (s.pending)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _run(api.cancelUpdate, 'Update cancelled'),
                        child: const Text('Cancel pending update'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (history.isNotEmpty)
          ExpansionTile(
            title: const Text('Recent updates'),
            children: [
              for (final run in history)
                ListTile(
                  dense: true,
                  leading: Icon(switch (run.status) {
                    'ok' => Icons.check_circle_outline,
                    'error' => Icons.error_outline,
                    _ => Icons.hourglass_empty,
                  }),
                  title: Text('${run.from} → ${run.to}'),
                  subtitle: Text([
                    if (run.trigger != null) run.trigger!,
                    if (run.requestedBy != null) 'by ${run.requestedBy}',
                    if (run.startedAt != null)
                      MaterialLocalizations.of(context)
                          .formatShortDate(run.startedAt!.toLocal()),
                    if (run.error != null) run.error!,
                  ].join(' · ')),
                  // Focusable, so a remote can scroll through the list.
                  onTap: () {},
                ),
            ],
          ),
      ],
    );
  }
}

typedef _UpdateDraft = ({bool enabled, bool autoApply, String repo});

class _UpdateSettingsDialog extends StatefulWidget {
  const _UpdateSettingsDialog({required this.status});

  final ServerUpdateStatus status;

  @override
  State<_UpdateSettingsDialog> createState() => _UpdateSettingsDialogState();
}

class _UpdateSettingsDialogState extends State<_UpdateSettingsDialog> {
  late bool _enabled = widget.status.enabled;
  late bool _autoApply = widget.status.autoApply;
  late final _repo = TextEditingController(text: widget.status.repo);

  @override
  void dispose() {
    _repo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Update settings'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              title: const Text('Check for updates'),
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            SwitchListTile(
              title: const Text('Install automatically'),
              value: _autoApply,
              onChanged: (v) => setState(() => _autoApply = v),
            ),
            TextField(
              controller: _repo,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Repository',
                hintText: 'owner/name',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop((
            enabled: _enabled,
            autoApply: _autoApply,
            repo: _repo.text.trim(),
          )),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
