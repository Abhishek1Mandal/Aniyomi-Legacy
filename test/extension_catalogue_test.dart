import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:aniyomi_legacy/features/extensions/data/catalogue_service.dart';
import 'package:aniyomi_legacy/features/extensions/data/protobuf_reader.dart';
import 'package:aniyomi_legacy/features/extensions/models/extension_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves canned bytes for any request, keyed by URL substring.
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.routes);
  final Map<String, List<int>> routes;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final url = options.uri.toString();
    for (final entry in routes.entries) {
      if (url.contains(entry.key)) {
        return ResponseBody.fromBytes(
          entry.value,
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      }
    }
    return ResponseBody.fromBytes(const [], 404);
  }

  @override
  void close({bool force = false}) {}
}

Dio _dioWith(Map<String, List<int>> routes) {
  final dio = Dio(BaseOptions(validateStatus: (_) => true));
  dio.httpClientAdapter = _FakeAdapter(routes);
  return dio;
}

void main() {
  group('ProtoMessage', () {
    test('decodes varint, string and nested messages', () {
      // Index { name: "repo", signingKey: "abc",
      //          extensionList { extensions { name: "Ext", packageName: "com.x",
      //            versionCode: 7, versionName: "1.0" } } }
      final ext = <int>[
        ..._str(1, 'Ext'),
        ..._str(2, 'com.example.ext'),
        ..._var(5, 7),
        ..._str(6, '1.0'),
      ];
      final list = <int>[..._len(1, ext)];
      final index = <int>[
        ..._str(1, 'repo'),
        ..._str(3, 'abc'),
        ..._len(101, list),
      ];
      final parsed = ProtoMessage.parse(Uint8List.fromList(index));
      expect(parsed.getString(1), 'repo');
      expect(parsed.getString(3), 'abc');
      final extMsg = parsed.getMessage(101)!.getMessageList(1).single;
      expect(extMsg.getString(1), 'Ext');
      expect(extMsg.getString(2), 'com.example.ext');
      expect(extMsg.getInt(5), 7);
      expect(extMsg.getString(6), '1.0');
    });
  });

  group('ExtensionCatalogueService', () {
    test('parses legacy index.min.json', () async {
      final legacy = jsonEncode([
        {
          'name': 'Tachiyomi: Example',
          'pkg': 'eu.example.ext',
          'apk': 'example.apk',
          'lang': 'en',
          'code': 12,
          'version': '1.4.2',
          'nsfw': 0,
          'sources': [
            {'name': 'Example Source', 'lang': 'en'},
          ],
        },
      ]);
      final service = ExtensionCatalogueService(
        dio: _dioWith({'index.min.json': utf8.encode(legacy)}),
      );
      final repo = ExtensionRepository(
        name: 'Test repo',
        url: 'https://example.com/repo',
      );
      final result = await service.syncRepository(repo);
      expect(result.ok, isTrue, reason: '${result.error}');
      expect(result.format, 'legacy-json');
      expect(result.extensions, hasLength(1));
      final ext = result.extensions.single;
      expect(ext.packageName, 'eu.example.ext');
      expect(ext.name, 'Example');
      expect(ext.versionCode, 12);
      expect(ext.apkUrl, 'https://example.com/repo/apk/example.apk');
      expect(ext.sources.single.name, 'Example Source');
      expect(result.repository.lastSync, isNotNull);
      expect(result.repository.extensionCount, 1);
    });

    test('parses gzipped protobuf index.pb via repo.json index_v2', () async {
      final proto = _buildProtoIndex();
      final gzipped = gzip.encode(proto);
      final service = ExtensionCatalogueService(
        dio: _dioWith({
          'repo.json': utf8.encode(jsonEncode({
            'name': 'Proto repo',
            'signingKey': 'deadbeef',
            'index_v2': 'index.pb',
          })),
          'index.pb': gzipped,
        }),
      );
      final repo = ExtensionRepository(
        name: 'Proto repo',
        url: 'https://example.com/repo/repo.json',
      );
      final result = await service.syncRepository(repo);
      expect(result.ok, isTrue, reason: '${result.error}');
      expect(result.format, 'protobuf');
      expect(result.extensions, hasLength(1));
      final ext = result.extensions.single;
      expect(ext.packageName, 'org.keiyoushi.example');
      expect(ext.versionCode, 42);
      expect(ext.versionName, '2.0.1');
      expect(ext.signingKey, 'deadbeef');
      expect(ext.sources.single.name, 'Proto Source');
      expect(ext.sources.single.language, 'en');
      expect(ext.apkUrl, startsWith('https://'));
    });

    test('reports repository errors instead of throwing', () async {
      final service = ExtensionCatalogueService(dio: _dioWith({}));
      final repo = ExtensionRepository(
        name: 'Broken',
        url: 'https://missing.example.com/repo',
      );
      final result = await service.syncRepository(repo);
      expect(result.ok, isFalse);
      expect(result.error, isNotNull);
      expect(result.repository.lastError, isNotNull);
    });
  });
}

// --- protobuf test helpers -------------------------------------------------

List<int> _var(int field, int value) => _tag(field, 0) + _encodeVarint(value);

List<int> _str(int field, String value) =>
    _tag(field, 2) + _encodeVarint(value.length) + utf8.encode(value);

List<int> _len(int field, List<int> payload) =>
    _tag(field, 2) + _encodeVarint(payload.length) + payload;

List<int> _tag(int field, int wireType) =>
    _encodeVarint((field << 3) | wireType);

List<int> _encodeVarint(int value) {
  final out = <int>[];
  var v = value;
  while (true) {
    final b = v & 0x7F;
    v >>= 7;
    if (v == 0) {
      out.add(b);
      break;
    }
    out.add(b | 0x80);
  }
  return out;
}

List<int> _buildProtoIndex() {
  final source = <int>[
    ..._var(1, 7),
    ..._str(2, 'Proto Source'),
    ..._str(3, 'en'),
    ..._str(4, 'https://source.example.com'),
  ];
  final resources = <int>[
    ..._str(1, 'https://cdn.example.com/apk/ext.apk'),
    ..._str(2, 'https://cdn.example.com/icon/ext.png'),
  ];
  final ext = <int>[
    ..._str(1, 'Proto Extension'),
    ..._str(2, 'org.keiyoushi.example'),
    ..._len(3, resources),
    ..._str(4, '1.4'),
    ..._var(5, 42),
    ..._str(6, '2.0.1'),
    ..._var(7, 3), // CONTENT_WARNING_NSFW
    ..._len(8, source),
  ];
  final extList = <int>[..._len(1, ext)];
  return <int>[
    ..._str(1, 'Proto repo'),
    ..._str(2, 'PROTO'),
    ..._str(3, 'keyfp'),
    ..._len(101, extList),
  ];
}
