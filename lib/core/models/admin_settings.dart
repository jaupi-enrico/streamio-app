/// Admin-only server config models, mirroring `services/settings.service.ts`.
/// `shared_secret` is write-only server-side (accepted on create/update,
/// never returned), so it has no field here — only a setter parameter.
class HostingPoint {
  const HostingPoint({
    required this.id,
    required this.name,
    required this.url,
    this.enabled = true,
    this.lastSyncedAt,
    this.lastSyncStatus,
    this.lastSyncError,
  });

  factory HostingPoint.fromJson(Map<String, dynamic> json) {
    return HostingPoint(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      url: json['url']?.toString() ?? '',
      enabled: json['enabled'] != false,
      lastSyncedAt: DateTime.tryParse(json['last_synced_at']?.toString() ?? ''),
      lastSyncStatus: json['last_sync_status']?.toString(),
      lastSyncError: json['last_sync_error']?.toString(),
    );
  }

  final String id;
  final String name;
  final String url;
  final bool enabled;
  final DateTime? lastSyncedAt;
  final String? lastSyncStatus;
  final String? lastSyncError;
}

class SyncSettings {
  const SyncSettings({this.enabled = false, this.intervalMinutes = 15});

  factory SyncSettings.fromJson(Map<String, dynamic> json) {
    return SyncSettings(
      enabled: json['enabled'] == true,
      intervalMinutes: (json['intervalMinutes'] as num?)?.round() ?? 15,
    );
  }

  final bool enabled;
  final int intervalMinutes;

  Map<String, dynamic> toJson() =>
      {'enabled': enabled, 'intervalMinutes': intervalMinutes};

  SyncSettings copyWith({bool? enabled, int? intervalMinutes}) => SyncSettings(
        enabled: enabled ?? this.enabled,
        intervalMinutes: intervalMinutes ?? this.intervalMinutes,
      );
}

DateTime? _time(dynamic value) =>
    DateTime.tryParse(value?.toString() ?? '')?.toLocal();

int _count(dynamic value) =>
    value is num ? value.round() : int.tryParse('${value ?? ''}') ?? 0;

/// One sign-up code (`GET /api/settings/invites`).
class Invite {
  const Invite({
    required this.id,
    required this.code,
    this.note,
    this.expiresAt,
    this.maxUses = 1,
    this.uses = 0,
    this.status = 'active',
  });

  factory Invite.fromJson(Map<String, dynamic> json) => Invite(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        note: json['note']?.toString(),
        expiresAt: _time(json['expires_at']),
        maxUses: _count(json['max_uses']),
        uses: _count(json['uses']),
        status: json['status']?.toString() ?? 'active',
      );

  final String id;
  final String code;
  final String? note;
  final DateTime? expiresAt;
  final int maxUses;
  final int uses;

  /// `active`, `revoked`, `expired` or `used-up`.
  final String status;
}

/// One line of the admin audit log.
class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    this.at,
    this.actorEmail,
    this.targetId,
  });

  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
        id: json['id']?.toString() ?? '',
        action: json['action']?.toString() ?? '',
        at: _time(json['at']),
        actorEmail: json['actor_email']?.toString(),
        targetId: json['target_id']?.toString(),
      );

  final String id;
  final String action;
  final DateTime? at;
  final String? actorEmail;
  final String? targetId;
}

/// `GET /api/settings/metrics/summary`.
class HealthSummary {
  const HealthSummary({
    this.uptimeSeconds = 0,
    this.memoryBytes = 0,
    this.requests = 0,
    this.serverErrors = 0,
    this.cacheHitRate,
    this.castProxyRetries = 0,
  });

  factory HealthSummary.fromJson(Map<String, dynamic> json) {
    final requests = json['requests'] is Map ? json['requests'] as Map : const {};
    final cache = json['cache'] is Map ? json['cache'] as Map : const {};
    final hits = _count(cache['hits']) + _count(cache['stale']);
    final lookups = hits + _count(cache['misses']);
    return HealthSummary(
      uptimeSeconds: _count(json['uptimeSeconds']),
      memoryBytes: _count(json['memoryBytes']),
      requests: _count(requests['total']),
      serverErrors: _count(requests['serverErrors']),
      cacheHitRate: lookups == 0 ? null : hits / lookups,
      castProxyRetries: _count(json['castProxyRetries']),
    );
  }

  final int uptimeSeconds;
  final int memoryBytes;
  final int requests;
  final int serverErrors;
  final double? cacheHitRate;
  final int castProxyRetries;
}

/// A source as the admin sees it (`GET /api/settings/providers`).
class AdminProvider {
  const AdminProvider({
    required this.name,
    required this.label,
    this.adult = false,
    this.disabled = false,
    this.backup,
  });

  factory AdminProvider.fromJson(Map<String, dynamic> json) {
    final name = json['name']?.toString() ?? '';
    final display = json['displayName']?.toString() ?? name;
    final language = json['language']?.toString();
    return AdminProvider(
      name: name,
      label: language == null ||
              language.isEmpty ||
              display.contains('(') ||
              display.toUpperCase().endsWith(' ${language.toUpperCase()}')
          ? display
          : '$display (${language.toUpperCase()})',
      adult: json['adult'] == true,
      disabled: json['disabled'] == true,
      backup: json['backup']?.toString(),
    );
  }

  final String name;
  final String label;
  final bool adult;
  final bool disabled;
  final String? backup;
}

/// How a source's library is faring on its backup.
class BackupStatus {
  const BackupStatus({
    this.matched = 0,
    this.unmatched = 0,
    this.weak = 0,
    this.manual = 0,
    this.missing = 0,
    this.capturing = false,
  });

