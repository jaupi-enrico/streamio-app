import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/models.dart';
import '../../shared/widgets/async_states.dart';
import '../../state/api_providers.dart';
import '../account/account_providers.dart';

/// The web's "＋ Playlist" menu: tick the lists this title belongs in.
Future<void> showPlaylistSheet(
        BuildContext context, String provider, String showId) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) =>
          _PlaylistSheet(provider: provider, showId: showId),
    );

/// Asks for a playlist name; null when dismissed.
Future<String?> promptPlaylistName(BuildContext context,
    {String title = 'New playlist', String initial = ''}) async {
  var name = initial;
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: 80,
        decoration: const InputDecoration(
            labelText: 'Name', border: OutlineInputBorder()),
        onChanged: (value) => name = value,
        onFieldSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(name),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  final trimmed = result?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

class _PlaylistSheet extends ConsumerStatefulWidget {
  const _PlaylistSheet({required this.provider, required this.showId});

  final String provider;
  final String showId;

  @override
  ConsumerState<_PlaylistSheet> createState() => _PlaylistSheetState();
}

class _PlaylistSheetState extends ConsumerState<_PlaylistSheet> {
  List<Playlist>? _lists;
  Set<String> _holding = const {};
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final api = ref.read(accountApiProvider);
      final lists = await api.playlists();
      final holding =
          await api.playlistsContaining(widget.provider, widget.showId);
      if (!mounted) return;
      setState(() {
        _lists = lists;
        _holding = holding;
        _error = null;
      });
    } catch (err) {
      if (mounted) setState(() => _error = err);
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    await runGuarded(context, action);
    if (!mounted) return;
    ref.invalidate(playlistsProvider);
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _create() async {
    final name = await promptPlaylistName(context);
    if (name == null || !mounted) return;
    final api = ref.read(accountApiProvider);
    await _run(() async {
      final made = await api.createPlaylist(name);
      await api.addToPlaylist(made.id, widget.provider, widget.showId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final lists = _lists;
    final api = ref.read(accountApiProvider);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: _error != null
            ? ErrorState(error: _error!, onRetry: _load)
            : lists == null
                ? const SizedBox(height: 160, child: LoadingState())
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final list in lists)
                        CheckboxListTile(
                          value: _holding.contains(list.id),
                          title: Text(list.name),
                          onChanged: (on) => _run(() => on == true
                              ? api.addToPlaylist(
                                  list.id, widget.provider, widget.showId)
                              : api.removeFromPlaylist(
                                  list.id, widget.provider, widget.showId)),
                        ),
                      ListTile(
                        autofocus: lists.isEmpty,
                        leading: const Icon(Icons.add),
                        title: const Text('New playlist'),
                        onTap: _create,
                      ),
                    ],
                  ),
      ),
    );
  }
}
