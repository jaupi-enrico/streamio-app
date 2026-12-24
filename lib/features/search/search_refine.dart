import '../../core/models/models.dart';

enum SearchType { all, movie, series }

int _yearOf(Show show) => switch (show) {
      Movie(:final released) => released?.year ?? 0,
      TvShow(:final released) => released?.year ?? 0,
      _ => 0,
    };

double _ratingOf(Show show) => switch (show) {
      Movie(:final rating) => rating ?? 0,
      TvShow(:final rating) => rating ?? 0,
      _ => 0,
    };

/// The type filter and order, applied to what has been loaded — the search
/// endpoint takes neither.
List<Show> refineResults(List<Show> results, SearchType type, String sort) {
  final shown = [
    for (final show in results)
      if (type == SearchType.all ||
          (show is TvShow) == (type == SearchType.series))
        show,
  ];
  switch (sort) {
    case 'title':
      shown.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    case 'rating':
      shown.sort((a, b) => _ratingOf(b).compareTo(_ratingOf(a)));
    case 'year':
      shown.sort((a, b) => _yearOf(b).compareTo(_yearOf(a)));
  }
  return shown;
}
