import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Bridge to the Kotlin code in android/app/src/main/kotlin (MainActivity.kt).
/// It shows the course concepts natively: implicit intents (share, e-mail, view),
/// an explicit intent towards a native Activity with a result, and SQLiteOpenHelper.
class NativeBridge {
  static const _channel = MethodChannel('tn.ensi.certichain/native');

  bool get available => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Implicit intent ACTION_SEND wrapped in a chooser.
  Future<bool> shareText(String text, {String subject = 'CertiChain'}) => _call('shareText', {'text': text, 'subject': subject});

  /// Implicit intent ACTION_SENDTO with a mailto: URI.
  Future<bool> sendEmail(String to, String subject, String body) =>
      _call('sendEmail', {'to': to, 'subject': subject, 'body': body});

  /// Implicit intent ACTION_VIEW (browser, block explorer...).
  Future<bool> openUrl(String url) => _call('openUrl', {'url': url});

  /// Insert a row with ContentValues in the native SQLite database (HistoryDbHelper).
  Future<bool> logVerification(Map<String, Object?> row) => _call('logVerification', row);

  /// Explicit intent + startActivityForResult towards VerificationHistoryActivity.
  /// Returns the share token or hash the user tapped, or null.
  Future<Map<String, String>?> openHistory(String title) async {
    if (!available) return null;
    final r = await _channel.invokeMapMethod<String, String>('openHistory', {'title': title});
    return r;
  }

  /// Tâche L2 : intent explicite vers AboutActivity (avec l'adresse du serveur en extra).
  Future<bool> openAbout(String server) => _call('openAbout', {'server': server});

  Future<bool> _call(String method, Map<String, Object?> args) async {
    if (!available) return false;
    try {
      return await _channel.invokeMethod<bool>(method, args) ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
