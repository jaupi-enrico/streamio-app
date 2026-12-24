import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streamio/core/api/paged_response.dart';
import 'package:streamio/core/models/models.dart';
import 'package:streamio/core/track_names.dart';
import 'package:streamio/features/account/account_providers.dart';
import 'package:streamio/features/details/details_providers.dart';
import 'package:streamio/features/home/widgets/hero_carousel.dart';
import 'package:streamio/features/search/search_refine.dart';
import 'package:streamio/state/auth_providers.dart';
import 'package:streamio/state/show_summary_providers.dart';

/// Answers the first request late, to stand for a listing asked for under a
/// filter that has since changed.
class _SlowFirst extends PagedListNotifier<String> {
  int _calls = 0;

  @override
  Future<PagedResponse<String>> fetchPage({
    required int limit,
    required int offset,
  }) async {
    final call = ++_calls;
    if (call == 1) await Future<void>.delayed(const Duration(milliseconds: 20));
    return PagedResponse<String>(
        items: ['answer$call'], pageRows: 1, paged: true);
  }
}

void main() {
  test('a page asked for before a restart is dropped', () async {
    final provider =
        NotifierProvider<PagedListNotifier<String>, PagedList<String>>(
            _SlowFirst.new);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(provider, (_, __) {}, fireImmediately: true);

    await container.read(provider.notifier).refresh();
    await Future<void>.delayed(const Duration(milliseconds: 40));

    expect(container.read(provider).items, ['answer2']);
  });

  test('track codes are spelled out and repeats numbered', () {
    expect(trackNames(['Off', 'ger', 'ger', 'forced-ita', 'Signs']),
        ['Off', 'German', 'German 2', 'Italian (forced)', 'Signs']);
  });

  test('an unfetchable title is named from its id', () {
    expect(titleFromShowId('6820-dune-parte-due'), 'Dune parte due');
    expect(titleFromShowId('tt0111161'), 'tt0111161');
  });

  group('refineResults', () {
    final results = <Show>[
      Movie(id: '1', title: 'Beta', releasedStr: '2001-01-01', rating: 5),
      TvShow(id: '2', title: 'alpha', releasedStr: '2010-01-01', rating: 9),
    ];
    List<String> ids(SearchType type, String sort) =>
        [for (final s in refineResults(results, type, sort)) s.id];

    test('relevance keeps the server order', () {
      expect(ids(SearchType.all, 'relevance'), ['1', '2']);
    });

    test('filters by type', () {
      expect(ids(SearchType.movie, 'relevance'), ['1']);
      expect(ids(SearchType.series, 'relevance'), ['2']);
    });

    test('sorts by title ignoring case, rating and year', () {
      expect(ids(SearchType.all, 'title'), ['2', '1']);
      expect(ids(SearchType.all, 'rating'), ['2', '1']);
      expect(ids(SearchType.all, 'year'), ['2', '1']);
    });
  });

  testWidgets('a remote can get from the banner to its watchlist button',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        isSignedInProvider.overrideWithValue(true),
        inWatchlistProvider.overrideWith((ref, args) async => false),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: HeroCarousel(
            items: [Movie(id: '1', title: 'Beta')],
            provider: 'p',
            autoplay: false,
            onTap: (_) {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    final button = Focus.of(tester.element(find.byIcon(Icons.bookmark_border)));
    expect(button.hasPrimaryFocus, isTrue);
  });
}
