import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import 'settings_store.dart';

const _secure = FlutterSecureStorage();
final _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), receiveTimeout: const Duration(seconds: 25)));

final trackingAuthResultProvider = StateProvider<({String text, bool isError})?>((ref) => null);

String trackingServiceLabel(String id) =>
    _TrackingSettingsScreenState._services.where((s) => s.id == id).map((s) => s.name).firstOrNull ?? id;

String trackingRedirectUriFor(String service) {
  final configured = switch (service) {
    'anilist' => AppConfig.anilistRedirectUri,
    'mal' => AppConfig.malRedirectUri,
    'shikimori' => AppConfig.shikimoriRedirectUri,
    _ => '',
  };
  return configured.trim();
}

String trackingCredential(String configValue, String? storedValue) {
  final config = configValue.trim();
  if (config.isNotEmpty) return config;
  return (storedValue ?? '').trim();
}

Future<void> saveTrackingTokens(String service, dynamic data) async {
  await _secure.write(key: 'tracking.$service.token', value: data['access_token']?.toString());
  if (data['refresh_token'] != null) await _secure.write(key: 'tracking.$service.refresh', value: data['refresh_token'].toString());
  if (data['expires_in'] != null) await _secure.write(key: 'tracking.$service.expiry', value: '${DateTime.now().add(Duration(seconds: (data['expires_in'] as num).toInt())).millisecondsSinceEpoch}');
}

Future<void> exchangeAniListCode(String code) async {
  final clientSecret = AppConfig.anilistClientSecret.trim();
  if (clientSecret.isEmpty) throw Exception('Set ANILIST_CLIENT_SECRET in .config and rebuild.');
  final response = await _dio.post('https://anilist.co/api/v2/oauth/token', data: {
    'grant_type': 'authorization_code',
    'client_id': AppConfig.anilistClientId.trim(),
    'client_secret': clientSecret,
    'redirect_uri': trackingRedirectUriFor('anilist'),
    'code': code,
  });
  final token = response.data['access_token']?.toString();
  if (token == null || token.isEmpty) throw Exception('AniList token exchange failed.');
  await _secure.write(key: 'tracking.anilist.token', value: token);
}

Future<void> exchangeTrackingCode(String service, String code) async {
  if (service == 'mal') {
    final verifier = await _secure.read(key: 'tracking.mal.pkce');
    final response = await _dio.post('https://myanimelist.net/v1/oauth2/token', data: {
      'client_id': AppConfig.malClientId.trim(),
      'code': code,
      'code_verifier': verifier,
      'grant_type': 'authorization_code',
      'redirect_uri': trackingRedirectUriFor('mal'),
    }, options: Options(contentType: Headers.formUrlEncodedContentType));
    await saveTrackingTokens(service, response.data);
  } else {
    final clientId = AppConfig.shikimoriClientId.trim();
    final secret = trackingCredential(AppConfig.shikimoriClientSecret, await _secure.read(key: 'tracking.shikimori.client_secret'));
    final response = await _dio.post('https://shikimori.one/oauth/token', data: {'grant_type': 'authorization_code', 'client_id': clientId, 'client_secret': secret, 'code': code, 'redirect_uri': trackingRedirectUriFor('shikimori')}, options: Options(contentType: Headers.formUrlEncodedContentType));
    await saveTrackingTokens(service, response.data);
  }
}

Future<void> refreshTrackingAccount(String service, WidgetRef ref) async {
  final token = await _secure.read(key: 'tracking.$service.token');
  if (token == null || token.isEmpty) throw Exception('No access token was saved.');
  dynamic response;
  switch (service) {
    case 'anilist':
      response = await _dio.post('https://graphql.anilist.co', data: {'query': 'query { Viewer { id name } }'}, options: Options(headers: {'Authorization': 'Bearer $token'}));
      final viewer = response.data['data']?['Viewer'];
      if (viewer == null) throw Exception('AniList account verification failed.');
      await ref.read(settingsStoreProvider.notifier).setValue('tracking.$service.account', viewer['name'].toString());
      break;
    case 'mal':
      response = await _dio.get('https://api.myanimelist.net/v2/users/@me', options: Options(headers: {'Authorization': 'Bearer $token'}));
      await ref.read(settingsStoreProvider.notifier).setValue('tracking.$service.account', response.data['name']?.toString() ?? 'Connected');
      break;
    case 'kitsu':
      response = await _dio.get('https://kitsu.app/api/edge/users', queryParameters: {'filter[self]': 'true'}, options: Options(headers: {'Authorization': 'Bearer $token', 'Accept': 'application/vnd.api+json'}));
      final user = (response.data['data'] as List).first;
      await ref.read(settingsStoreProvider.notifier).setValue('tracking.$service.account', user['attributes']?['name']?.toString() ?? user['attributes']?['username']?.toString() ?? 'Connected');
      break;
    case 'shikimori':
      response = await _dio.get('https://shikimori.one/api/users/whoami', options: Options(headers: {'Authorization': 'Bearer $token', 'User-Agent': 'AniyomiLegacy/1.0'}));
      await ref.read(settingsStoreProvider.notifier).setValue('tracking.$service.account', response.data['nickname']?.toString() ?? 'Connected');
      await ref.read(settingsStoreProvider.notifier).setValue('tracking.$service.user_id', response.data['id']?.toString() ?? '');
      break;
  }
}

