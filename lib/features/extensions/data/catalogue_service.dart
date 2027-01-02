import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/logging/app_logger.dart';
import '../models/extension_models.dart';
import 'protobuf_reader.dart';

/// Fetches and decodes Mihon-compatible extension repository indexes.
///
/// Supported formats (matching upstream behaviour):
///  - `repo.json` metadata pointing at `index_v2` (protobuf) or the legacy
///    `index.min.json` fallback.
///  - Legacy `index.min.json`: a JSON array of extension entries.
///  - New JSON object indexes (`index.json` / `extensionList` payloads).
///  - `index.pb`: gzipped protobuf `Index` message (tachiyomix `index.proto`).
///
/// Like Mihon, the payload format is detected from the first byte of the
/// uncompressed body: `0x5B` (`[`) is a legacy JSON array, `0x7B` (`{`) is a
/// JSON object, anything else is treated as protobuf.
class ExtensionCatalogueService {
  ExtensionCatalogueService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 60),
              headers: const {'Accept': '*/*'},
            ));

  final Dio _dio;

  /// Syncs every enabled repository and returns per-repository results.
  Future<List<RepositorySyncResult>> syncAll(
    List<ExtensionRepository> repositories,
  ) async {
    final results = <RepositorySyncResult>[];
    for (final repo in repositories.where((r) => r.enabled)) {
      results.add(await syncRepository(repo));
    }
    return results;
  }

  Future<RepositorySyncResult> syncRepository(
    ExtensionRepository repository,
  ) async {
    final tag = 'ExtensionCatalogue';
    try {
      final index = await _resolveIndex(repository.url);
      AppLogger.info(
        '[$tag] GET ${index.indexUrl} (repo: ${repository.name})',
      );
      final response = await _dio.get<List<int>>(
        index.indexUrl,
        options: Options(
          responseType: ResponseType.bytes,
          // Keep the raw payload; gzip members are decoded manually below so
          // repositories that serve a gzipped file without a Content-Encoding
          // header still parse.
          followRedirects: true,
        ),
      );
      final body = Uint8List.fromList(response.data ?? const []);
      AppLogger.info(
        '[$tag] ${index.indexUrl} -> HTTP ${response.statusCode}, '
        '${body.length} bytes',
      );
      if (response.statusCode != null && response.statusCode! >= 400) {
        throw DioException(
          requestOptions: response.requestOptions,
          response: response,
          type: DioExceptionType.badResponse,
        );
      }

      final decoded = _decodeBody(body);
      final extensions = _parseIndex(
        decoded,
        repository: repository,
        baseUrl: index.baseUrl,
        signingKey: index.signingKey,
        badgeLabel: index.badgeLabel,
      );
      AppLogger.info(
        '[$tag] ${repository.name}: ${extensions.length} extensions '
        '(${decoded.format})',
      );
      return RepositorySyncResult(
        repository: repository.copyWith(
          lastSync: DateTime.now().toIso8601String(),
          extensionCount: extensions.length,
          sourceLabel: decoded.format,
          clearError: true,
        ),
        extensions: extensions,
        format: decoded.format,
      );
    } on DioException catch (e) {
      final message = e.response == null
          ? (e.message ?? 'network error')
          : 'HTTP ${e.response?.statusCode}: ${e.message}';
      AppLogger.warning(
        '[$tag] repository ${repository.url} failed: $message',
        error: e,
      );
      return RepositorySyncResult(
        repository: repository.copyWith(lastError: message),
        error: message,
      );
    } catch (e, st) {
      AppLogger.error(
        '[$tag] repository ${repository.url} parse failed',
        error: e,
        stackTrace: st,
      );
      return RepositorySyncResult(
        repository: repository.copyWith(lastError: '$e'),
        error: '$e',
      );
    }
  }

  // ------------------------------------------------------------------
  // Index resolution
  // ------------------------------------------------------------------

  static const _indexFileNames = {
    'repo.json',
    'index.min.json',
    'index.json',
    'index.pb',
    'index.min.pb',
  };

  Future<_ResolvedIndex> _resolveIndex(String rawUrl) async {
    var url = rawUrl.trim();
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    final uri = Uri.parse(url);
    final segments = uri.pathSegments;
    final last = segments.isEmpty ? '' : segments.last;

    String baseUrl;
    String? metadataUrl;
    String? directIndexUrl;

    if (_indexFileNames.contains(last)) {
      baseUrl = _stripLastSegment(uri);
      if (last == 'repo.json') {
        metadataUrl = uri.toString();
      } else {
        directIndexUrl = uri.toString();
      }
    } else {
      baseUrl = uri.toString().replaceFirst(RegExp(r'/+$'), '');
      metadataUrl = '$baseUrl/repo.json';
    }

    String? signingKey;
    String? badgeLabel;
    String? indexV2;

    if (metadataUrl != null) {
      try {
        final meta = await _dio.get<Map<String, dynamic>>(
          metadataUrl,
          options: Options(responseType: ResponseType.json),
        );
        final data = meta.data;
        if (data != null) {
          signingKey = (data['signingKey'] ?? data['signing_key'])?.toString();
          badgeLabel = data['badgeLabel']?.toString();
          final v2 = data['index_v2'] ?? data['indexV2'];
          if (v2 is String && v2.trim().isNotEmpty) indexV2 = v2.trim();
        }
      } on DioException catch (e) {
        if (e.response?.statusCode != 404) rethrow;
        // No repo.json — fall through to legacy index guesses.
      }
    }

    String indexUrl;
    if (indexV2 != null) {
      indexUrl = Uri.parse(metadataUrl ?? '$baseUrl/repo.json')
          .resolve(indexV2)
          .toString();
    } else if (directIndexUrl != null) {
      indexUrl = directIndexUrl;
    } else {
      // Probe the legacy index first, then the protobuf index.
      indexUrl = await _probeIndex(baseUrl);
    }

    return _ResolvedIndex(
      indexUrl: indexUrl,
      baseUrl: baseUrl,
      signingKey: signingKey,
      badgeLabel: badgeLabel,
    );
  }

  Future<String> _probeIndex(String baseUrl) async {
    for (final candidate in const [
      '/index.min.json',
      '/index.pb',
      '/index.min.pb',
      '/index.json',
    ]) {
      try {
        final response = await _dio.head('$baseUrl$candidate');
        if (response.statusCode != null && response.statusCode! < 400) {
          return '$baseUrl$candidate';
        }
      } on DioException {
        // try next candidate
      }
    }
    // Default to the legacy path so the error message is meaningful.
    return '$baseUrl/index.min.json';
  }

  static String _stripLastSegment(Uri uri) {
    final segments = List<String>.from(uri.pathSegments)..removeLast();
    return uri
        .replace(
            path: segments.isEmpty ? '/' : '/${segments.join('/')}',
            query: null,
            fragment: null)
        .toString()
        .replaceFirst(RegExp(r'/$'), '');
  }

  // ------------------------------------------------------------------
  // Body decoding
  // ------------------------------------------------------------------

  _DecodedIndex _decodeBody(Uint8List body) {
    var data = body;
    // Gzip member magic: 0x1f 0x8b. Repositories such as keiyoushi serve
    // index.pb as a gzip file; some hosts also set Content-Encoding, in
    // which case Dio already decompressed and this check is a no-op.
    if (data.length > 2 && data[0] == 0x1f && data[1] == 0x8b) {
      try {
        data = Uint8List.fromList(gzip.decode(data));
      } catch (_) {
        // Not actually gzip — fall through and let the parser report it.
      }
    }
    if (data.isEmpty) return const _DecodedIndex('empty');
    final first = data[0];
    if (first == 0x5B) {
      // '[' — legacy JSON array
      return _DecodedIndex('legacy-json', json: jsonDecode(utf8.decode(data)));
    }
    if (first == 0x7B) {
      // '{' — JSON object (v2 store or repo metadata shape)
      return _DecodedIndex('json-v2', json: jsonDecode(utf8.decode(data)));
    }
    // Otherwise: protobuf Index message.
    return _DecodedIndex('protobuf', message: ProtoMessage.parse(data));
  }

  // ------------------------------------------------------------------
  // Parsing
  // ------------------------------------------------------------------

  List<CatalogueExtension> _parseIndex(
    _DecodedIndex decoded, {
    required ExtensionRepository repository,
    required String baseUrl,
    String? signingKey,
    String? badgeLabel,
  }) {
    final out = <CatalogueExtension>[];
    switch (decoded.format) {
      case 'legacy-json':
        final list = decoded.json;
        if (list is List) {
          for (final item in list.whereType<Map>()) {
            final ext = _parseLegacyJson(
              Map<String, dynamic>.from(item),
              repository,
              '$baseUrl/',
              signingKey,
              badgeLabel,
            );
            if (ext != null) out.add(ext);
          }
        }
      case 'json-v2':
        out.addAll(
          _parseJsonObject(
            decoded.json,
            repository,
            baseUrl,
            signingKey,
            badgeLabel,
          ),
        );
      case 'protobuf':
        out.addAll(
          _parseProtobuf(
            decoded.message!,
            repository,
            baseUrl,
            signingKey,
            badgeLabel,
          ),
        );
    }
    // When multiple entries share a package name inside one repository keep
    // the newest version code, mirroring Mihon's dedup behaviour.
    final byPackage = <String, CatalogueExtension>{};
    for (final ext in out) {
      final old = byPackage[ext.packageName];
      if (old == null || ext.versionCode > old.versionCode) {
        byPackage[ext.packageName] = ext;
      }
    }
    return byPackage.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  CatalogueExtension? _parseLegacyJson(
    Map<String, dynamic> json,
    ExtensionRepository repository,
    String baseUrl,
    String? signingKey,
    String? badgeLabel,
  ) {
    final pkg = (json['pkg'] ?? json['packageName'] ?? '').toString();
    if (pkg.isEmpty) return null;
    final apk = (json['apk'] ?? '').toString();
    if (apk.isEmpty) return null;

    // Legacy entries store the apk file name; the download lives under apk/.
    var apkUrl = apk;
    if (!apkUrl.startsWith('http')) {
      apkUrl = Uri.parse(baseUrl).resolve('apk/$apk').toString();
    }
    final iconRef = (json['icon'] ?? '').toString();
    final iconUrl = iconRef.isNotEmpty
        ? (iconRef.startsWith('http')
            ? iconRef
            : Uri.parse(baseUrl).resolve('icon/$iconRef').toString())
        : Uri.parse(baseUrl).resolve('icon/$pkg.png').toString();

    final sourceItems = (json['sources'] as List?)
            ?.whereType<Map>()
            .map((e) =>
                ExtensionSourceInfo.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        const <ExtensionSourceInfo>[];

    final languages = <String>{
      (json['lang'] ?? '').toString(),
      ...sourceItems.map((s) => s.language).where((l) => l.isNotEmpty),
    }..remove('');

    final name = (json['name'] ?? pkg)
        .toString()
        .replaceFirst(RegExp(r'^(Tachiyomi|Aniyomi|Mihon):\s*'), '');

    final nsfwRaw = json['nsfw'];
    final nsfw = nsfwRaw == 1 || nsfwRaw == true || nsfwRaw == '1';

    return CatalogueExtension(
      packageName: pkg,
      name: name,
      apkUrl: apkUrl,
      iconUrl: iconUrl,
      repositoryName: repository.name,
      repositoryUrl: repository.url,
      languages: languages.isEmpty ? {'unknown'} : languages,
      versionName: (json['version'] ?? '').toString(),
      versionCode:
          int.tryParse('${json['code'] ?? json['versionCode'] ?? 0}') ?? 0,
      nsfw: nsfw,
      contentWarning: nsfw ? ContentWarning.nsfw : ContentWarning.safe,
      sources: sourceItems,
      signingKey: signingKey,
      badgeLabel: badgeLabel,
      indexFormat: 'legacy-json',
    );
  }

  List<CatalogueExtension> _parseJsonObject(
    Object? json,
    ExtensionRepository repository,
    String baseUrl,
    String? signingKey,
    String? badgeLabel,
  ) {
    if (json is! Map) return const [];
    final store = Map<String, dynamic>.from(json);

    // Store-level metadata may carry its own signing key / name.
    signingKey ??= (store['signingKey'] ?? store['signing_key'])?.toString();
    badgeLabel ??= store['badgeLabel']?.toString();

    final list = store['extensions'] ?? store['extension_list'];
    final listUrl = store['extensionListUrl'] ??
        store['extension_list_url'] ??
        store['extensionListURL'];
    if (list == null && listUrl is String && listUrl.isNotEmpty) {
      // Remote list — fetch synchronously is not possible here; the caller
      // handles index resolution. Record nothing rather than fabricate data.
      AppLogger.warning(
        '[ExtensionCatalogue] ${repository.name}: extensionListUrl '
        '($listUrl) requires a secondary fetch that is not yet resolved.',
      );
      return const [];
    }
    final mapList = list is Map ? list['extensions'] : list;
    if (mapList is! List) return const [];

    final out = <CatalogueExtension>[];
    for (final item in mapList.whereType<Map>()) {
      final ext = _parseV2Json(
        Map<String, dynamic>.from(item),
        repository,
        baseUrl,
        signingKey,
        badgeLabel,
      );
      if (ext != null) out.add(ext);
    }
    return out;
  }

  CatalogueExtension? _parseV2Json(
    Map<String, dynamic> json,
    ExtensionRepository repository,
    String baseUrl,
    String? signingKey,
    String? badgeLabel,
  ) {
    final pkg =
        (json['packageName'] ?? json['package_name'] ?? json['pkg'] ?? '')
            .toString();
    if (pkg.isEmpty) return null;

    final resources = json['resources'] is Map
        ? Map<String, dynamic>.from(json['resources'] as Map)
        : <String, dynamic>{};
    var apkUrl = (resources['apkUrl'] ??
            resources['apk_url'] ??
            json['apkUrl'] ??
            json['apk'] ??
            '')
        .toString();
    if (apkUrl.isEmpty) return null;
    if (!apkUrl.startsWith('http')) {
      apkUrl = Uri.parse('$baseUrl/').resolve(apkUrl).toString();
    }

    var iconUrl = (resources['iconUrl'] ??
            resources['icon_url'] ??
            json['iconUrl'] ??
            json['icon'])
        ?.toString();
    if (iconUrl != null && !iconUrl.startsWith('http')) {
      iconUrl = Uri.parse('$baseUrl/').resolve(iconUrl).toString();
    }

    final sourceItems = (json['sources'] as List?)
            ?.whereType<Map>()
            .map((e) =>
                ExtensionSourceInfo.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        const <ExtensionSourceInfo>[];

    final languages = <String>{
      for (final s in sourceItems)
        if (s.language.isNotEmpty) s.language,
      if ((json['lang'] ?? '').toString().isNotEmpty)
        (json['lang'] ?? '').toString(),
    };

    final warning = (json['contentWarning'] ?? json['content_warning'] ?? '')
        .toString()
        .toUpperCase();
    final nsfw =
        warning.contains('NSFW') || json['nsfw'] == 1 || json['nsfw'] == true;

    return CatalogueExtension(
      packageName: pkg,
      name: (json['name'] ?? pkg).toString(),
      apkUrl: apkUrl,
      iconUrl: iconUrl,
      repositoryName: repository.name,
      repositoryUrl: repository.url,
      languages: languages.isEmpty ? {'unknown'} : languages,
      versionName:
          (json['versionName'] ?? json['version_name'] ?? json['version'] ?? '')
              .toString(),
      versionCode: int.tryParse(
              '${json['versionCode'] ?? json['version_code'] ?? json['code'] ?? 0}') ??
          0,
      nsfw: nsfw,
      contentWarning: warning.contains('MIXED')
          ? ContentWarning.mixed
          : nsfw
              ? ContentWarning.nsfw
              : warning.contains('SAFE')
                  ? ContentWarning.safe
                  : ContentWarning.unspecified,
      extensionLib: (json['extensionLib'] ?? json['extension_lib'])?.toString(),
      sources: sourceItems,
      signingKey: signingKey,
      badgeLabel: badgeLabel,
      indexFormat: 'json-v2',
    );
  }

  /// Parses a protobuf `Index` message (index.proto).
  List<CatalogueExtension> _parseProtobuf(
    ProtoMessage index,
    ExtensionRepository repository,
    String baseUrl,
    String? signingKey,
    String? badgeLabel,
  ) {
    signingKey ??= index.getString(3);
    badgeLabel ??= index.getString(2);

    // Index.extensionListUrl (field 102) — the protobuf index may itself
    // point at a JSON list. Fetch it once.
    final listUrl = index.getString(102);
    final extensionList = index.getMessage(101);
    if (extensionList == null && listUrl != null && listUrl.isNotEmpty) {
      // Nested fetch is handled by the caller only when needed; attempt a
      // best-effort relative resolution is not possible synchronously here,
      // so log and continue.
      AppLogger.warning(
        '[ExtensionCatalogue] ${repository.name}: protobuf index references '
        'extensionListUrl $listUrl which is not inlined.',
      );
      return const [];
    }
    if (extensionList == null) return const [];

    final out = <CatalogueExtension>[];
    for (final extMsg in extensionList.getMessageList(1)) {
      final ext = _parseProtobufExtension(
        extMsg,
        repository,
        baseUrl,
        signingKey,
        badgeLabel,
      );
      if (ext != null) out.add(ext);
    }
    return out;
  }

  CatalogueExtension? _parseProtobufExtension(
    ProtoMessage ext,
    ExtensionRepository repository,
    String baseUrl,
    String? signingKey,
    String? badgeLabel,
  ) {
    final pkg = ext.getString(2) ?? '';
    if (pkg.isEmpty) return null;
    final resources = ext.getMessage(3);
    var apkUrl = resources?.getString(1) ?? '';
    if (apkUrl.isEmpty) return null;
    if (!apkUrl.startsWith('http')) {
      apkUrl = Uri.parse('$baseUrl/').resolve(apkUrl).toString();
    }
    var iconUrl = resources?.getString(2);
    if (iconUrl != null && !iconUrl.startsWith('http')) {
      iconUrl = Uri.parse('$baseUrl/').resolve(iconUrl).toString();
    }

    final languages = <String>{};
    final sources = <ExtensionSourceInfo>[];
    for (final src in ext.getMessageList(8)) {
      final name = src.getString(2) ?? '';
      if (name.isEmpty) continue;
      final lang = src.getString(3) ?? '';
      if (lang.isNotEmpty) languages.add(lang);
      sources.add(ExtensionSourceInfo(
        id: src.getInt(1),
        name: name,
        language: lang,
        homeUrl: src.getString(4),
      ));
    }
    if (languages.isEmpty) languages.add('unknown');

    final warning = ext.getInt(7) ?? 0;
    final contentWarning = switch (warning) {
      1 => ContentWarning.safe,
      2 => ContentWarning.mixed,
      3 => ContentWarning.nsfw,
      _ => ContentWarning.unspecified,
    };

    return CatalogueExtension(
      packageName: pkg,
      name: ext.getString(1) ?? pkg,
      apkUrl: apkUrl,
      iconUrl: iconUrl,
      repositoryName: repository.name,
      repositoryUrl: repository.url,
      languages: languages,
      versionName: ext.getString(6) ?? '',
      versionCode: ext.getInt(5) ?? 0,
      nsfw: contentWarning == ContentWarning.nsfw ||
          contentWarning == ContentWarning.mixed,
      contentWarning: contentWarning,
      extensionLib: ext.getString(4),
      sources: sources,
      signingKey: signingKey,
      badgeLabel: badgeLabel,
      indexFormat: 'protobuf',
    );
  }
}

class _DecodedIndex {
  const _DecodedIndex(this.format, {this.json, this.message});

  final String format;
  final Object? json;
  final ProtoMessage? message;
}

class _ResolvedIndex {
  const _ResolvedIndex({
    required this.indexUrl,
    required this.baseUrl,
    this.signingKey,
    this.badgeLabel,
  });

  final String indexUrl;
  final String baseUrl;
  final String? signingKey;
  final String? badgeLabel;
}
