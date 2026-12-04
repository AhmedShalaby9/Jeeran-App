import '../network/api_client.dart';
import '../network/api_endpoints.dart';

class AppSettings {
  final String? minVersionIos;
  final String? minVersionAndroid;
  final String? appStoreUrl;
  final String? googlePlayUrl;
  final String? termsEn;
  final String? termsAr;
  final String? privacyEn;
  final String? privacyAr;
  final String? aboutUsEn;
  final String? aboutUsAr;
  final String? adGenerationPrice;
  final int? adGenerationTrials;
  final bool inReview;
  final bool promoAiAdsVisible;
  final bool promoSellerVisible;
  final int promoAiAdsOrder;
  final int promoSellerOrder;
  final String? aiGuideVideoUrl;
  final bool aiGuideVideoVisible;
  final String? contactPhone;
  final String? whatsappNumber;

  /// The Mapbox public token, kept on the server and served by the settings API.
  final String? mapboxToken;

  /// True on environments with a static login code: the app skips the reCAPTCHA step.
  final bool otpTestMode;

  /// Remote kill switch for the HTTP inspector (Alice) — set in the dashboard, not the build.
  final bool networkInspectorEnabled;

  /// An admin-authored HTML announcement shown over the Home tab, once per app session.
  final String? homePopupHtml;
  final bool homePopupVisible;

  const AppSettings({
    this.minVersionIos,
    this.minVersionAndroid,
    this.appStoreUrl,
    this.googlePlayUrl,
    this.termsEn,
    this.termsAr,
    this.privacyEn,
    this.privacyAr,
    this.aboutUsEn,
    this.aboutUsAr,
    this.adGenerationPrice,
    this.adGenerationTrials,
    this.inReview = false,
    this.promoAiAdsVisible = true,
    this.promoSellerVisible = true,
    this.promoAiAdsOrder = 1,
    this.promoSellerOrder = 2,
    this.aiGuideVideoUrl,
    this.aiGuideVideoVisible = false,
    this.contactPhone,
    this.whatsappNumber,
    this.mapboxToken,
    this.otpTestMode = false,
    this.networkInspectorEnabled = false,
    this.homePopupHtml,
    this.homePopupVisible = false,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
        minVersionIos: json['min_version_ios'] as String?,
        minVersionAndroid: json['min_version_android'] as String?,
        appStoreUrl: json['app_store_url'] as String?,
        googlePlayUrl: json['google_play_url'] as String?,
        termsEn: json['terms_en'] as String?,
        termsAr: json['terms_ar'] as String?,
        privacyEn: json['privacy_policy_en'] as String?,
        privacyAr: json['privacy_policy_ar'] as String?,
        aboutUsEn: json['about_us_en'] as String?,
        aboutUsAr: json['about_us_ar'] as String?,
        adGenerationPrice: json['ad_generation_price'] as String?,
        adGenerationTrials: json['ad_generation_trials'] as int?,
        inReview: (json['in_review'] as bool?) ?? false,
        promoAiAdsVisible: (json['promo_ai_ads_visible'] as bool?) ?? true,
        promoSellerVisible: (json['promo_seller_visible'] as bool?) ?? true,
        promoAiAdsOrder: (json['promo_ai_ads_order'] as int?) ?? 1,
        promoSellerOrder: (json['promo_seller_order'] as int?) ?? 2,
        aiGuideVideoUrl: json['ai_guide_video_url'] as String?,
        aiGuideVideoVisible: (json['ai_guide_video_visible'] as bool?) ?? false,
        contactPhone: json['contact_phone'] as String?,
        whatsappNumber: json['whatsapp_number'] as String?,
        mapboxToken: json['mapbox_token'] as String?,
        otpTestMode: json['otp_test_mode'] == true,
        networkInspectorEnabled: json['network_inspector_enabled'] == true,
        homePopupHtml: json['home_popup_html'] as String?,
        homePopupVisible: json['home_popup_visible'] == true,
      );
}

class AppSettingsService {
  AppSettingsService._();
  static final instance = AppSettingsService._();

  AppSettings? settings;

  Future<void> fetch(ApiClient client) async {
    try {
      final response = await client.get(ApiEndpoints.appSettings);
      if (response.statusCode == 200) {
        final body = response.data as Map<String, dynamic>;
        final data = body['data'] as Map<String, dynamic>?;
        if (data != null) settings = AppSettings.fromJson(data);
      }
    } catch (_) {
      // Non-critical — app continues with null settings if offline or error.
    }
  }

  bool get inReview => settings?.inReview ?? false;

  bool get otpTestMode => settings?.otpTestMode ?? false;

  bool get networkInspectorEnabled => settings?.networkInspectorEnabled ?? false;

  /// The Home popup's HTML, or null while it's off or empty — nothing to show either way.
  String? get homePopupHtml {
    final s = settings;
    if (s == null || !s.homePopupVisible) return null;
    final html = s.homePopupHtml?.trim();
    return (html == null || html.isEmpty) ? null : html;
  }

  /// The token the map screens use: only what the server sends (empty until the settings have loaded).
  /// It is never kept in the app's code, its files or its build settings.
  String get mapboxToken => settings?.mapboxToken?.trim() ?? '';

  /// The number every "Call us" button dials; null/empty hides those buttons.
  String? get contactPhone {
    final p = settings?.contactPhone?.trim();
    return (p == null || p.isEmpty) ? null : p;
  }

  /// Number used by every WhatsApp button, from the dashboard `whatsapp_number` setting.
  /// Falls back to the number shipped with the app when the API has none (or is unreachable).
  static const _fallbackWhatsapp = '201005464855';

  /// Digits only (no +, spaces or dashes), ready for `wa.me/<digits>`.
  String get whatsappDigits {
    final d = (settings?.whatsappNumber ?? '').replaceAll(RegExp(r'\D'), '');
    return d.isEmpty ? _fallbackWhatsapp : d;
  }

  /// Human-readable form, e.g. `+201155464666`.
  String get whatsappDisplay => '+$whatsappDigits';

  /// The privacy policy, falling back to the terms text while none has been written.
  String? privacy(String locale) {
    final p = locale == 'ar' ? settings?.privacyAr : settings?.privacyEn;
    return (p == null || p.trim().isEmpty) ? terms(locale) : p;
  }

  String? terms(String locale) =>
      locale == 'ar' ? settings?.termsAr : settings?.termsEn;

  String? about(String locale) =>
      locale == 'ar' ? settings?.aboutUsAr : settings?.aboutUsEn;

  /// Returns the visible promo banner types sorted by their configured order.
  /// Each entry is either `'ai_ads'` or `'seller'`.
  List<String> get promoBannersOrdered {
    final s = settings;
    final entries = <(int, String)>[];
    if (s == null || s.promoAiAdsVisible) {
      entries.add((s?.promoAiAdsOrder ?? 1, 'ai_ads'));
    }
    if (s == null || s.promoSellerVisible) {
      entries.add((s?.promoSellerOrder ?? 2, 'seller'));
    }
    entries.sort((a, b) => a.$1.compareTo(b.$1));
    return entries.map((e) => e.$2).toList();
  }
}