Future<void> handleTrackingDeepLink(Uri uri, WidgetRef ref) async {
  final values = ref.read(settingsStoreProvider);
  final service = values['tracking.oauth_service'] as String?;
  if (service == null || (service != 'anilist' && service != 'mal' && service != 'shikimori')) return;
  final redirectUri = trackingRedirectUriFor(service);
  if (redirectUri.isEmpty) return;
  final expected = Uri.tryParse(redirectUri);
  if (expected == null ||
      uri.scheme != expected.scheme ||
      uri.host != expected.host ||
      uri.path != expected.path) return;
  try {
    if (service == 'anilist') {
      final code = uri.queryParameters['code'];
      if (code == null || code.isEmpty) throw Exception('AniList did not return an authorization code.');
      await exchangeAniListCode(code);
    } else {
      final code = uri.queryParameters['code'];
      if (code == null) throw Exception('Authorization code was not returned.');
      await exchangeTrackingCode(service, code);
    }
    await refreshTrackingAccount(service, ref);
    await ref.read(settingsStoreProvider.notifier).resetKeys(['tracking.oauth_service']);
    ref.read(trackingAuthResultProvider.notifier).state =
        (text: '${trackingServiceLabel(service)} connected successfully.', isError: false);
  } catch (e) {
    ref.read(trackingAuthResultProvider.notifier).state =
        (text: 'Authentication failed: $e', isError: true);
  }
}

class TrackingSettingsScreen extends ConsumerStatefulWidget {
  const TrackingSettingsScreen({super.key});
  @override
  ConsumerState<TrackingSettingsScreen> createState() => _TrackingSettingsScreenState();
}

class _TrackingSettingsScreenState extends ConsumerState<TrackingSettingsScreen> {
  bool _busy = false;
  String? _message;
  String? _error;
  final _title = TextEditingController();
  final _progress = TextEditingController(text: '0');
  String _selectedStatus = 'CURRENT';

  static const _services = [
    _Service('anilist', 'AniList', 'OAuth 2.0 · Manga and anime lists', true),
    _Service('mal', 'MyAnimeList', 'OAuth 2.0 + PKCE · Manga and anime lists', false),
    _Service('kitsu', 'Kitsu', 'OAuth token · Manga and anime lists', false),
    _Service('shikimori', 'Shikimori', 'OAuth 2.0 · Manga and anime lists', false),
    _Service('bangumi', 'Bangumi', 'Available in the original Aniyomi; Not Added yet', false),
    _Service('mangaupdates', 'MangaUpdates', 'Available in the original Aniyomi; Not Added yet', false),
    _Service('kavita', 'Kavita', 'Server account integration Not Added yet', false),
    _Service('komga', 'Komga', 'Server account integration Not Added yet', false),
    _Service('suwayomi', 'Suwayomi', 'Server account integration Not Added yet', false),
    _Service('simkl', 'Simkl', 'OAuth integration Not Added yet', false),
    _Service('jellyfin', 'Jellyfin', 'Server account integration Not Added yet', false),
  ];

  @override
  void dispose() {
    _title.dispose();
    _progress.dispose();
    super.dispose();
  }

  String _label(String id) => _services.where((s) => s.id == id).map((s) => s.name).firstOrNull ?? id;

