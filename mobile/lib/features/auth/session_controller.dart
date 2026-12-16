import 'package:material_ui/material_ui.dart';

import '../../data/models/models.dart';
import '../../data/repositories/repositories.dart';

/// Global session state (who is logged in). go_router listens to it to redirect.
class SessionController extends ChangeNotifier {
  SessionController(this._auth) : _user = _auth.currentUser;
  final AuthRepository _auth;
  AppUser? _user;

  AppUser? get user => _user;
  bool get loggedIn => _user != null;

  Future<void> login(String email, String password) async {
    _user = await _auth.login(email, password);
    notifyListeners();
  }

  void refreshFromPrefs() {
    _user = _auth.currentUser;
    notifyListeners();
  }

  Future<void> logout() async {
    await _auth.logout();
    _user = null;
    notifyListeners();
  }

  String homeFor(AppUser u) => switch (u.role) {
        'university' => '/university',
        'company' => '/company',
        _ => '/student',
      };
}
