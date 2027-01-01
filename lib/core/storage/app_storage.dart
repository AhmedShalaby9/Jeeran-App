import 'package:hive_flutter/hive_flutter.dart';

class AppStorage {
  static const String _boxName = 'jeeran_prefs';
  static const String _keyFirstTimeUser = 'is_first_time_user';
  static const String _keyAuthToken = 'auth_token';
  static const String _keyRefreshToken = 'refresh_token';
  static const String _keyUserId = 'user_id';
  static const String _keyUserName = 'user_name';
  static const String _keyUserType = 'user_type';
  static const String _keyLanguage = 'language';
  static const String _keyLastFcmToken = 'last_fcm_token';
  static const String _keyInstallDeviceId = 'install_device_id';
  static const String _keyMarketingConsent = 'marketing_consent';

  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox(_boxName);
  }

  static Box get _box => Hive.box(_boxName);

  /// Opt-in for ad-measurement tracking (Meta App Events). Off until the person agrees, on the
  /// consent screen or in Notification Settings. See AdConsent.
  static bool get marketingConsent => marketingConsentChoice ?? false;

  /// The answer itself; null while the person has never been asked.
  static bool? get marketingConsentChoice =>
      _box.get(_keyMarketingConsent) as bool?;

  static Future<void> setMarketingConsent(bool value) =>
      _box.put(_keyMarketingConsent, value);

  // Onboarding
  static bool get isFirstTimeUser =>
      _box.get(_keyFirstTimeUser, defaultValue: true) as bool;

  static Future<void> setFirstTimeUser(bool value) =>
      _box.put(_keyFirstTimeUser, value);

  // Auth
  static String? get authToken => _box.get(_keyAuthToken) as String?;

  static String? get refreshToken => _box.get(_keyRefreshToken) as String?;

  static int? get userId => _box.get(_keyUserId) as int?;

  static String? get userName => _box.get(_keyUserName) as String?;

  static String? get userType => _box.get(_keyUserType) as String?;

  /// Convenience — a signed-in customer (there are no separate buyers and sellers any more: customers browse, buy and list).
  /// Older sessions stored 'buyer' or 'seller'; those are customers too.
  static bool get isCustomer => userType != null && !isAdmin;

  /// Who may list a property: customers and admins.
  static bool get canList => userType != null;

  /// Convenience — true when the stored user type is 'admin' or 'super_admin'.
  static bool get isAdmin {
    final type = userType;
    return type == 'admin' || type == 'super_admin';
  }

  static Future<void> saveAuthTokens({
    required String token,
    String? refreshToken,
    int? userId,
    String? userName,
    String? userType,
  }) async {
    await _box.put(_keyAuthToken, token);
    if (refreshToken != null) await _box.put(_keyRefreshToken, refreshToken);
    if (userId != null) await _box.put(_keyUserId, userId);
    if (userName != null) await _box.put(_keyUserName, userName);
    if (userType != null) await _box.put(_keyUserType, userType);
  }

  static Future<void> saveUserName(String name) => _box.put(_keyUserName, name);

  static Future<void> saveUserType(String type) => _box.put(_keyUserType, type);

  /// Overwrite only the fields that are non-null — call this after every
  /// successful /auth/me response to keep local state in sync with the server.
  static Future<void> saveUserProfile({
    String? userName,
    String? userType,
    int? userId,
  }) async {
    if (userName != null) await _box.put(_keyUserName, userName);
    if (userType != null) await _box.put(_keyUserType, userType);
    if (userId != null) await _box.put(_keyUserId, userId);
  }

  static Future<void> clearAuth() async {
    await _box.delete(_keyAuthToken);
    await _box.delete(_keyRefreshToken);
    await _box.delete(_keyUserId);
    await _box.delete(_keyUserName);
    await _box.delete(_keyUserType);
  }

  static bool get isLoggedIn => authToken != null;

  // FCM token registration cache
  static String? get lastFcmToken => _box.get(_keyLastFcmToken) as String?;
  static Future<void> saveLastFcmToken(String token) =>
      _box.put(_keyLastFcmToken, token);

  // Android install id (see core/utils/device_id.dart) — generated once, kept for as
  // long as the app stays installed. Resets on uninstall, same as identifierForVendor on iOS.
  static String? get installDeviceId =>
      _box.get(_keyInstallDeviceId) as String?;
  static Future<void> setInstallDeviceId(String id) =>
      _box.put(_keyInstallDeviceId, id);

  // AI Ad guide video
  static const String _keyAiAdGuideViewed = 'ai_ad_guide_viewed';

  static bool get aiAdGuideViewed =>
      _box.get(_keyAiAdGuideViewed, defaultValue: false) as bool;

  static Future<void> setAiAdGuideViewed(bool value) =>
      _box.put(_keyAiAdGuideViewed, value);

  // Language
  /// A half-finished "List a property" draft (JSON), kept on this phone only.
  static String? get listingDraft => _box.get('listing_draft_v1') as String?;
  static Future<void> setListingDraft(String? json) => json == null
      ? _box.delete('listing_draft_v1')
      : _box.put('listing_draft_v1', json);

  static String? get language => _box.get(_keyLanguage) as String?;

  static Future<void> setLanguage(String value) =>
      _box.put(_keyLanguage, value);
}
