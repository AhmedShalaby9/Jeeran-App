import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:jeeran_flutter/core/services/ad_consent.dart';
import 'package:jeeran_flutter/core/services/jeeran_meta.dart';
import 'package:jeeran_flutter/core/storage/app_storage.dart';
import 'package:jeeran_flutter/features/consent/ad_consent_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  var status = TrackingStatus.notDetermined;
  var answer = TrackingStatus.authorized;
  var prompts = 0;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
    // in memory: file writes never finish inside testWidgets' fake clock
    await Hive.openBox('jeeran_prefs', bytes: Uint8List(0));
    AdConsent.readStatus = () async => status;
    AdConsent.askApple = () async {
      prompts++;
      return status = answer;
    };
  });

  setUp(() async {
    await Hive.box('jeeran_prefs').clear();
    status = TrackingStatus.notDetermined;
    answer = TrackingStatus.authorized;
    prompts = 0;
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('Android', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);

    test('asks a new install and a signed-in person who updated', () async {
      expect(await AdConsent.shouldAsk(), isTrue);
      await AppStorage.setFirstTimeUser(false);
      await AppStorage.saveAuthTokens(token: 't');
      expect(await AdConsent.shouldAsk(), isTrue);
      expect(await AdConsent.isAllowed(), isFalse);
    });

    test('asks nobody twice, whatever they said', () async {
      await AdConsent.decline();
      expect(await AdConsent.shouldAsk(), isFalse);
      expect(await AdConsent.isAllowed(), isFalse);
      await AdConsent.accept();
      expect(await AdConsent.shouldAsk(), isFalse);
      expect(await AdConsent.isAllowed(), isTrue);
      expect(prompts, 0);
    });
  });

  group('iPhone', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);

    test("Apple's answer is the answer", () async {
      expect(await AdConsent.shouldAsk(), isTrue);
      expect(await AdConsent.accept(), isTrue);
      expect(await AdConsent.mayUseAdvertisingId(), isTrue);
      expect(await AdConsent.shouldAsk(), isFalse);

      // turned off later in iPhone Settings
      status = TrackingStatus.denied;
      expect(await AdConsent.isAllowed(), isFalse);
      expect(await AdConsent.shouldAsk(), isFalse);
    });

    test('a refusal is stored', () async {
      answer = TrackingStatus.denied;
      expect(await AdConsent.accept(), isFalse);
      expect(AppStorage.marketingConsentChoice, isFalse);
      expect(await AdConsent.accept(), isFalse);
      expect(prompts, 1);
    });

    test('asks again when the prompt never appeared', () async {
      answer = TrackingStatus.notDetermined;
      expect(await AdConsent.accept(), isFalse);
      expect(await AdConsent.shouldAsk(), isTrue);
    });

    test('someone who agreed before the prompt existed is asked', () async {
      await AppStorage.setMarketingConsent(true);
      expect(await AdConsent.shouldAsk(), isTrue);
      expect(await AdConsent.mayUseAdvertisingId(), isFalse);
    });
  });

  test('the advertising ID is set before Meta hears of the app', () async {
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('flutter.oddbit.id/facebook_app_events');
    messenger.setMockMethodCallHandler(channel, (c) async {
      calls.add(
        c.method == 'setAdvertiserIdCollectionEnabled'
            ? '${c.method} ${c.arguments}'
            : c.method,
      );
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );

    await JeeranMeta.instance.setAllowed(false);
    await JeeranMeta.instance.searched();
    expect(calls, isEmpty);

    await JeeranMeta.instance.setAllowed(true);
    expect(calls, [
      'initializeSdk',
      'setAdvertiserIdCollectionEnabled true',
      'activateApp',
    ]);

    await JeeranMeta.instance.setAllowed(false);
    await JeeranMeta.instance.searched();
    expect(calls.skip(3), ['setAdvertiserIdCollectionEnabled false']);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    for (final platform in const [TargetPlatform.android, TargetPlatform.iOS]) {
      testWidgets('screen in ${locale.languageCode} on ${platform.name}', (
        tester,
      ) async {
        rootBundle.clear(); // a cached load belongs to the previous test
        debugDefaultTargetPlatformOverride = platform;
        tester.view.physicalSize = const Size(320 * 2, 568 * 2);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        // shown once translations are in, so the font download never gets real time to fail
        final shown = ValueNotifier(false);
        await tester.pumpWidget(
          EasyLocalization(
            supportedLocales: const [Locale('en'), Locale('ar')],
            path: 'assets/translations',
            fallbackLocale: const Locale('en'),
            startLocale: locale,
            saveLocale: false,
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                home: ValueListenableBuilder(
                  valueListenable: shown,
                  builder: (_, on, _) => on
                      ? AdConsentPage(next: (_) => const Text('home'))
                      : const SizedBox(),
                ),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
        await tester.pump();
        shown.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        expect(find.text('ad_consent.title'.tr()), findsOneWidget);

        final ios = platform == TargetPlatform.iOS;
        // Apple allows no way out before its own prompt
        expect(
          find.text('ad_consent.not_now'.tr()),
          ios ? findsNothing : findsOneWidget,
        );
        await tester.tap(
          find.text((ios ? 'ad_consent.continue' : 'ad_consent.not_now').tr()),
        );
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        expect(find.text('home'), findsOneWidget);
        expect(AppStorage.marketingConsentChoice, ios);
        expect(prompts, ios ? 1 : 0);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
