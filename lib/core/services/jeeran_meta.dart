import 'dart:async';
import 'package:facebook_app_events/facebook_app_events.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'ad_consent.dart';

/// Use one instance per application. Pass the current permission at launch
/// and every time the user changes it. Never include user data in events.
class JeeranMeta with WidgetsBindingObserver {
  JeeranMeta._();
  static final instance = JeeranMeta._();
  final _sdk = FacebookAppEvents();
  bool _enabled = false, _observing = false, _ready = false;
  bool _foreground = false, _idSet = false;
  Future<void> _queue = Future<void>.value();

  Future<void> _run(Future<void> Function() action) {
    _queue = _queue.then((_) async {
      if (!_enabled) return;
      try {
        if (!_ready) {
          await _sdk.initializeSdk();
          _ready = true;
        }
        if (!_idSet) {
          // Before the first event, so Meta can match the install to the ad that led to it.
          final useId = await AdConsent.mayUseAdvertisingId();
          await _sdk.setAdvertiserIdCollectionEnabled(useId);
          _idSet = true;
        }
        if (_enabled) await action();
      } catch (e) {
        if (kDebugMode) debugPrint('Jeeran Meta error: ${e.runtimeType}');
      }
    });
    return _queue;
  }

  Future<void> setAllowed(bool allowed) async {
    _enabled = allowed;
    if (!allowed) {
      if (_observing) WidgetsBinding.instance.removeObserver(this);
      _observing = false;
      _foreground = false;
      _idSet = false;
      _queue = _queue.then((_) async {
        if (_enabled || !_ready) return;
        try {
          await _sdk.setAdvertiserIdCollectionEnabled(false);
        } catch (_) {}
      });
      return;
    }
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      await _activate();
    }
  }

  Future<void> _activate() async {
    if (_foreground || !_enabled) return;
    _foreground = true;
    await _run(() => _sdk.activateApp());
    if (!_ready) _foreground = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _foreground = false;
    } else if (state == AppLifecycleState.resumed) {
      unawaited(_activate());
    }
  }

  Future<void> registered() => _run(() => _sdk.logCompletedRegistration());
  Future<void> searched() =>
      _run(() => _sdk.logSearched(contentType: 'property'));
  Future<void> viewed() => _run(() => _sdk.logViewContent(type: 'property'));
  Future<void> contacted() => _run(() => _sdk.logContact());
}
