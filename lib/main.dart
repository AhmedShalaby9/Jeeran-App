import 'core/services/ad_consent.dart';
import 'core/services/jeeran_meta.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'core/config/app_config.dart';
import 'core/di/injection_container.dart' as di;
import 'core/debug/network_inspector.dart';
import 'core/di/injection_container.dart';
import 'core/navigation/app_navigator.dart';
import 'core/observers/app_bloc_observer.dart';
import 'core/services/notification_service.dart';
import 'core/storage/app_storage.dart';
import 'core/utils/app_colors.dart';
import 'core/utils/app_strings.dart';
import 'core/utils/device_id.dart';
import 'core/widgets/jv2.dart';
import 'features/notifications/domain/repositories/notification_repository.dart';
import 'features/splash/presentation/pages/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppConfig.setEnvironment(AppEnvironment.production);
  await AppStorage.init();
  if (kDebugMode && const bool.fromEnvironment('JEERAN_META_TEST_CONSENT')) {
    // Opted-in internal test devices only — bypasses the real consent switch.
    await JeeranMeta.instance.setAllowed(true);
  } else {
    await JeeranMeta.instance.setAllowed(await AdConsent.isAllowed());
  }
  if (AppStorage.isLoggedIn && AppStorage.userId != null) {
    Sentry.configureScope(
      (scope) => scope.setUser(SentryUser(id: '${AppStorage.userId}')),
    );
  }
  NotificationService.instance.init().catchError(
    (e) => debugPrint('[FCM] NotificationService init failed: $e'),
  );
  await EasyLocalization.ensureInitialized();
  await di.init();
  Bloc.observer = AppBlocObserver();
  _registerFcmToken().catchError(
    (e) => debugPrint('FCM registration failed: $e'),
  );
  await SentryFlutter.init(
    (options) {
      options.dsn =
          'https://a66054ec3e695498fa422ca808af06c7@o4512397080854528.ingest.de.sentry.io/4512397085507664';
      options.environment = AppConfig.isProduction ? 'production' : 'staging';
      options.tracesSampleRate = 1.0;
      options.sendDefaultPii = false;
    },
    appRunner: () => runApp(
      EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('ar')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        startLocale: AppStorage.language != null
            ? Locale(AppStorage.language!)
            : const Locale('en'),
        child: const JeeranApp(),
      ),
    ),
  );
}

Future<void> _registerFcmToken() async {
  if (!AppStorage.isLoggedIn) {
    debugPrint('[FCM reg] not logged in — skipping startup registration');
    return;
  }
  await NotificationService.instance.ready;
  debugPrint('[FCM reg] _registerFcmToken: starting');
  final token = await NotificationService.instance.getToken();
  if (token == null) {
    debugPrint('[FCM reg] token is null — skipping');
    return;
  }
  // Skip if this exact token was already registered
  if (AppStorage.lastFcmToken == token) {
    debugPrint('[FCM reg] same token already registered — skipping');
    return;
  }
  String deviceId;
  final platform = Platform.isAndroid ? 'android' : 'ios';
  try {
    deviceId = await DeviceId.get();
    debugPrint('[FCM reg] platform=$platform  deviceId=$deviceId');
  } catch (e, st) {
    debugPrint('[FCM reg] deviceInfo FAILED: $e — skipping');
    Sentry.captureException(e, stackTrace: st);
    return;
  }
  if (deviceId.isEmpty) {
    debugPrint('[FCM reg] deviceId is empty — skipping');
    return;
  }
  final result = await sl<NotificationRepository>().registerFcmToken(
    token: token,
    deviceId: deviceId,
    platform: platform,
  );
  result.fold(
    (failure) {
      debugPrint('[FCM reg] API FAILED: $failure');
      Sentry.captureMessage(
        'FCM token registration failed: $failure',
        level: SentryLevel.warning,
      );
    },
    (_) {
      debugPrint('[FCM reg] API success — token saved');
      AppStorage.saveLastFcmToken(token);
    },
  );
}

class JeeranApp extends StatelessWidget {
  const JeeranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppStrings.appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      theme: _buildTheme(context),
      builder: (context, child) => NetworkInspector.wrap(child),
      home: const SplashScreen(),
    );
  }

  ThemeData _buildTheme(BuildContext context) {
    final isArabic = context.locale.languageCode == 'ar';
    final textTheme = isArabic
        ? GoogleFonts.cairoTextTheme()
        : GoogleFonts.ubuntuTextTheme();

    return ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
      useMaterial3: true,
      textTheme: textTheme,
      fontFamily: isArabic ? 'Cairo' : 'Ubuntu',
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge?.copyWith(
          color: AppColors.onBackground,
          fontWeight: FontWeight.bold,
          fontSize: 17,
        ),
        iconTheme: const IconThemeData(color: AppColors.onBackground),
      ),
      // Every text field follows the v2 design: white box, 1px line, 14px corners, navy when focused.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: JV2.surface,
        hintStyle: const TextStyle(color: JV2.inkMute, fontSize: 15),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: JV2.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: JV2.line),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: JV2.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: JV2.navy, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: JV2.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: JV2.danger, width: 1.5),
        ),
      ),
    );
  }
}
