import 'package:certichain/app.dart';
import 'package:certichain/core/l10n/strings.dart';
import 'package:certichain/data/services/native_bridge.dart';
import 'package:certichain/data/services/prefs_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('L1: SharedPreferences', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('first launch has not completed onboarding', () async {
      final prefs = await PrefsService.create();
      expect(prefs.onboardingDone, isFalse);
    });

    test('completion is persisted in SharedPreferences', () async {
      final prefs = await PrefsService.create();
      await prefs.setOnboardingDone();
      final stored = await SharedPreferences.getInstance();
      await stored.reload();
      expect(stored.getBool('onboarding_done'), isTrue);
      expect((await PrefsService.create()).onboardingDone, isTrue);
    });

    test('English is saved and onboarding strings are translated', () async {
      final prefs = await PrefsService.create();
      final locale = LocaleController(prefs);
      addTearDown(locale.dispose);
      expect(locale.t('onb.next'), 'Suivant');
      await locale.setLang('en');
      expect(locale.t('onb.next'), 'Next');
      expect(locale.t('onb.start'), 'Get started');
      expect((await PrefsService.create()).language, 'en');
    });
  });

  group('L1: route guard', () {
    test('first launch redirects to onboarding', () {
      expect(onboardingRedirect(onboardingDone: false, location: '/login'), '/onboarding');
      expect(onboardingRedirect(onboardingDone: false, location: '/onboarding'), isNull);
    });

    test('completed onboarding cannot reappear via its route', () {
      expect(onboardingRedirect(onboardingDone: true, location: '/login'), isNull);
      expect(onboardingRedirect(onboardingDone: true, location: '/onboarding'), '/login');
    });

    test('verification links remain public before and after onboarding', () {
      for (final done in [false, true]) {
        expect(onboardingRedirect(onboardingDone: done, location: '/v/token123'), isNull);
        expect(onboardingRedirect(onboardingDone: done, location: '/verify/hash/abc'), isNull);
      }
    });
  });

  group('L2: native About bridge', () {
    const channel = MethodChannel('tn.ensi.certichain/native');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    setUp(() {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
    });
    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    });

    test('sends openAbout with the configured server address', () async {
      MethodCall? received;
      messenger.setMockMethodCallHandler(channel, (call) async {
        received = call;
        return true;
      });
      expect(await NativeBridge().openAbout('http://10.0.2.2:8000'), isTrue);
      expect(received?.method, 'openAbout');
      expect(received?.arguments, {'server': 'http://10.0.2.2:8000'});
    });

    test('native error returns false to the Flutter settings screen', () async {
      messenger.setMockMethodCallHandler(channel, (_) async {
        throw PlatformException(code: 'unavailable');
      });
      expect(await NativeBridge().openAbout('http://10.0.2.2:8000'), isFalse);
    });
  });
}
