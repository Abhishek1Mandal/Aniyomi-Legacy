/// Data models for the Mihon-compatible extension repository, catalogue,
/// installation and installed-source pipeline.
///
/// Field names mirror the upstream formats:
///  - legacy `index.min.json` entries (`pkg`, `apk`, `lang`, `code`, ...)
///  - `index.pb` protobuf `Extension` messages (tachiyomix `index.proto`)
///  - `repo.json` repository metadata (`index_v2`, `signingKey`, ...)
library;

import 'dart:typed_data';

/// A configured extension repository (anime or manga store).
class ExtensionRepository {
  const ExtensionRepository({
    required this.name,
    required this.url,
    this.enabled = true,
    this.lastSync,
    this.lastError,
    this.extensionCount = 0,
    this.sourceLabel,
  });

  final String name;
  final String url;
  final bool enabled;

  /// ISO-8601 timestamp of the last successful catalogue fetch.
  final String? lastSync;

  /// Last connection/parsing error reported for this repository.
  final String? lastError;

  /// Number of catalogue entries returned by the last successful sync.
  final int extensionCount;

  /// Human readable format detected during the last sync, e.g. `protobuf`,
  /// `legacy-json`, `json-v2`.
  final String? sourceLabel;

  String get id => url;

  ExtensionRepository copyWith({
    String? name,
    String? url,
    bool? enabled,
    String? lastSync,
    String? lastError,
    int? extensionCount,
    String? sourceLabel,
    bool clearSync = false,
    bool clearError = false,
  }) {
    return ExtensionRepository(
      name: name ?? this.name,
      url: url ?? this.url,
      enabled: enabled ?? this.enabled,
      lastSync: clearSync ? null : (lastSync ?? this.lastSync),
      lastError: clearError ? null : (lastError ?? this.lastError),
      extensionCount: extensionCount ?? this.extensionCount,
      sourceLabel: sourceLabel ?? this.sourceLabel,
    );
  }

  Map<String, dynamic> toJson() => {
        'name': name,
        'url': url,
        'enabled': enabled,
        if (lastSync != null) 'lastSync': lastSync,
        if (lastError != null) 'lastError': lastError,
        if (extensionCount > 0) 'extensionCount': extensionCount,
        if (sourceLabel != null) 'sourceLabel': sourceLabel,
      };

  factory ExtensionRepository.fromJson(Map<String, dynamic> json) {
    return ExtensionRepository(
      name: (json['name'] ?? '').toString(),
      url: (json['url'] ?? '').toString(),
      enabled: json['enabled'] != false,
      lastSync: json['lastSync']?.toString(),
      lastError: json['lastError']?.toString(),
      extensionCount: int.tryParse('${json['extensionCount'] ?? 0}') ?? 0,
      sourceLabel: json['sourceLabel']?.toString(),
    );
  }
}

/// A single source exposed by an extension (from repo index metadata).
class ExtensionSourceInfo {
  const ExtensionSourceInfo({
    required this.name,
    this.id,
    this.language = '',
    this.homeUrl,
  });

  final String name;
  final int? id;
  final String language;
  final String? homeUrl;

  factory ExtensionSourceInfo.fromJson(Map<String, dynamic> json) {
    return ExtensionSourceInfo(
      name: (json['name'] ?? json['sourceName'] ?? '').toString(),
      id: int.tryParse('${json['id'] ?? json['sourceId'] ?? ''}'),
      language: (json['lang'] ?? json['language'] ?? '').toString(),
      homeUrl: (json['homeUrl'] ?? json['home_url'])?.toString(),
    );
  }
}

/// Content warning classification, mirroring the protobuf
/// `ContentWarning` enum used by `index.pb` repositories.
enum ContentWarning { unspecified, safe, mixed, nsfw }

/// One extension entry from a repository catalogue.
class CatalogueExtension {
  const CatalogueExtension({
    required this.packageName,
    required this.name,
    required this.apkUrl,
    required this.repositoryName,
    required this.repositoryUrl,
    this.iconUrl,
    this.languages = const {},
    this.versionName = '',
    this.versionCode = 0,
    this.nsfw = false,
    this.contentWarning = ContentWarning.unspecified,
    this.extensionLib,
    this.sources = const [],
    this.signingKey,
    this.badgeLabel,
    this.indexFormat = 'unknown',
  });

  final String packageName;
  final String name;
  final String apkUrl;
  final String repositoryName;
  final String repositoryUrl;
  final String? iconUrl;
  final Set<String> languages;
  final String versionName;
  final int versionCode;
  final bool nsfw;
  final ContentWarning contentWarning;
  final String? extensionLib;
  final List<ExtensionSourceInfo> sources;

  /// Repo-level signing key fingerprint, when the repository publishes one.
  final String? signingKey;
  final String? badgeLabel;
  final String indexFormat;

  bool get hasSources => sources.isNotEmpty;

  CatalogueExtension copyWith({
    String? name,
    String? apkUrl,
    String? iconUrl,
    Set<String>? languages,
    String? versionName,
    int? versionCode,
    bool? nsfw,
    ContentWarning? contentWarning,
    String? extensionLib,
    List<ExtensionSourceInfo>? sources,
    String? signingKey,
    String? badgeLabel,
    String? indexFormat,
  }) {
    return CatalogueExtension(
      packageName: packageName,
      name: name ?? this.name,
      apkUrl: apkUrl ?? this.apkUrl,
      repositoryName: repositoryName,
      repositoryUrl: repositoryUrl,
      iconUrl: iconUrl ?? this.iconUrl,
      languages: languages ?? this.languages,
      versionName: versionName ?? this.versionName,
      versionCode: versionCode ?? this.versionCode,
      nsfw: nsfw ?? this.nsfw,
      contentWarning: contentWarning ?? this.contentWarning,
      extensionLib: extensionLib ?? this.extensionLib,
      sources: sources ?? this.sources,
      signingKey: signingKey ?? this.signingKey,
      badgeLabel: badgeLabel ?? this.badgeLabel,
      indexFormat: indexFormat ?? this.indexFormat,
    );
  }
}

/// An extension package detected on the Android device.
class InstalledExtension {
  const InstalledExtension({
    required this.packageName,
    required this.label,
    required this.versionName,
    required this.versionCode,
    this.iconPng,
    this.extensionLibVersion,
    this.extensionClass,
    this.signingFingerprint,
    this.apkPath,
    this.minSdk,
  });

  final String packageName;
  final String label;
  final String versionName;
  final int versionCode;

  /// PNG-encoded launcher icon, when the platform could decode it.
  final Uint8List? iconPng;

  /// `tachiyomi.extension.lib.version` style metadata, when present.
  final String? extensionLibVersion;
  final String? extensionClass;

  /// SHA-256 fingerprint of the signing certificate, hex encoded.
  final String? signingFingerprint;
  final String? apkPath;
  final int? minSdk;
}

/// Result of syncing one repository.
class RepositorySyncResult {
  const RepositorySyncResult({
    required this.repository,
    this.extensions = const [],
    this.error,
    this.format,
  });

  final ExtensionRepository repository;
  final List<CatalogueExtension> extensions;
  final String? error;
  final String? format;

  bool get ok => error == null;
}
