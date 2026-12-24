import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';

typedef _Query = ({String slug, String filter, int page});

final _issuesProvider = FutureProvider.autoDispose.family<
    ({List<BackupTitle> items, int total, int pageSize}),
    _Query>((ref, q) async {
  return ref
      .watch(settingsApiProvider)
      .backupIssues(q.slug, filter: q.filter, page: q.page);
});

/// Titles of a backed-up source whose stand-in is missing or doubtful, with
/// picking the right one by hand. A pick is final until reset.
class BackupIssuesScreen extends ConsumerStatefulWidget {
  const BackupIssuesScreen({super.key, required this.slug});

  final String slug;

  @override
  ConsumerState<BackupIssuesScreen> createState() => _BackupIssuesScreenState();
}

class _BackupIssuesScreenState extends ConsumerState<BackupIssuesScreen> {
  static const _filters = {
    'unmatched': 'Not found',
    'weak': 'Doubtful',
    'unresolved': 'Not searched',
    'manual': 'Set by hand',
  };

  String _filter = 'unmatched';
  int _page = 1;

  _Query get _query => (slug: widget.slug, filter: _filter, page: _page);

  Future<void> _fix(BackupTitle item) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _Picker(slug: widget.slug, item: item),
    );
    if (changed == true) ref.invalidate(_issuesProvider(_query));
  }

  @override
  Widget build(BuildContext context) {
    final issues = ref.watch(_issuesProvider(_query));

    return Scaffold(
      appBar: AppBar(title: Text('Matches for ${widget.slug}')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              children: [
                for (final filter in _filters.entries)
                  ChoiceChip(
                    label: Text(filter.value),
                    selected: _filter == filter.key,
                    onSelected: (_) => setState(() {
                      _filter = filter.key;
                      _page = 1;
                    }),
                  ),
              ],
            ),
          ),
          Expanded(
            child: issues.when(
              loading: () => const LoadingState(),
              error: (error, _) => ErrorState(
                error: error,
                onRetry: () => ref.invalidate(_issuesProvider(_query)),
              ),
              data: (page) => ListView(
                children: [
                  if (page.items.isEmpty)
                    const ListTile(title: Text('Nothing here.')),
                  for (final item in page.items)
                    ListTile(
                      title: Text(item.title ?? item.id),
                      subtitle: Text([
                        if (item.year != null) '${item.year}',
                        if (item.backupShowId != null) '→ ${item.backupShowId}',
                        if (item.score != null)
                          '${(item.score! * 100).round()}%',
                      ].join(' · ')),
                      onTap: () => _fix(item),
                    ),
                  if (page.total > page.pageSize)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left),
                          onPressed: _page > 1
                              ? () => setState(() => _page--)
                              : null,
                        ),
                        Text('$_page / ${(page.total / page.pageSize).ceil()}'),
                        IconButton(
                          icon: const Icon(Icons.chevron_right),
                          onPressed: _page * page.pageSize < page.total
                              ? () => setState(() => _page++)
                              : null,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Picker extends ConsumerStatefulWidget {
  const _Picker({required this.slug, required this.item});

  final String slug;
  final BackupTitle item;

  @override
  ConsumerState<_Picker> createState() => _PickerState();
}

class _PickerState extends ConsumerState<_Picker> {
  late String _term = widget.item.title ?? '';
  Future<List<BackupTitle>>? _results;

  @override
  void initState() {
    super.initState();
    _search();
  }

  void _search() {
    final term = _term.trim();
    if (term.isEmpty) return;
    setState(() {
      _results = ref
          .read(settingsApiProvider)
          .searchBackup(widget.slug, term, widget.item.id)
        ..ignore();
    });
  }

  Future<void> _apply(Future<void> Function() action) async {
    final ok = await runGuarded(context, action);
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final api = ref.read(settingsApiProvider);

    return SafeArea(
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.75,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextFormField(
                  initialValue: _term,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                      labelText: 'Search the backup',
                      prefixIcon: Icon(Icons.search)),
                  onChanged: (v) => _term = v,
                  onFieldSubmitted: (_) => _search(),
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => _apply(() =>
                        api.pinBackup(widget.slug, widget.item.id, null)),
                    child: const Text('There is no equivalent'),
                  ),
                  TextButton(
                    onPressed: () => _apply(
                        () => api.resetBackup(widget.slug, widget.item.id)),
                    child: const Text('Reset to automatic'),
                  ),
                ],
              ),
              Expanded(
                child: FutureBuilder<List<BackupTitle>>(
                  future: _results,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return ErrorState(
                          error: snapshot.error!, onRetry: _search);
                    }
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const LoadingState();
                    }
                    final list = [...?snapshot.data]..sort(
                        (a, b) => (b.score ?? 0).compareTo(a.score ?? 0));
                    return ListView(
                      children: [
                        for (final c in list)
                          ListTile(
                            title: Text(c.title ?? c.id),
                            subtitle: Text([
                              c.kind == 'tv' ? 'Series' : 'Film',
                              if (c.year != null) '${c.year}',
                            ].join(' · ')),
                            trailing: c.score == null
                                ? null
                                : Text('${(c.score! * 100).round()}%'),
                            onTap: () => _apply(() => api.pinBackup(
                                widget.slug, widget.item.id, c.id)),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
