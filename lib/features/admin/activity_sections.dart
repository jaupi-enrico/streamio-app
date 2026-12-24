import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';
import 'section_header.dart';

final healthProvider = FutureProvider.autoDispose<HealthSummary>((ref) async {
  return ref.watch(settingsApiProvider).health();
});

final auditProvider = FutureProvider.autoDispose<
    ({List<AuditEntry> entries, String? nextBefore})>((ref) async {
  return ref.watch(settingsApiProvider).audit();
});

class HealthSection extends ConsumerWidget {
  const HealthSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdminSectionHeader(
          'Health',
          trailing: IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(healthProvider),
          ),
        ),
        health.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) =>
              ListTile(title: Text(ErrorState.messageFor(error))),
          data: (h) {
            final up = Duration(seconds: h.uptimeSeconds);
            final rows = {
              'Uptime': '${up.inDays}d ${up.inHours % 24}h ${up.inMinutes % 60}m',
              'Memory': '${(h.memoryBytes / 1024 / 1024).round()} MB',
              'Requests': '${h.requests}',
              'Server errors': '${h.serverErrors}',
              'Cache hit rate': h.cacheHitRate == null
                  ? '—'
                  : '${(h.cacheHitRate! * 100).round()}%',
              'Proxy retries': '${h.castProxyRetries}',
            };
            return Column(
              children: [
                for (final row in rows.entries)
                  ListTile(
                      dense: true,
                      title: Text(row.key),
                      trailing: Text(row.value)),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Who changed what on this server, newest first.
class AuditSection extends ConsumerStatefulWidget {
  const AuditSection({super.key});

  @override
  ConsumerState<AuditSection> createState() => _AuditSectionState();
}

class _AuditSectionState extends ConsumerState<AuditSection> {
  /// Pages loaded after the first; dropped whenever the first one reloads.
  final _older = <AuditEntry>[];
  String? _next;
  bool _paged = false;
  bool _busy = false;

  Future<void> _more(String before) async {
    setState(() => _busy = true);
    await runGuarded(context, () async {
      final page = await ref.read(settingsApiProvider).audit(before: before);
      _older.addAll(page.entries);
      _next = page.nextBefore;
      _paged = true;
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(auditProvider, (_, next) {
      if (next.isLoading) {
        _older.clear();
        _paged = false;
      }
    });
    final audit = ref.watch(auditProvider);
    final localizations = MaterialLocalizations.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AdminSectionHeader('Audit log'),
        audit.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (error, _) =>
              ListTile(title: Text(ErrorState.messageFor(error))),
          data: (first) {
            final next = _paged ? _next : first.nextBefore;
            return Column(
              children: [
                for (final e in [...first.entries, ..._older])
                  ListTile(
                    dense: true,
                    title: Text(e.action),
                    subtitle: Text([
                      e.actorEmail ?? '—',
                      if (e.at != null)
                        '${localizations.formatShortDate(e.at!)} '
                            '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(e.at!))}',
                      if (e.targetId != null) e.targetId!,
                    ].join(' · ')),
                  ),
                if (next != null)
                  TextButton(
                    onPressed: _busy ? null : () => _more(next),
                    child: const Text('Older'),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
