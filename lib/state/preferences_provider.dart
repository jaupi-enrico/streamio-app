import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/preferences.dart';
import 'api_providers.dart';
import 'auth_providers.dart';

/// The signed-in account's preferences, for everything that acts on them.
///
/// Starts from the copy cached on this device, so an offline launch still has
/// the text size and caption style, then takes the server's. Signed out means
/// defaults, with nothing left behind from a previous account.
class PreferencesNotifier extends Notifier<Preferences> {
  static const cacheKey = 'streamio.prefs';

  Future<void> _loaded = Future.value();

  /// Completes once the cache and, when reachable, the server have answered.
  Future<void> get loaded => _loaded;

  @override
  Preferences build() {
    final signedIn = ref.watch(currentUserProvider.select((u) => u?.id));
    _loaded = _load(signedIn != null);
    return const Preferences();
  }

  Future<void> _load(bool signedIn) async {
    try {
      final store = await SharedPreferences.getInstance();
      if (!ref.mounted) return;
      if (!signedIn) {
        // "Signed out" and "still restoring the session" look alike here; only
        // the first may drop the cache.
        if (ref.read(authBootstrappedProvider)) await store.remove(cacheKey);
        return;
      }
      final cached = store.getString(cacheKey);
      if (cached != null) {
        state = Preferences(jsonDecode(cached) as Map<String, dynamic>);
      }
      await refresh();
    } catch (_) {
      // Offline or unreadable: whatever is already in [state] stands. A
      // preference must never be what keeps a screen from loading.
    }
  }

  Future<void> refresh() async {
    final values = await ref
        .read(accountApiProvider)
        .preferences()
        .timeout(const Duration(seconds: 4));
    if (!ref.mounted) return;
    await apply(values);
  }

  /// Adopts a full set of values, as just read from the server.
  Future<void> apply(Map<String, dynamic> values) async {
    state = Preferences(values);
    final store = await SharedPreferences.getInstance();
    await store.setString(cacheKey, jsonEncode(values));
  }
}

final appPreferencesProvider =
    NotifierProvider<PreferencesNotifier, Preferences>(PreferencesNotifier.new);
