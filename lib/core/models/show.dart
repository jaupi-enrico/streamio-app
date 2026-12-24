/// Marker for anything that can appear in a mixed Movie/TvShow list
/// (search results, recommendations, category rows, genre/people filmographies).
/// Mirrors core/models/Show.ts (there: `interface Show extends AppAdapter { isFavorite }`).
/// Set on a title the server served from a *backup* source, because the one
/// it was saved under has been disabled by the admin. Everything played or
/// listed for it addresses [provider]/[showId]; library actions (watchlist,
/// favourite, rating, share) stay on the row the user actually saved.
typedef ServedFrom = ({String provider, String showId});

abstract class Show {
  String get id;
  String get title;
  String? get poster;
  String? get providerName;
  bool get isFavorite;

  /// Null unless the title is being served from a backup source. Only
  /// `GET /api/shows/:id` sets it.
  ServedFrom? get servedFrom;
}
