import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What narrows a watchlist, favorites or history listing. The fields a tab
/// doesn't offer stay null.
@immutable
class LibraryFilter {
  const LibraryFilter({
    this.search = '',
    this.provider,
    this.minRating,
    this.completed,
    this.from,
    this.to,
  });

  final String search;
  final String? provider;
  final int? minRating;
  final bool? completed;
  final DateTime? from;
  final DateTime? to;

  bool get isEmpty =>
      search.isEmpty &&
      provider == null &&
      minRating == null &&
      completed == null &&
      from == null &&
      to == null;

  /// [copyWith] can't clear a nullable field, so each one has its own.
  LibraryFilter withSearch(String value) => _with(search: value);
  LibraryFilter withProvider(String? value) => _with(provider: () => value);
  LibraryFilter withMinRating(int? value) => _with(minRating: () => value);
  LibraryFilter withCompleted(bool? value) => _with(completed: () => value);
  LibraryFilter withDates(DateTime? from, DateTime? to) =>
      _with(from: () => from, to: () => to);

  LibraryFilter _with({
    String? search,
    String? Function()? provider,
    int? Function()? minRating,
    bool? Function()? completed,
    DateTime? Function()? from,
    DateTime? Function()? to,
  }) =>
      LibraryFilter(
        search: search ?? this.search,
        provider: provider == null ? this.provider : provider(),
        minRating: minRating == null ? this.minRating : minRating(),
        completed: completed == null ? this.completed : completed(),
        from: from == null ? this.from : from(),
        to: to == null ? this.to : to(),
      );

  @override
  bool operator ==(Object other) =>
      other is LibraryFilter &&
      other.search == search &&
      other.provider == provider &&
      other.minRating == minRating &&
      other.completed == completed &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode =>
      Object.hash(search, provider, minRating, completed, from, to);
}

class LibraryFilterNotifier extends Notifier<LibraryFilter> {
  @override
  LibraryFilter build() => const LibraryFilter();

  void set(LibraryFilter value) => state = value;
}

NotifierProvider<LibraryFilterNotifier, LibraryFilter> _filter() =>
    NotifierProvider.autoDispose<LibraryFilterNotifier, LibraryFilter>(
        LibraryFilterNotifier.new);

final watchlistFilterProvider = _filter();
final favoritesFilterProvider = _filter();
final historyFilterProvider = _filter();
