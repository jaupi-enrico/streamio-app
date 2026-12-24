import 'package:dio/dio.dart';

import '../models/models.dart';
import 'api_client.dart';

/// `routes/settings.router.ts` — the whole router is gated by
/// `requireAuth + requireAdmin` (the `ADMIN_EMAILS` allowlist), so a
/// non-admin account gets a 403 [ApiException] from every call here. The
/// admin tab is hidden unless [isAdmin] succeeds.
class SettingsApi {
  SettingsApi(this._client);

  final ApiClient _client;

  String _seg(String value) => Uri.encodeComponent(value);

  /// There is no "am I an admin" endpoint; the web account page infers it by
  /// probing an admin route and hiding the tab on 403.
  Future<bool> isAdmin() async {
    try {
      await hostingPoints();
      return true;
    } on ApiException catch (err) {
      if (err.isForbidden || err.statusCode == 401) return false;
      rethrow;
    }
  }

  // ── Hosting points ────────────────────────────────────────

  Future<List<HostingPoint>> hostingPoints() async {
    final json = await _client.get<dynamic>('/api/settings/hosting-points',
        authenticated: true);
    final rows = json is List ? json : (json is Map ? json['data'] : null);
    if (rows is! List) return const [];
    return rows
        .whereType<Map>()
        .map((e) => HostingPoint.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  Future<void> addHostingPoint({
    required String name,
    required String url,
    required String sharedSecret,
    bool enabled = true,
  }) =>
      _client.post<dynamic>(
        '/api/settings/hosting-points',
        authenticated: true,
        body: {
          'name': name,
          'url': url,
          'shared_secret': sharedSecret,
          'enabled': enabled,
        },
      );

  /// `sharedSecret` is write-only server-side: omit it to leave it unchanged.
  Future<void> updateHostingPoint(
    String id, {
    String? name,
    String? url,
    bool? enabled,
    String? sharedSecret,
  }) =>
      _client.put<dynamic>(
        '/api/settings/hosting-points/${_seg(id)}',
        authenticated: true,
        body: {
          if (name != null) 'name': name,
          if (url != null) 'url': url,
          if (enabled != null) 'enabled': enabled,
          if (sharedSecret != null && sharedSecret.isNotEmpty)
            'shared_secret': sharedSecret,
        },
      );

  Future<void> deleteHostingPoint(String id) => _client.delete<dynamic>(
      '/api/settings/hosting-points/${_seg(id)}',
      authenticated: true);

  // ── Sync ──────────────────────────────────────────────────

  Future<SyncSettings> syncSettings() async {
    final json = await _client.get<Map<String, dynamic>>('/api/settings/sync',
        authenticated: true);
    return SyncSettings.fromJson(json);
  }

  Future<void> updateSyncSettings(SyncSettings settings) => _client.put<dynamic>(
        '/api/settings/sync',
        authenticated: true,
        body: settings.toJson(),
      );

  // ── Sign-ups ──────────────────────────────────────────────

  /// `open`, `invite` or `closed`.
  Future<String> registrationMode() async {
    final json = await _client.get<Map<String, dynamic>>(
        '/api/settings/registration',
        authenticated: true);
    return json['mode']?.toString() ?? 'open';
  }

  Future<void> setRegistrationMode(String mode) => _client.put<dynamic>(
        '/api/settings/registration',
        authenticated: true,
        body: {'mode': mode},
      );

  Future<List<Invite>> invites() async {
    final json = await _client.get<List<dynamic>>('/api/settings/invites',
        authenticated: true);
    return _rows(json, Invite.fromJson);
  }

  Future<Invite> createInvite(
      {int maxUses = 1, int? expiresInDays, String? note}) async {
    final json = await _client.post<Map<String, dynamic>>(
      '/api/settings/invites',
      authenticated: true,
      body: {
        'maxUses': maxUses,
        'expiresInDays': expiresInDays,
        if (note != null && note.isNotEmpty) 'note': note,
      },
    );
    return Invite.fromJson(json);
  }

  Future<void> revokeInvite(String id) => _client
      .delete<dynamic>('/api/settings/invites/${_seg(id)}', authenticated: true);

  // ── Audit log and health ──────────────────────────────────

  Future<({List<AuditEntry> entries, String? nextBefore})> audit(
      {String? before}) async {
    final json = await _client.get<Map<String, dynamic>>('/api/settings/audit',
        authenticated: true,
        query: {'limit': 25, if (before != null) 'before': before});
    return (
      entries: _rows(json['entries'], AuditEntry.fromJson),
      nextBefore: json['nextBefore']?.toString(),
    );
  }

  Future<HealthSummary> health() async {
    final json = await _client.get<Map<String, dynamic>>(
        '/api/settings/metrics/summary',
        authenticated: true);
    return HealthSummary.fromJson(json);
  }

  // ── App version policy ────────────────────────────────────

  Future<ClientVersionPolicy> clientVersion() async {
    final json = await _client.get<Map<String, dynamic>>(
        '/api/settings/client-version',
        authenticated: true);
    return ClientVersionPolicy.fromJson(json);
  }

  Future<void> setClientVersion(ClientVersionPolicy policy) =>
      _client.put<dynamic>('/api/settings/client-version',
          authenticated: true,
          body: {
            'latest': policy.latest,
            'min_supported': policy.minSupported,
            'download_url': policy.downloadUrl,
            'notes': policy.notes,
            'enforce': policy.enforce,
          });

  /// Hosts the APK on the server, which points the download URL at itself.
  Future<ClientVersionPolicy> uploadApk(String path, String filename) async {
    final json = await _client.post<Map<String, dynamic>>(
      '/api/settings/client-version/apk',
      authenticated: true,
      body: FormData.fromMap(
          {'apk': await MultipartFile.fromFile(path, filename: filename)}),
    );
    return ClientVersionPolicy.fromJson(json);
  }

  // ── Server self-update ────────────────────────────────────

  Future<ServerUpdateStatus> updateStatus() async {
    final json = await _client.get<Map<String, dynamic>>('/api/settings/update',
        authenticated: true);
    return ServerUpdateStatus.fromJson(json);
  }

  /// Bypasses the server's release cache.
  Future<void> checkForUpdate() => _client
      .post<dynamic>('/api/settings/update/check', authenticated: true);

  Future<void> setUpdateSettings(
          {required bool enabled,
          required bool autoApply,
          required String repo}) =>
      _client.put<dynamic>('/api/settings/update',
          authenticated: true,
          body: {'enabled': enabled, 'auto_apply': autoApply, 'repo': repo});

  Future<void> applyUpdate() => _client
      .post<dynamic>('/api/settings/update/apply', authenticated: true);

  Future<void> cancelUpdate() => _client
      .post<dynamic>('/api/settings/update/cancel', authenticated: true);

  Future<List<ServerUpdateRun>> updateHistory() async {
    final json = await _client.get<List<dynamic>>(
        '/api/settings/update/history',
        authenticated: true);
    return _rows(json, ServerUpdateRun.fromJson);
  }

  // ── Sources and their backups ─────────────────────────────

  /// Returns how many cached entries were dropped.
  Future<int> clearProviderCache(String slug) async {
    final json = await _client.post<Map<String, dynamic>>(
        '/api/settings/providers/${_seg(slug)}/clear-cache',
        authenticated: true);
    return (json['keysDeleted'] as num?)?.toInt() ?? 0;
  }

  Future<List<AdminProvider>> adminProviders() async {
    final json = await _client.get<List<dynamic>>('/api/settings/providers',
        authenticated: true);
    return _rows(json, AdminProvider.fromJson);
  }

  Future<void> setProviderDisabled(String slug, bool disabled) =>
      _client.put<dynamic>('/api/settings/providers/${_seg(slug)}',
          authenticated: true, body: {'disabled': disabled});

  Future<void> setBackup(String slug, String? backup) =>
      _client.put<dynamic>('/api/settings/providers/${_seg(slug)}/backup',
          authenticated: true, body: {'backup': backup});

  Future<void> captureTitles(String slug) => _client.post<dynamic>(
      '/api/settings/providers/${_seg(slug)}/capture-titles',
      authenticated: true);

  Future<BackupStatus> backupStatus(String slug) async {
    final json = await _client.get<Map<String, dynamic>>(
        '/api/settings/providers/${_seg(slug)}/backup/status',
        authenticated: true);
    return BackupStatus.fromJson(json);
  }

  /// [filter] is `unmatched`, `weak`, `unresolved` or `manual`.
  Future<({List<BackupTitle> items, int total, int pageSize})> backupIssues(
      String slug,
      {required String filter,
      int page = 1}) async {
    final json = await _client.get<Map<String, dynamic>>(
        '/api/settings/providers/${_seg(slug)}/backup/issues',
        authenticated: true,
        query: {'filter': filter, 'page': page});
    return (
      items: _rows(json['items'], BackupTitle.issue),
      total: (json['total'] as num?)?.toInt() ?? 0,
      pageSize: (json['pageSize'] as num?)?.toInt() ?? 1,
    );
  }

  Future<List<BackupTitle>> searchBackup(
      String slug, String query, String showId) async {
    final json = await _client.get<Map<String, dynamic>>(
        '/api/settings/providers/${_seg(slug)}/backup/search',
        authenticated: true,
        query: {'q': query, 'showId': showId});
    return _rows(json['results'], BackupTitle.candidate);
  }

  /// Pins a title to a stand-in, or with null to "there is none".
  Future<void> pinBackup(String slug, String showId, String? backupShowId) =>
      _client.put<dynamic>('/api/settings/providers/${_seg(slug)}/backup/map',
          authenticated: true,
          body: {'showId': showId, 'backupShowId': backupShowId});

  Future<void> resetBackup(String slug, String showId) =>
      _client.delete<dynamic>(
          '/api/settings/providers/${_seg(slug)}/backup/map/${_seg(showId)}',
          authenticated: true);

  List<T> _rows<T>(dynamic json, T Function(Map<String, dynamic>) from) => [
        if (json is List)
          for (final row in json.whereType<Map>())
            from(row.cast<String, dynamic>()),
      ];
}
