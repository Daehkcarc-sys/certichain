// Data models. Each one keeps the raw JSON map and exposes typed getters,
// which keeps parsing simple and tolerant to new fields from the API.

double _d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
String _s(Object? v) => v?.toString() ?? '';
List<Map<String, dynamic>> _maps(Object? v) => (v as List? ?? const []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();

class AppUser {
  AppUser(this.json);
  final Map<String, dynamic> json;
  int get id => json['id'] as int;
  String get email => _s(json['email']);
  String get fullName => _s(json['fullName']);
  String get role => _s(json['role']);
  String get companyName => _s(json['companyName']);
  String get headline => _s(json['headline']);
  bool get openToWork => json['openToWork'] == true;
  Map<String, dynamic>? get university => (json['university'] as Map?)?.cast<String, dynamic>();
  String get firstName => fullName.split(' ').first;
}

class University {
  University(this.json);
  final Map<String, dynamic> json;
  String get code => _s(json['code']);
  String get name => _s(json['name']);
  String get city => _s(json['city']);
  String get colorHex => _s(json['color']).isEmpty ? '#1B3A6B' : _s(json['color']);
}

class Course {
  Course(this.json);
  final Map<String, dynamic> json;
  String get name => _s(json['name']);
  double? get grade => json['grade'] == null ? null : _d(json['grade']);
  int? get credits => json['credits'] as int?;
}

class Diploma {
  Diploma(this.json);
  final Map<String, dynamic> json;
  int get id => json['id'] as int;
  String get publicId => _s(json['publicId']);
  String get studentName => _s(json['studentName']);
  String get title => _s(json['title']);
  String get level => _s(json['level']);
  String get field => _s(json['field']);
  String get specialization => _s(json['specialization']);
  String get mention => _s(json['mention']);
  double get gpa => _d(json['gpa']);
  String get graduationDate => _s(json['graduationDate']);
  String get issuedAt => _s(json['issuedAt']);
  List<Course> get courses => _maps(json['courses']).map(Course.new).toList();
  List<String> get projects => (json['projects'] as List? ?? const []).map((e) => '$e').toList();
  University get university => University((json['university'] as Map? ?? {}).cast<String, dynamic>());
  String get documentHash => _s(json['documentHash']);
  String get txHash => _s(json['txHash']);
  int get blockNumber => (json['blockNumber'] as num?)?.toInt() ?? 0;
  String get network => _s(json['network']);
  bool get revoked => json['revoked'] == true;
  int get verificationCount => (json['verificationCount'] as num?)?.toInt() ?? 0;
  String get year => graduationDate.length >= 4 ? graduationDate.substring(0, 4) : graduationDate;
}

class CheckItem {
  CheckItem(this.json);
  final Map<String, dynamic> json;
  String get key => _s(json['key']);
  bool get ok => json['ok'] == true;
  String get label => _s(json['label']);
  String get detail => _s(json['detail']);
}

class VerificationResult {
  VerificationResult(this.json, {this.shareToken});
  final Map<String, dynamic> json;
  final String? shareToken;
  String get verdict => _s(json['verdict']);
  String get verdictText => _s(json['verdictText']);
  bool get isAuthentic => verdict == 'authentic';
  List<CheckItem> get checks => _maps(json['checks']).map(CheckItem.new).toList();
  List<Map<String, dynamic>> get changes => _maps(json['changes']);
  String get documentHash => _s(json['documentHash']);
  Diploma? get diploma => json['diploma'] == null ? null : Diploma((json['diploma'] as Map).cast<String, dynamic>());
  Map<String, dynamic> get chain => (json['chain'] as Map? ?? {}).cast<String, dynamic>();
  bool get simulated => chain['simulated'] == true;
  String get verifiedAt => _s(json['verifiedAt']);
}

class SkillAnalysis {
  SkillAnalysis(this.json);
  final Map<String, dynamic> json;
  String get provider => _s(json['provider']);
  bool get usedLlm => provider != 'rules';
  String get summary => _s(json['summary']);
  List<Map<String, dynamic>> get categories => _maps(json['categories']);
  List<Map<String, dynamic>> get skills => _maps(json['skills']);
  List<String> get jobTitles => (json['jobTitles'] as List? ?? const []).map((e) => '$e').toList();
  List<String> get highlights => (json['highlights'] as List? ?? const []).map((e) => '$e').toList();
}

class Candidate {
  Candidate(this.json);
  final Map<String, dynamic> json;
  int get studentId => json['studentId'] as int;
  String get name => _s(json['name']);
  String get email => _s(json['email']);
  String get headline => _s(json['headline']);
  String get city => _s(json['city']);
  int get score => (json['score'] as num?)?.toInt() ?? 0;
  String get explanation => _s(json['explanation']);
  List<Map<String, dynamic>> get matched => _maps(json['matched']);
  Map<String, dynamic> get diploma => (json['diploma'] as Map? ?? {}).cast<String, dynamic>();
}

class SearchResponse {
  SearchResponse(this.json);
  final Map<String, dynamic> json;
  List<Candidate> get results => _maps(json['results']).map(Candidate.new).toList();
  Map<String, dynamic> get criteria => (json['criteria'] as Map? ?? {}).cast<String, dynamic>();
  List<String> get skillLabels => _maps(criteria['skills']).map((e) => _s(e['label'])).toList();
  int get searchedProfiles => (json['searchedProfiles'] as num?)?.toInt() ?? 0;
  String get similarity => _s(json['similarity']);
}

class ShareLink {
  ShareLink(this.json);
  final Map<String, dynamic> json;
  String get token => _s(json['token']);
  String get url => _s(json['url']);
  String get label => _s(json['label']);
  String get diploma => _s(json['diploma']);
  String get diplomaTitle => _s(json['diplomaTitle']);
  int get views => (json['views'] as num?)?.toInt() ?? 0;
  String get expiresAt => _s(json['expiresAt']);
  bool get active => json['active'] != false;
  String get qrPngBase64 => _s(json['qrPngBase64']);
}
