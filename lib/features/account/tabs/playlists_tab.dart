import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../shared/widgets/async_states.dart';
import '../../../state/api_providers.dart';
import '../../../state/show_summary_providers.dart';
import '../../social/playlist_sheet.dart';
import '../account_providers.dart';

/// The user's private playlists. One list expands at a time, in place — a body
/// of a `NestedScrollView` must not bring its own scroll controller.
class PlaylistsTab extends ConsumerStatefulWidget {
  const PlaylistsTab({super.key});

  @override
  ConsumerState<PlaylistsTab> createState() => _PlaylistsTabState();
}

class _PlaylistsTabState extends ConsumerState<PlaylistsTab> {
  String? _open;

  Future<void> _refresh() async {
    ref.invalidate(playlistsProvider);
    if (_open != null) ref.invalidate(playlistItemsProvider(_open!));
    await ref.read(playlistsProvider.future);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (await runGuarded(context, action) && mounted) await _refresh();
  }

  Future<void> _create() async {
    final name = await promptPlaylistName(context);
    if (name == null || !mounted) return;
    await _run(() => ref.read(accountApiProvider).createPlaylist(name));
  }

  Future<void> _rename(Playlist list) async {
    final name = await promptPlaylistName(context,
        title: 'Rename playlist', initial: list.name);
    if (name == null || !mounted) return;
    await _run(() => ref.read(accountApiProvider).renamePlaylist(list.id, name));
  }

  Future<void> _delete(Playlist list) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete "${list.name}"?'),
        actions: [
          TextButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() => ref.read(accountApiProvider).deletePlaylist(list.id));
  }

  List<Widget> _items(Playlist list) {
    return ref.watch(playlistItemsProvider(list.id)).when(
          loading: () => const [
            Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
          error: (error, _) => [
            ListTile(title: Text(ErrorState.messageFor(error))),
          ],
          data: (items) => [
            if (items.isEmpty)
              const ListTile(title: Text('Nothing in this playlist yet.')),
            for (var i = 0; i < items.length; i++)
              _ItemTile(
                item: items[i],
                onUp: i == 0 ? null : () => _move(list, items, i, i - 1),
                onDown: i == items.length - 1
                    ? null
                    : () => _move(list, items, i, i + 1),
                onRemove: () => _run(() => ref
                    .read(accountApiProvider)
                    .removeFromPlaylist(
                        list.id, items[i].provider, items[i].showId)),
              ),
          ],
        );
  }

  Future<void> _move(
      Playlist list, List<PlaylistItem> items, int from, int to) async {
    final next = [...items];
    next.insert(to, next.removeAt(from));
    await _run(() => ref.read(accountApiProvider).orderPlaylist(list.id, next));
  }

  @override
  Widget build(BuildContext context) {
    final lists = ref.watch(playlistsProvider);

    return RefreshIndicator(
      onRefresh: _refresh,
      child: lists.when(
        loading: () => const LoadingState(),
        error: (error, _) => ErrorState(error: error, onRetry: _refresh),
        data: (lists) => ListView(
          children: [
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New playlist'),
              onTap: _create,
            ),
            for (final list in lists) ...[
              const Divider(height: 1),
              ListTile(
                leading: Icon(
                    _open == list.id ? Icons.expand_less : Icons.expand_more),
                title: Text(list.name),
                subtitle: Text(
                    '${list.itemCount} title${list.itemCount == 1 ? '' : 's'}'),
                onTap: () => setState(
                    () => _open = _open == list.id ? null : list.id),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'Rename',
                      onPressed: () => _rename(list),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Delete',
                      onPressed: () => _delete(list),
                    ),
                  ],
                ),
              ),
              if (_open == list.id) ..._items(list),
            ],
          ],
        ),
      ),
    );
  }
}

class _ItemTile extends ConsumerWidget {
  const _ItemTile({
    required this.item,
    required this.onRemove,
    this.onUp,
    this.onDown,
  });

  final PlaylistItem item;
  final VoidCallback onRemove;
  final VoidCallback? onUp;
  final VoidCallback? onDown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final display = resolveShowDisplay(ref,
        provider: item.provider, showId: item.showId);

    return ListTile(
      contentPadding: const EdgeInsets.only(left: 32, right: 8),
      onTap: () => context.push(
          '/details/${item.provider}/${Uri.encodeComponent(item.showId)}'),
      leading: SizedBox(
        width: 36,
        height: 52,
        child: display.poster == null
            ? const Icon(Icons.movie_outlined)
            : CachedNetworkImage(
                imageUrl: display.poster!,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => const Icon(Icons.movie_outlined),
              ),
      ),
      title: Text(display.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
              icon: const Icon(Icons.arrow_upward, size: 18),
              tooltip: 'Move up',
              onPressed: onUp),
          IconButton(
              icon: const Icon(Icons.arrow_downward, size: 18),
              tooltip: 'Move down',
              onPressed: onDown),
          IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Remove',
              onPressed: onRemove),
        ],
      ),
    );
  }
}
