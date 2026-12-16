import 'dart:convert';

import 'package:certichain/core/utils/canonical_hash.dart';
import 'package:certichain/data/repositories/repositories.dart';
import 'package:flutter_test/flutter_test.dart';

/// Document and hash produced by the Python backend (app/services/hashing.py).
/// If the phone and the server ever disagree on one byte, this test fails.
const _backendJson = '''
{"schema": "certichain/diploma/v1", "id": "ENSI-2026-0001", "university": {"code": "ENSI", "name": "ENSI - Universite de la Manouba"}, "student": {"fullName": "Amine Essid", "email": "amine.essid@ensi.certichain.tn"}, "degree": {"title": "Diplôme National d'Ingénieur en Informatique", "level": "Ingénieur", "field": "Génie logiciel", "specialization": "IA & Sécurité", "mention": "Très Bien", "gpa": "16.40", "graduationDate": "2026-07-10"}, "courses": [{"name": "Développement Mobile", "grade": "17.00", "credits": "4"}, {"name": "Blockchain", "grade": "18.25", "credits": "3"}], "projects": ["CertiChain « diplômes »"], "issuedAt": "2026-07-12T09:00:00Z", "salt": "a1b2c3"}
''';
const _backendHash = '0x19795721fe3d5a7fbe34d7613227c13b7d95a054a17628dae04a1c6d3d83a5ae';

void main() {
  group('canonical hash', () {
    test('matches the backend byte for byte', () {
      final doc = jsonDecode(_backendJson) as Map<String, dynamic>;
      expect(fingerprint(doc), _backendHash);
    });

    test('key order does not matter', () {
      expect(canonicalJson({'b': 1, 'a': {'d': 2, 'c': 3}}), '{"a":{"c":3,"d":2},"b":1}');
    });

    test('changing one letter changes the whole hash (avalanche effect)', () {
      final doc = jsonDecode(_backendJson) as Map<String, dynamic>;
      (doc['degree'] as Map)['mention'] = 'Tres Bien';
      final forged = fingerprint(doc);
      expect(forged, isNot(_backendHash));
      expect(hexDistance(forged, _backendHash), greaterThan(40));
    });
  });

  group('QR parsing', () {
    test('share link', () {
      final r = VerifyRepository.parse('http://192.168.1.10:8000/v/AbC123_xyz-9');
      expect(r.token, 'AbC123_xyz-9');
      expect(r.hash, isNull);
    });

    test('deep link', () {
      expect(VerifyRepository.parse('certichain://app/v/tok3n_42').token, 'tok3n_42');
    });

    test('raw hash with or without 0x', () {
      final h = '19795721fe3d5a7fbe34d7613227c13b7d95a054a17628dae04a1c6d3d83a5ae';
      expect(VerifyRepository.parse(h).hash, isNotNull);
      expect(VerifyRepository.parse('0x$h').hash, isNotNull);
    });

    test('garbage', () {
      final r = VerifyRepository.parse('hello world');
      expect(r.token, isNull);
      expect(r.hash, isNull);
    });
  });
}
