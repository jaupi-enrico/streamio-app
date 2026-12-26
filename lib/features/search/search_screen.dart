import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/models.dart';
import '../../shared/widgets/async_states.dart';
import '../../shared/widgets/poster_card.dart';
import '../../shared/widgets/provider_picker.dart';
import '../../state/api_providers.dart';
import '../../state/core_providers.dart';
import '../../state/preferences_provider.dart';
import '../catalog/catalog_providers.dart';
import 'search_refine.dart';
import '../../shared/widgets/back_menu_anchor.dart';

/// `search.html` / `search.js`: a debounced query against `GET /api/search`
/// with page-by-page appending. The backend rejects an empty query (400), so
/// nothing is sent until there's something to send.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initialQuery});

  final String? initialQuery;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  static const _debounce = Duration(milliseconds: 400);

  /// Recent searches, under the web's storage key; kept on this device only.
  static const _recentKey = 'streamio.recentSearches';

  final _controller = TextEditingController();
  final _scrollController = ScrollController();

  Timer? _debounceTimer;
  String _query = '';
  int _page = 1;
  bool _loading = false;
  bool _loadingMore = false;
  bool _exhausted = false;
  Object? _error;
  List<Show> _results = const [];

  SearchType _type = SearchType.all;

  /// Null follows the `search_sort` preference.
  String? _sort;

  List<String> _recent = const [];

  /// Guards against a stale response from a superseded query overwriting a
  /// newer one — only the most recent request's results are accepted.
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _controller.text = widget.initialQuery ?? '';
    _scrollController.addListener(_onScroll);
    if (_controller.text.trim().isNotEmpty) _run(_controller.text.trim());
    _loadRecent();
  }

  Future<void> _loadRecent() async {
    final store = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _recent = store.getStringList(_recentKey) ?? const []);
  }

  Future<void> _remember(String query) async {
    if (!ref.read(appPreferencesProvider).searchHistory) return;
    final next = [query, ..._recent.where((q) => q != query)].take(8).toList();
    setState(() => _recent = next);
    final store = await SharedPreferences.getInstance();
    await store.setStringList(_recentKey, next);
  }

  /// "Turning it off also clears it."
  Future<void> _forget() async {
    setState(() => _recent = const []);
    final store = await SharedPreferences.getInstance();
    await store.remove(_recentKey);
  }

  void _searchFor(String query) {
    _debounceTimer?.cancel();
    _controller.text = query;
    _remember(query);
    _run(query);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (position.pixels >= position.maxScrollExtent - 400) _loadMore();
  }

  void _onChanged(String value) {
    _debounceTimer?.cancel();
    final query = value.trim();
    if (query.isEmpty) {
      setState(() {
        _query = '';
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    _debounceTimer = Timer(_debounce, () => _run(query));
  }

  Future<void> _run(String query) async {
    final id = ++_requestId;
    setState(() {
      _query = query;
      _page = 1;
      _loading = true;
      _exhausted = false;
      _error = null;
    });

    try {
      final results = await ref.read(contentApiProvider).search(
            query,
            provider: ref.read(activeProviderNameProvider),
            page: 1,
          );
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = results.whereType<Show>().toList();
        _loading = false;
        _exhausted = results.isEmpty;
      });
    } catch (err) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _error = err;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _exhausted || _query.isEmpty) return;

    final id = _requestId;
    setState(() => _loadingMore = true);

    try {
      final next = _page + 1;
      final results = await ref.read(contentApiProvider).search(
            _query,
            provider: ref.read(activeProviderNameProvider),
            page: next,
          );
      if (!mounted || id != _requestId) return;

      final shows = results.whereType<Show>().toList();
      setState(() {
        _page = next;
        _loadingMore = false;
        _exhausted = shows.isEmpty;
        _results = [..._results, ...shows];
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      // A failed "load more" leaves what's already on screen alone; the next
      // scroll to the bottom retries.
      setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // A provider switch changes what "search" even means — rerun it.
    ref.listen(activeProviderNameProvider, (_, __) {
      if (_query.isNotEmpty) _run(_query);
    });
    ref.listen(appPreferencesProvider.select((p) => p.searchHistory),
        (_, keep) {
      if (!keep) _forget();
    });

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: TextField(
                controller: _controller,
                autofocus: widget.initialQuery == null,
                textInputAction: TextInputAction.search,
                onChanged: _onChanged,
                // Only a submitted search is worth remembering, not every
                // prefix typed on the way to it.
                onSubmitted: (value) {
                  if (value.trim().isNotEmpty) _searchFor(value.trim());
                },
                decoration: InputDecoration(
                  hintText: 'Search movies and series',
                  prefixIcon: const Icon(Icons.search),
                  border: const OutlineInputBorder(),
                  suffixIcon: _controller.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _controller.clear();
                            _onChanged('');
                          },
                        ),
                ),
              ),
            ),
            const ProviderPicker(),
            const SizedBox(height: 8),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  /// Before a search: recent ones, and the source's genres to browse.
  Widget _landing() {
    final keep = ref.watch(appPreferencesProvider.select((p) => p.searchHistory));
    final genres = ref.watch(genresProvider).value ?? const <Genre>[];
    final recent = keep ? _recent : const <String>[];
    if (recent.isEmpty && genres.isEmpty) {
      return const EmptyState(
        message: 'Type to search the selected provider.',
        icon: Icons.search,
      );
    }

    Widget section(String title, List<Widget> chips) => Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: chips),
            ],
          ),
        );

    return ListView(
      children: [
        if (recent.isNotEmpty)
          section('Recent searches', [
            for (final q in recent)
              ActionChip(label: Text(q), onPressed: () => _searchFor(q)),
          ]),
        if (genres.isNotEmpty)
          section('Browse a genre', [
            for (final genre in genres)
              ActionChip(
                label: Text(genre.name),
                onPressed: () => context
                    .go('/catalog?genre=${Uri.encodeComponent(genre.id)}'),
              ),
          ]),
      ],
    );
  }

  static const _sorts = [
    ('relevance', 'Relevance'),
    ('title', 'Title'),
    ('rating', 'Rating'),
    ('year', 'Year'),
  ];

  Widget _refineBar(String sort) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (type, label) in const [
            (SearchType.all, 'All'),
            (SearchType.movie, 'Movies'),
            (SearchType.series, 'Series'),
          ])
            ChoiceChip(
              label: Text(label),
              selected: _type == type,
              onSelected: (_) => setState(() => _type = type),
            ),
          BackMenuAnchor(
            menuChildren: [
              for (final (value, label) in _sorts)
                MenuItemButton(
                  autofocus: value == sort,
                  onPressed: () => setState(() => _sort = value),
                  trailingIcon: value == sort
                      ? const Icon(Icons.check, size: 18)
                      : null,
                  child: Text(label),
                ),
            ],
            builder: (context, menu, _) => IconButton(
              icon: const Icon(Icons.sort),
              tooltip: 'Sort',
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body() {
    if (_query.isEmpty) return _landing();
    if (_loading) return const LoadingState();
    if (_error != null) {
      return ErrorState(error: _error!, onRetry: () => _run(_query));
    }
    if (_results.isEmpty) {
      return EmptyState(message: 'Nothing found for "$_query".');
    }

    final activeProvider = ref.watch(activeProviderNameProvider);
    final preferred =
        ref.watch(appPreferencesProvider.select((p) => p.searchSort));
    final sort = _sort ?? preferred;
    final shown = refineResults(_results, _type, sort);

    return Column(
      children: [
        _refineBar(sort),
        Expanded(
          child: shown.isEmpty
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('No results match this filter.'),
                    // A filtered-out page never scrolls, so ask by hand.
                    if (!_exhausted)
                      TextButton(
                          onPressed: _loadMore,
                          child: const Text('Load more')),
                  ],
                )
              : _grid(shown, activeProvider),
        ),
      ],
    );
  }

  Widget _grid(List<Show> shown, String activeProvider) {
    return FocusTraversalGroup(
      child: GridView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 140,
          childAspectRatio: 0.55,
          crossAxisSpacing: 10,
          mainAxisSpacing: 14,
        ),
        itemCount: shown.length + (_loadingMore ? 1 : 0),
        itemBuilder: (context, i) {
          if (i >= shown.length) {
            return const Center(child: CircularProgressIndicator());
          }
          final show = shown[i];
          return PosterCard(
            show: show,
            width: 140,
            // The active provider, not `show.providerName` — see the note on
            // `HomeScreen._openDetails`.
            onTap: () => context.push(
                '/details/$activeProvider/${Uri.encodeComponent(show.id)}'),
          );
        },
      ),
    );
  }
}
