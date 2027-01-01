import 'package:app_tracking_transparency/app_tracking_transparency.dart';
import 'package:flutter/foundation.dart';

import '../storage/app_storage.dart';

/// The person's answer to "may we measure our ads?". Nothing reaches Meta before a yes.
///
/// On iPhone, Apple's tracking prompt is the question: its answer is the answer.
/// On Android our own screen asks.
class AdConsent {
  AdConsent._();

  @visibleForTesting
  static Future<TrackingStatus> Function() readStatus = () =>
      AppTrackingTransparency.trackingAuthorizationStatus;

  @visibleForTesting
  static Future<TrackingStatus> Function() askApple =
      AppTrackingTransparency.requestTrackingAuthorization;

  static bool get usesApplePrompt =>
      defaultTargetPlatform == TargetPlatform.iOS;

  /// Whether to show the consent screen: to new installs and to people who updated alike, until
  /// they answer. Someone who already said no, here or in Notification Settings, isn't asked again.
  static Future<bool> shouldAsk() async {
    final choice = AppStorage.marketingConsentChoice;
    if (!usesApplePrompt) return choice == null;
    if (choice == false) return false;
    return await readStatus() == TrackingStatus.notDetermined;
  }

  /// The stored yes, unless tracking has since been turned off in iPhone Settings.
  static Future<bool> isAllowed() async {
    if (!AppStorage.marketingConsent) return false;
    if (!usesApplePrompt) return true;
    try {
      final status = await readStatus();
      return status != TrackingStatus.denied &&
          status != TrackingStatus.restricted;
    } catch (_) {
      return false;
    }
  }

  /// Whether Meta may also use the phone's advertising ID.
  static Future<bool> mayUseAdvertisingId() async =>
      !usesApplePrompt || await readStatus() == TrackingStatus.authorized;

  /// The person agreed in the app. On iPhone, Apple's prompt still has the last word.
  /// Returns what was stored.
  static Future<bool> accept() async {
    if (usesApplePrompt) {
      var status = await readStatus();
      if (status == TrackingStatus.notDetermined) status = await askApple();
      // The prompt never appeared, so there is no answer to store: ask again next time.
      if (status == TrackingStatus.notDetermined) return false;
      if (status == TrackingStatus.denied ||
          status == TrackingStatus.restricted) {
        await AppStorage.setMarketingConsent(false);
        return false;
      }
    }
    await AppStorage.setMarketingConsent(true);
    return true;
  }

  static Future<void> decline() => AppStorage.setMarketingConsent(false);
}
