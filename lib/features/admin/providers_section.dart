import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';
import '../../state/core_providers.dart';
import 'backup_issues_screen.dart';
import 'section_header.dart';

final adminProvidersProvider =
    FutureProvider.autoDispose<List<AdminProvider>>((ref) async {
  return ref.watch(settingsApiProvider).adminProviders();
});

final backupStatusProvider = FutureProvider.autoDispose
    .family<BackupStatus, String>((ref, slug) async {
  final status = await ref.watch(settingsApiProvider).backupStatus(slug);
  if (status.capturing) {
    final timer = Timer(const Duration(seconds: 2), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return status;
});

/// Switching sources off, and naming the backup that stands in for one.
class ProvidersAdminSection extends ConsumerWidget {
  const ProvidersAdminSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final providers = ref.watch(adminProvidersProvider);

    Future<void> run(Future<void> Function() action) async {
      if (await runGuarded(context, action)) {
        ref
          ..invalidate(adminProvidersProvider)
          ..invalidate(backupStatusProvider)
          ..invalidate(providerCatalogProvider);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminSectionHeader(
          'Sources',
          subtitle:
              'While a source is off, anything saved under it is found by name '
              'on its backup and played from there. Nothing is rewritten.',
        ),
        providers.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) => ListTile(
            title: Text(ErrorState.messageFor(error)),
            onTap: () => ref.invalidate(adminProvidersProvider),
          ),
          data: (list) => Column(
            children: [
              for (final provider in list)
                ExpansionTile(
                  title: Text(provider.label),
                  subtitle: Text([
                    provider.disabled ? 'Off' : 'On',
                    if (provider.backup != null) 'backup: ${provider.backup}',
                  ].join(' · ')),
                  children: [
                    SwitchListTile(
                      title: const Text('Enabled'),
                      value: !provider.disabled,
                      onChanged: (on) => run(() => ref
                          .read(settingsApiProvider)
                          .setProviderDisabled(provider.name, !on)),
                    ),
                    _BackupControls(
                        provider: provider, candidates: list, run: run),
                    ListTile(
                      leading: const Icon(Icons.cached),
                      title: const Text('Clear cache'),
                      subtitle: const Text(
                          'Fetch this source\'s listings afresh.'),
                      onTap: () async {
                        var deleted = 0;
                        final ok = await runGuarded(
                          context,
                          () async => deleted = await ref
                              .read(settingsApiProvider)
                              .clearProviderCache(provider.name),
                        );
                        if (ok && context.mounted) {
                          showToast(context,
                              'Cache cleared ($deleted entries removed)');
                        }
                      },
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BackupControls extends ConsumerWidget {
  const _BackupControls({
    required this.provider,
    required this.candidates,
    required this.run,
  });

  final AdminProvider provider;
  final List<AdminProvider> candidates;
  final Future<void> Function(Future<void> Function()) run;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The server refuses a backup with a different 18+ classification.
    final options = candidates.where((c) =>
        c.name != provider.name &&
        c.adult == provider.adult &&
        (!c.disabled || c.name == provider.backup));
    final status = provider.backup == null
        ? null
        : ref.watch(backupStatusProvider(provider.name)).value;

    return Column(
      children: [
        ListTile(
          title: const Text('Backup source'),
          trailing: DropdownButton<String>(
            value: options.any((c) => c.name == provider.backup)
                ? provider.backup
                : '',
            items: [
              const DropdownMenuItem(value: '', child: Text('None')),
              for (final c in options)
                DropdownMenuItem(value: c.name, child: Text(c.label)),
            ],
            onChanged: (value) => run(() => ref
                .read(settingsApiProvider)
                .setBackup(
                    provider.name, value == null || value.isEmpty ? null : value)),
          ),
        ),
        if (status != null) ...[
          ListTile(
            title: Text('${status.matched} matched · '
                '${status.unmatched} not found · ${status.weak} doubtful'),
            subtitle: Text(status.capturing
                ? 'Capturing names…'
                : '${status.missing} saved titles without a name'),
            trailing: TextButton(
              onPressed: status.capturing
                  ? null
                  : () => run(() => ref
                      .read(settingsApiProvider)
                      .captureTitles(provider.name)),
              child: const Text('Capture names'),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.rule),
            title: const Text('Review matches'),
            onTap: () async {
              await Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => BackupIssuesScreen(slug: provider.name),
              ));
              ref.invalidate(backupStatusProvider(provider.name));
            },
          ),
        ],
      ],
    );
  }
}