  Future<void> _connect(String id) async {
    setState(() { _busy = true; _error = null; _message = null; });
    try {
      final values = ref.read(settingsStoreProvider);
      if (id == 'anilist') {
        final clientId = AppConfig.anilistClientId.trim();
        final redirectUri = trackingRedirectUriFor('anilist');
        if (clientId.isEmpty) throw Exception('Set ANILIST_CLIENT_ID in .config and rebuild.');
        if (redirectUri.isEmpty) throw Exception('Set ANILIST_REDIRECT_URI in .config and rebuild.');
        await ref.read(settingsStoreProvider.notifier).setValue('tracking.oauth_service', id);
        final authUri = Uri.parse(
          'https://anilist.co/api/v2/oauth/authorize?client_id=$clientId&redirect_uri=${Uri.encodeComponent(redirectUri)}&response_type=code',
        );
        final launched = await launchUrl(authUri, mode: LaunchMode.externalApplication);
        if (!launched) throw Exception('Could not open AniList authorization page. Check browser availability.');
      } else if (id == 'mal') {
        final clientId = AppConfig.malClientId.trim();
        final malRedirect = trackingRedirectUriFor('mal');
        if (clientId.isEmpty) throw Exception('Set MAL_CLIENT_ID in .config and rebuild.');
        if (malRedirect.isEmpty) throw Exception('Set MAL_REDIRECT_URI in .config and rebuild.');
        final verifier = List.generate(64, (_) => 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~'[Random.secure().nextInt(66)]).join();
        final challenge = base64Url.encode(sha256.convert(utf8.encode(verifier)).bytes).replaceAll('=', '');
        await _secure.write(key: 'tracking.mal.pkce', value: verifier);
        await ref.read(settingsStoreProvider.notifier).setValue('tracking.oauth_service', id);
        final url = Uri.https('myanimelist.net', '/v1/oauth2/authorize', {
          'response_type': 'code',
          'client_id': clientId,
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
          'state': 'aniyomi',
          'redirect_uri': malRedirect,
        });
        if (!await launchUrl(url, mode: LaunchMode.externalApplication)) throw Exception('Could not open MyAnimeList authorization page.');
      } else if (id == 'shikimori') {
        final clientId = AppConfig.shikimoriClientId.trim();
        final redirectUri = trackingRedirectUriFor('shikimori');
        if (clientId.isEmpty) throw Exception('Set SHIKIMORI_CLIENT_ID in .config and rebuild.');
        if (redirectUri.isEmpty) throw Exception('Set SHIKIMORI_REDIRECT_URI in .config and rebuild.');
        await ref.read(settingsStoreProvider.notifier).setValue('tracking.oauth_service', id);
        await launchUrl(Uri.https('shikimori.one', '/oauth/authorize', {'client_id': clientId, 'redirect_uri': redirectUri, 'response_type': 'code', 'scope': 'user_rates'}), mode: LaunchMode.externalApplication);
      } else if (id == 'kitsu') {
        await _kitsuLogin(values);
        await refreshTrackingAccount(id, ref);
        if (mounted) setState(() => _message = 'Kitsu connected successfully.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _kitsuLogin(Map<String, Object?> values) async {
    final username = trackingCredential(AppConfig.kitsuUsername, values['tracking.kitsu.username'] as String?);
    final password = trackingCredential(AppConfig.kitsuPassword, await _secure.read(key: 'tracking.kitsu.password'));
    final clientId = trackingCredential(AppConfig.kitsuClientId, values['tracking.kitsu.client_id'] as String?);
    final clientSecret = trackingCredential(AppConfig.kitsuClientSecret, await _secure.read(key: 'tracking.kitsu.client_secret'));
    if ([username, password, clientId, clientSecret].any((v) => v.isEmpty)) throw Exception('Set KITSU_USERNAME, KITSU_PASSWORD, KITSU_CLIENT_ID and KITSU_CLIENT_SECRET in .config and rebuild.');
    final response = await _dio.post('https://kitsu.app/api/oauth/token', data: {'username': username, 'password': password, 'grant_type': 'password', 'client_id': clientId, 'client_secret': clientSecret}, options: Options(contentType: Headers.formUrlEncodedContentType));
    await saveTrackingTokens('kitsu', response.data);
  }

  Future<void> _disconnect(String service) async {
    await _secure.delete(key: 'tracking.$service.token');
    await _secure.delete(key: 'tracking.$service.refresh');
    await ref.read(settingsStoreProvider.notifier).resetKeys(['tracking.$service.account', 'tracking.oauth_service']);
    setState(() => _message = '${_label(service)} disconnected.');
  }

  Future<void> _syncManga() async {
    final title = _title.text.trim();
    final progress = int.tryParse(_progress.text) ?? 0;
    if (title.isEmpty) { setState(() => _error = 'Enter a manga title to search.'); return; }
    setState(() { _busy = true; _error = null; _message = null; });
    try {
      final values = ref.read(settingsStoreProvider);
      final connected = <String>[];
      for (final s in _services.where((s) => s.ready)) {
        if (await _secure.read(key: 'tracking.${s.id}.token') != null) connected.add(s.id);
      }
      if (connected.isEmpty) throw Exception('Connect at least one tracking service first.');
      final outcomes = <String>[];
      for (final service in connected) {
        try { outcomes.add('${_label(service)}: ${await _searchAndSave(service, title, progress, _selectedStatus, values)}'); }
        catch (e) { outcomes.add('${_label(service)}: failed (${_shortError(e)})'); }
      }
      if (mounted) setState(() => _message = outcomes.join('\n'));
    } catch (e) { if (mounted) setState(() => _error = _shortError(e)); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  String _shortError(Object e) => e.toString().replaceFirst('Exception: ', '').replaceAll(RegExp(r'\s+'), ' ');

  Future<String?> _validToken(String service, Map<String, Object?> values) async {
    final token = await _secure.read(key: 'tracking.$service.token');
    if (token == null) return null;
    final expiry = int.tryParse(await _secure.read(key: 'tracking.$service.expiry') ?? '0') ?? 0;
    final refresh = await _secure.read(key: 'tracking.$service.refresh');
    if (expiry == 0 || DateTime.now().millisecondsSinceEpoch < expiry - 60000 || refresh == null) return token;
    try {
      dynamic response;
      if (service == 'mal') {
        response = await _dio.post('https://myanimelist.net/v1/oauth2/token', data: {'client_id': AppConfig.malClientId.trim(), 'refresh_token': refresh, 'grant_type': 'refresh_token'}, options: Options(contentType: Headers.formUrlEncodedContentType));
      } else if (service == 'shikimori') {
        response = await _dio.post('https://shikimori.one/oauth/token', data: {'client_id': AppConfig.shikimoriClientId.trim(), 'client_secret': trackingCredential(AppConfig.shikimoriClientSecret, await _secure.read(key: 'tracking.shikimori.client_secret')), 'refresh_token': refresh, 'grant_type': 'refresh_token'}, options: Options(contentType: Headers.formUrlEncodedContentType));
      } else if (service == 'kitsu') {
        response = await _dio.post('https://kitsu.app/api/oauth/token', data: {'refresh_token': refresh, 'grant_type': 'refresh_token', 'client_id': trackingCredential(AppConfig.kitsuClientId, values['tracking.kitsu.client_id'] as String?), 'client_secret': trackingCredential(AppConfig.kitsuClientSecret, await _secure.read(key: 'tracking.kitsu.client_secret'))}, options: Options(contentType: Headers.formUrlEncodedContentType));
      } else { return token; }
      await saveTrackingTokens(service, response.data);
      return await _secure.read(key: 'tracking.$service.token');
    } catch (_) { return token; }
  }

  Future<String> _searchAndSave(String service, String title, int progress, String status, Map<String, Object?> values) async {
    final token = await _validToken(service, values);
    if (token == null) throw Exception('Not connected');
    if (service == 'anilist') {
      final search = await _dio.post('https://graphql.anilist.co', data: {'query': 'query (\$search: String) { Page(perPage: 5) { media(search: \$search, type: MANGA, format_not_in: [NOVEL]) { id title { userPreferred } chapters } } }', 'variables': {'search': title}});
      final list = search.data['data']?['Page']?['media'];
      if (list is! List || list.isEmpty) throw Exception('No matching manga');
      final item = list.first;
      final mutation = 'mutation (\$mediaId: Int, \$progress: Int, \$status: MediaListStatus) { SaveMediaListEntry(mediaId: \$mediaId, progress: \$progress, status: \$status) { id status progress } }';
      await _dio.post('https://graphql.anilist.co', data: {'query': mutation, 'variables': {'mediaId': item['id'], 'progress': progress, 'status': _anilistStatus(status)}}, options: Options(headers: {'Authorization': 'Bearer $token'}));
      return 'saved ${item['title']?['userPreferred']}';
    }
    if (service == 'mal') {
      final search = await _dio.get('https://api.myanimelist.net/v2/manga', queryParameters: {'q': title, 'limit': 5, 'fields': 'id,title,num_chapters'}, options: Options(headers: {'Authorization': 'Bearer $token'}));
      final list = search.data['data'] as List? ?? [];
      if (list.isEmpty) throw Exception('No matching manga');
      final item = list.first['node'];
      await _dio.put('https://api.myanimelist.net/v2/manga/${item['id']}/my_list_status', data: {'status': _malStatus(status), 'num_chapters_read': progress}, options: Options(headers: {'Authorization': 'Bearer $token'}, contentType: Headers.formUrlEncodedContentType));
      return 'saved ${item['title']}';
    }
    if (service == 'kitsu') {
      final search = await _dio.get('https://kitsu.app/api/edge/manga', queryParameters: {'filter[text]': title, 'page[limit]': 5}, options: Options(headers: {'Authorization': 'Bearer $token', 'Accept': 'application/vnd.api+json'}));
      final list = search.data['data'] as List? ?? [];
      if (list.isEmpty) throw Exception('No matching manga');
      final item = list.first;
      final user = await _dio.get('https://kitsu.app/api/edge/users', queryParameters: {'filter[self]': 'true'}, options: Options(headers: {'Authorization': 'Bearer $token', 'Accept': 'application/vnd.api+json'}));
      final userId = (user.data['data'] as List).first['id'].toString();
      final existing = await _dio.get('https://kitsu.app/api/edge/library-entries', queryParameters: {'filter[userId]': userId, 'filter[mangaId]': item['id']}, options: Options(headers: {'Authorization': 'Bearer $token', 'Accept': 'application/vnd.api+json'}));
      final entries = existing.data['data'] as List? ?? [];
      final payload = {'data': {'type': 'libraryEntries', 'attributes': {'status': _kitsuStatus(status), 'progress': progress}, 'relationships': {'user': {'data': {'type': 'users', 'id': userId}}, 'media': {'data': {'type': 'manga', 'id': item['id'].toString()}}}}};
      if (entries.isEmpty) { await _dio.post('https://kitsu.app/api/edge/library-entries', data: payload, options: Options(headers: {'Authorization': 'Bearer $token', 'Accept': 'application/vnd.api+json', 'Content-Type': 'application/vnd.api+json'})); }
      else { await _dio.patch('https://kitsu.app/api/edge/library-entries/${entries.first['id']}', data: payload, options: Options(headers: {'Authorization': 'Bearer $token', 'Accept': 'application/vnd.api+json', 'Content-Type': 'application/vnd.api+json'})); }
      return 'saved ${item['attributes']?['canonicalTitle'] ?? title}';
    }
    if (service == 'shikimori') {
      final search = await _dio.get('https://shikimori.one/api/mangas', queryParameters: {'search': title, 'limit': 5}, options: Options(headers: {'Authorization': 'Bearer $token', 'User-Agent': 'AniyomiLegacy/1.0'}));
      final list = search.data as List? ?? [];
      if (list.isEmpty) throw Exception('No matching manga');
      final item = list.first;
      final existing = await _dio.get('https://shikimori.one/api/v2/user_rates', queryParameters: {'user_id': values['tracking.shikimori.user_id'], 'target_id': item['id'], 'target_type': 'Manga'}, options: Options(headers: {'Authorization': 'Bearer $token', 'User-Agent': 'AniyomiLegacy/1.0'}));
      final rates = existing.data as List? ?? [];
      final payload = {'user_rate': {'user_id': values['tracking.shikimori.user_id'], 'target_id': item['id'], 'target_type': 'Manga', 'status': _shikiStatus(status), 'chapters': progress}};
      if (rates.isEmpty) await _dio.post('https://shikimori.one/api/v2/user_rates', data: payload, options: Options(headers: {'Authorization': 'Bearer $token', 'User-Agent': 'AniyomiLegacy/1.0'}));
      else await _dio.put('https://shikimori.one/api/v2/user_rates/${rates.first['id']}', data: payload, options: Options(headers: {'Authorization': 'Bearer $token', 'User-Agent': 'AniyomiLegacy/1.0'}));
      return 'saved ${item['russian'] ?? item['name'] ?? title}';
    }
    throw Exception('Service is not implemented');
  }

  String _anilistStatus(String s) => switch (s) { 'COMPLETED' => 'COMPLETED', 'PAUSED' => 'PAUSED', 'DROPPED' => 'DROPPED', 'PLANNING' => 'PLANNING', _ => 'CURRENT' };
  String _malStatus(String s) => switch (s) { 'COMPLETED' => 'completed', 'PAUSED' => 'on_hold', 'DROPPED' => 'dropped', 'PLANNING' => 'plan_to_read', _ => 'reading' };
  String _kitsuStatus(String s) => switch (s) { 'COMPLETED' => 'completed', 'PAUSED' => 'on_hold', 'DROPPED' => 'dropped', 'PLANNING' => 'planned', _ => 'current' };
  String _shikiStatus(String s) => switch (s) { 'COMPLETED' => 'completed', 'PAUSED' => 'on_hold', 'DROPPED' => 'dropped', 'PLANNING' => 'planned', _ => 'watching' };

  @override
  Widget build(BuildContext context) {
    ref.listen(trackingAuthResultProvider, (_, next) {
      if (next == null) return;
      setState(() {
        _message = next.isError ? null : next.text;
        _error = next.isError ? next.text : null;
      });
    });
    final values = ref.watch(settingsStoreProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Tracking')),
      body: ListView(padding: const EdgeInsets.fromLTRB(14, 8, 14, 28), children: [
        const Text('TRACKING SERVICES', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
        const SizedBox(height: 8),
        for (final service in _services) _serviceCard(service, values),
        const SizedBox(height: 22),
        const Text('MANUAL MANGA SYNCHRONIZATION', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
        const SizedBox(height: 8),
        Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Searches connected services and creates or updates the matching manga entry.'),
          const SizedBox(height: 12),
          TextField(controller: _title, decoration: const InputDecoration(labelText: 'Manga title', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: _progress, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Chapter progress', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(value: _selectedStatus, decoration: const InputDecoration(labelText: 'Status', border: OutlineInputBorder()), items: const [DropdownMenuItem(value: 'CURRENT', child: Text('Reading')), DropdownMenuItem(value: 'COMPLETED', child: Text('Completed')), DropdownMenuItem(value: 'PAUSED', child: Text('On hold')), DropdownMenuItem(value: 'DROPPED', child: Text('Dropped')), DropdownMenuItem(value: 'PLANNING', child: Text('Plan to read'))], onChanged: (v) => setState(() => _selectedStatus = v ?? 'CURRENT')),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: _busy ? null : _syncManga, icon: const Icon(Icons.sync), label: const Text('Sync to connected services')),
        ]))),
        if (_busy) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
        if (_message != null) Card(color: Theme.of(context).colorScheme.secondaryContainer, child: Padding(padding: const EdgeInsets.all(12), child: Text(_message!))),
        if (_error != null) Card(color: Theme.of(context).colorScheme.errorContainer, child: Padding(padding: const EdgeInsets.all(12), child: Text(_error!))),
        const Padding(padding: EdgeInsets.only(top: 12), child: Text('OAuth client IDs are read from .config at build time (flutter run --dart-define-from-file=.config). Tokens are stored using platform secure storage.', style: TextStyle(fontSize: 12))),
      ]),
    );
  }

  Widget _serviceCard(_Service service, Map<String, Object?> values) {
    final account = values['tracking.${service.id}.account'] as String?;
    final connected = account != null && account.isNotEmpty;
    return Card(margin: const EdgeInsets.only(bottom: 8), child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10), child: Row(children: [
      CircleAvatar(child: Text(service.name.substring(0, 1))),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(service.name, style: const TextStyle(fontWeight: FontWeight.w600)), Text(connected ? 'Connected as $account' : service.subtitle, style: Theme.of(context).textTheme.bodySmall)])),
      if (service.ready) ...[
        if (connected) IconButton(tooltip: 'Disconnect', onPressed: _busy ? null : () => _disconnect(service.id), icon: const Icon(Icons.logout))
        else TextButton(onPressed: _busy ? null : () => _connect(service.id), child: const Text('Connect')),
      ] else const Chip(label: Text('Not Added')),
    ])));
  }
}

class _Service { const _Service(this.id, this.name, this.subtitle, this.ready); final String id, name, subtitle; final bool ready; }
extension _FirstOrNull<T> on Iterable<T> { T? get firstOrNull => isEmpty ? null : first; }