  factory BackupStatus.fromJson(Map<String, dynamic> json) => BackupStatus(
        matched: _count(json['matched']),
        unmatched: _count(json['unmatched']),
        weak: _count(json['weak']),
        manual: _count(json['manual']),
        missing: _count(json['missing']),
        capturing:
            json['capture'] is Map && (json['capture'] as Map)['running'] == true,
      );

  final int matched;
  final int unmatched;
  final int weak;
  final int manual;

  /// Library titles whose name hasn't been saved yet.
  final int missing;
  final bool capturing;
}

/// A title of a backed-up source, or a candidate stand-in for it.
class BackupTitle {
  const BackupTitle({
    required this.id,
    this.title,
    this.year,
    this.kind,
    this.score,
    this.backupShowId,
  });

  /// A row of `…/backup/issues`.
  factory BackupTitle.issue(Map<String, dynamic> json) {
    final mapped = json['mapped'] is Map ? json['mapped'] as Map : const {};
    return BackupTitle(
      id: json['showId']?.toString() ?? '',
      title: json['title']?.toString(),
      year: (json['year'] as num?)?.toInt(),
      kind: json['kind']?.toString(),
      score: (mapped['score'] as num?)?.toDouble(),
      backupShowId: mapped['backupShowId']?.toString(),
    );
  }

  /// A row of `…/backup/search`.
  factory BackupTitle.candidate(Map<String, dynamic> json) => BackupTitle(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString(),
        year: (json['year'] as num?)?.toInt(),
        kind: json['kind']?.toString(),
        score: (json['score'] as num?)?.toDouble(),
      );

  final String id;
  final String? title;
  final int? year;
  final String? kind;
  final double? score;
  final String? backupShowId;
}

/// `GET /api/cast-config` — receiver app id + the absolute proxy base the
/// Chromecast receiver must use for child manifest URLs.
class CastConfig {
  const CastConfig({required this.castProxyBase, required this.castReceiverAppId});

  factory CastConfig.fromJson(Map<String, dynamic> json) => CastConfig(
        castProxyBase: json['castProxyBase']?.toString() ?? '',
        castReceiverAppId: json['castReceiverAppId']?.toString() ?? '',
      );

  final String castProxyBase;
  final String castReceiverAppId;
}

/// `GET /api/settings/client-version` — which app builds the server accepts.
class ClientVersionPolicy {
  const ClientVersionPolicy({
    this.latest = '',
    this.minSupported = '',
    this.downloadUrl = '',
    this.notes = '',
    this.enforce = false,
    this.apkUploadedAt,
    this.apkVersion,
  });

  factory ClientVersionPolicy.fromJson(Map<String, dynamic> json) {
    String text(String key) => json[key]?.toString() ?? '';
    return ClientVersionPolicy(
      latest: text('latest'),
      minSupported: text('minSupported'),
      downloadUrl: text('downloadUrl'),
      notes: text('notes'),
      enforce: json['enforce'] == true,
      apkUploadedAt: DateTime.tryParse(text('apkUploadedAt')),
      apkVersion: json['apkVersion']?.toString(),
    );
  }

  final String latest;
  final String minSupported;
  final String downloadUrl;
  final String notes;

  /// Requests from builds older than [minSupported] are refused.
  final bool enforce;
  final DateTime? apkUploadedAt;
  final String? apkVersion;
}

/// `GET /api/settings/update` — the server's self-update policy and state.
class ServerUpdateStatus {
  const ServerUpdateStatus({
    required this.currentVersion,
    this.enabled = false,
    this.autoApply = false,
    this.repo = '',
    this.updateAvailable = false,
    this.pending = false,
    this.latestVersion,
    this.releaseUrl,
    this.checkError,
    this.requestedBy,
  });

  factory ServerUpdateStatus.fromJson(Map<String, dynamic> json) {
    final latest = json['latest'];
    return ServerUpdateStatus(
      currentVersion: json['currentVersion']?.toString() ?? '?',
      enabled: json['enabled'] == true,
      autoApply: json['autoApply'] == true,
      repo: json['repo']?.toString() ?? '',
      updateAvailable: json['updateAvailable'] == true,
      pending: json['shouldUpdate'] == true,
      latestVersion: latest is Map ? latest['version']?.toString() : null,
      releaseUrl: latest is Map ? latest['url']?.toString() : null,
      checkError: json['lastCheckError']?.toString(),
      requestedBy: json['requestedBy']?.toString(),
    );
  }

  final String currentVersion;
  final bool enabled;
  final bool autoApply;
  final String repo;
  final bool updateAvailable;

  /// An install has been asked for and the updater hasn't run it yet.
  final bool pending;
  final String? latestVersion;
  final String? releaseUrl;
  final String? checkError;
  final String? requestedBy;
}

/// One row of `GET /api/settings/update/history`.
class ServerUpdateRun {
  const ServerUpdateRun({
    required this.from,
    required this.to,
    required this.status,
    this.trigger,
    this.requestedBy,
    this.error,
    this.startedAt,
  });

  factory ServerUpdateRun.fromJson(Map<String, dynamic> json) =>
      ServerUpdateRun(
        from: json['from_version']?.toString() ?? '?',
        to: json['to_version']?.toString() ?? '?',
        status: json['status']?.toString() ?? '',
        trigger: json['trigger']?.toString(),
        requestedBy: json['requested_by']?.toString(),
        error: json['error']?.toString(),
        startedAt: DateTime.tryParse(json['started_at']?.toString() ?? ''),
      );

  final String from;
  final String to;

  /// `started`, `ok` or `error`.
  final String status;
  final String? trigger;
  final String? requestedBy;
  final String? error;
  final DateTime? startedAt;
}
