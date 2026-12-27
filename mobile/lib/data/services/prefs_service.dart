import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wraps SharedPreferences (Android: a private XML file in
/// /data/data/tn.ensi.certichain/shared_prefs). Course chapter 5: "Préférences d'application".
class PrefsService {
  PrefsService(this._p);
  final SharedPreferences _p;

  static Future<PrefsService> create() async => PrefsService(await SharedPreferences.getInstance());

  /// Baked in at build time for the phones: flutter build apk --dart-define=SERVER_URL=http://192.168.137.1:8000
  /// Still overridable at runtime in Settings.
  static const _buildServer = String.fromEnvironment('SERVER_URL');

  static String get defaultServer =>
      _buildServer.isNotEmpty ? _buildServer : (kIsWeb ? 'http://localhost:8000' : 'http://10.0.2.2:8000');

  String get serverUrl => _p.getString('server_url') ?? defaultServer;
  Future<void> setServerUrl(String v) => _p.setString('server_url', v.trim().replaceAll(RegExp(r'/+$'), ''));

  bool get onboardingDone => _p.getBool('onboarding_done') ?? false;
  Future<void> setOnboardingDone() async {
    final saved = await _p.setBool('onboarding_done', true);
    if (!saved) {
      await _p.reload();
      throw StateError('Unable to save onboarding_done');
    }
  }

  String get language => _p.getString('language') ?? 'fr';
  Future<void> setLanguage(String v) => _p.setString('language', v);

  String? get token => _p.getString('token');
  Map<String, dynamic>? get user {
    final raw = _p.getString('user');
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  Future<void> saveSession(String token, Map<String, dynamic> user) async {
    await _p.setString('token', token);
    await _p.setString('user', jsonEncode(user));
  }

  Future<void> clearSession() async {
    await _p.remove('token');
    await _p.remove('user');
  }

  List<String> get recentSearches => _p.getStringList('recent_searches') ?? const [];
  Future<void> addRecentSearch(String q) async {
    final list = [q, ...recentSearches.where((e) => e != q)].take(5).toList();
    await _p.setStringList('recent_searches', list);
  }
}
