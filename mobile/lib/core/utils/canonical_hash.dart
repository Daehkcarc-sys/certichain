import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Recomputes the diploma fingerprint ON THE PHONE, exactly like the backend:
/// JSON with keys sorted recursively, no spaces, UTF-8, then SHA-256.
/// This is what makes verification trustless: nobody has to trust our server's word.
String canonicalJson(Object? value) => jsonEncode(_sort(value));

Object? _sort(Object? v) {
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort();
    return {for (final k in keys) k: _sort(v[k])};
  }
  if (v is List) return v.map(_sort).toList();
  return v;
}

String fingerprint(Map<String, dynamic> document) =>
    '0x${sha256.convert(utf8.encode(canonicalJson(document)))}';

/// Number of hexadecimal characters that differ between two hashes (avalanche effect demo).
int hexDistance(String a, String b) {
  var n = 0;
  for (var i = 0; i < a.length && i < b.length; i++) {
    if (a[i] != b[i]) n++;
  }
  return n;
}
