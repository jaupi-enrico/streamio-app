import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/async_states.dart';
import '../../../state/api_providers.dart';
import '../../../state/auth_providers.dart';
import '../../details/details_providers.dart';

/// Saves the title on the banner without opening it.
class HeroWatchlistButton extends ConsumerWidget {
  const HeroWatchlistButton({
    super.key,
    required this.provider,
    required this.showId,
    this.focusNode,
  });

  final FocusNode? focusNode;

  final String provider;
  final String showId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isSignedInProvider)) return const SizedBox.shrink();
    final key = (provider: provider, showId: showId);
    final saved = ref.watch(inWatchlistProvider(key)).value ?? false;
    return IconButton.filledTonal(
      focusNode: focusNode,
      icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
      tooltip: saved ? 'Remove from watchlist' : 'Add to watchlist',
      onPressed: () async {
        final api = ref.read(accountApiProvider);
        final ok = await runGuarded(
          context,
          () => saved
              ? api.removeFromWatchlist(provider, showId)
              : api.addToWatchlist(provider, showId),
          successMessage:
              saved ? 'Removed from watchlist' : 'Added to watchlist',
        );
        if (ok && context.mounted) ref.invalidate(inWatchlistProvider(key));
      },
    );
  }
}
