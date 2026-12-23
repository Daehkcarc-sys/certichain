import '../models/models.dart';
import '../services/api_client.dart';
import '../services/local_db.dart';
import '../services/native_bridge.dart';
import '../services/prefs_service.dart';

/// Repositories = the single source of truth for each kind of data
/// (Flutter architecture guide: Views -> ViewModels -> Repositories -> Services).

class AuthRepository {
  AuthRepository(this._api, this._prefs, this._db);
  final ApiClient _api;
  final PrefsService _prefs;
  final LocalDb _db;

  AppUser? get currentUser => _prefs.user == null ? null : AppUser(_prefs.user!);

  Future<AppUser> login(String email, String password) async {
    final r = await _api.post('/api/auth/login', {'email': email, 'password': password}) as Map<String, dynamic>;
    await _prefs.saveSession(r['token'] as String, (r['user'] as Map).cast<String, dynamic>());
    return currentUser!;
  }

  Future<List<Map<String, dynamic>>> demoAccounts() async =>
      ((await _api.get('/api/auth/demo-accounts')) as List).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();

  Future<void> logout() async {
    await _prefs.clearSession();
    await _db.clear();
  }
}

class StudentRepository {
  StudentRepository(this._api, this._db, this._prefs);
  final ApiClient _api;
  final LocalDb _db;
  final PrefsService _prefs;

  /// Returns (diplomas, fromCache). Falls back to the SQLite cache when offline.
  Future<(List<Diploma>, bool)> wallet() async {
    final owner = AppUser(_prefs.user!).email;
    try {
      final list = ((await _api.get('/api/student/diplomas')) as List).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
      await _db.cacheWallet(owner, list);
      return (list.map(Diploma.new).toList(), false);
    } on ApiException catch (e) {
      if (e.status != null) rethrow;
      final cached = await _db.cachedWallet(owner);
      if (cached.isEmpty) rethrow;
      return (cached.map(Diploma.new).toList(), true);
    }
  }

  Future<Map<String, dynamic>> document(int id) async =>
      (await _api.get('/api/student/diplomas/$id/document') as Map).cast<String, dynamic>();

  Future<ShareLink> share(int id, {int days = 30, String label = ''}) async =>
      ShareLink((await _api.post('/api/student/diplomas/$id/share', {'days': days, 'label': label}) as Map).cast<String, dynamic>());

  Future<List<ShareLink>> shares() async =>
      ((await _api.get('/api/student/shares')) as List).cast<Map>().map((e) => ShareLink(e.cast<String, dynamic>())).toList();

  Future<void> disableShare(String token) => _api.delete('/api/student/shares/$token');

  Future<bool> setOpenToWork(bool value) async {
    final r = await _api.patch('/api/student/profile', {'open_to_work': value}) as Map;
    final user = Map<String, dynamic>.from(_prefs.user!)..['openToWork'] = r['openToWork'];
    await _prefs.saveSession(_prefs.token!, user);
    return r['openToWork'] == true;
  }
}

class UniversityRepository {
  UniversityRepository(this._api);
  final ApiClient _api;

  Future<Map<String, dynamic>> stats() async => (await _api.get('/api/university/stats') as Map).cast<String, dynamic>();

  /// Task M1 (Maryem): verifications per day, per verdict and per method.
  Future<Map<String, dynamic>> insights({int days = 14}) async =>
      (await _api.get('/api/university/insights', query: {'days': '$days'}) as Map).cast<String, dynamic>();

  Future<List<Diploma>> diplomas({String q = ''}) async =>
      ((await _api.get('/api/university/diplomas', query: q.isEmpty ? null : {'q': q})) as List)
          .cast<Map>()
          .map((e) => Diploma(e.cast<String, dynamic>()))
          .toList();

  Future<Diploma> issue(Map<String, dynamic> body) async =>
      Diploma((await _api.post('/api/university/diplomas', body) as Map).cast<String, dynamic>());

  Future<Diploma> revoke(int id, String reason) async =>
      Diploma((await _api.post('/api/university/diplomas/$id/revoke', {'reason': reason}) as Map).cast<String, dynamic>());
}

class VerifyRepository {
  VerifyRepository(this._api, this._native);
  final ApiClient _api;
  final NativeBridge _native;

  Future<VerificationResult> byShare(String token, String lang) async {
    final r = VerificationResult((await _api.get('/api/verify/share/$token', query: {'lang': lang, 'verifier': 'app'}) as Map).cast<String, dynamic>(), shareToken: token);
    await _log(r, token: token);
    return r;
  }

  Future<VerificationResult> byHash(String hash, String lang) async {
    final r = VerificationResult((await _api.get('/api/verify/hash/$hash', query: {'lang': lang}) as Map).cast<String, dynamic>());
    await _log(r);
    return r;
  }

  Future<VerificationResult> byDocument(Map<String, dynamic> doc, String lang) async =>
      VerificationResult((await _api.post('/api/verify/document', doc, query: {'lang': lang}) as Map).cast<String, dynamic>());

  /// Every verification is also written natively (Kotlin SQLiteOpenHelper).
  Future<void> _log(VerificationResult r, {String? token}) => _native.logVerification({
        'student': r.diploma?.studentName ?? '—',
        'title': r.diploma?.title ?? '',
        'verdict': r.verdict,
        'token': token ?? '',
        'hash': r.documentHash,
      });

  /// Extracts what a scanned QR code (or a pasted text) points to.
  static ({String? token, String? hash}) parse(String raw) {
    final text = raw.trim();
    final share = RegExp(r'/v/([A-Za-z0-9_\-]{6,})').firstMatch(text);
    if (share != null) return (token: share.group(1), hash: null);
    final hash = RegExp(r'(0x)?[0-9a-fA-F]{64}').firstMatch(text);
    if (hash != null) return (token: null, hash: hash.group(0)!.toLowerCase().startsWith('0x') ? hash.group(0)! : '0x${hash.group(0)}');
    return (token: null, hash: null);
  }
}

class AiRepository {
  AiRepository(this._api, this._prefs);
  final ApiClient _api;
  final PrefsService _prefs;

  Future<SkillAnalysis> summary(int diplomaId, String lang, {bool refresh = false}) async => SkillAnalysis(
      (await _api.get('/api/ai/diplomas/$diplomaId/summary', query: {'lang': lang, if (refresh) 'refresh': 'true'}) as Map).cast<String, dynamic>());

  Future<SkillAnalysis> sharedSummary(String token, String lang) async =>
      SkillAnalysis((await _api.get('/api/ai/share/$token/summary', query: {'lang': lang}) as Map).cast<String, dynamic>());

  Future<SearchResponse> search(String query, String lang) async {
    await _prefs.addRecentSearch(query);
    return SearchResponse((await _api.post('/api/ai/search', {'query': query, 'lang': lang}) as Map).cast<String, dynamic>());
  }

  Future<List<String>> examples(String lang) async =>
      ((await _api.get('/api/ai/examples', query: {'lang': lang})) as List).map((e) => '$e').toList();

  List<String> get recentSearches => _prefs.recentSearches;
}

class SystemRepository {
  SystemRepository(this._api);
  final ApiClient _api;
  Future<Map<String, dynamic>> status() async => (await _api.get('/api/system/status') as Map).cast<String, dynamic>();
}
