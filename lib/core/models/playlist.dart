/// A user's private, ordered playlist (`/api/playlists`). Items are
/// `{provider, show_id}` like watchlist rows, so one can mix sources.
class Playlist {
  const Playlist({required this.id, required this.name, this.itemCount = 0});

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        itemCount: (json['item_count'] as num?)?.toInt() ?? 0,
      );

  final String id;
  final String name;
  final int itemCount;
}

typedef PlaylistItem = ({String provider, String showId});
