/// Reaction Rivals analytics — backed by [aru_mobile_kit].
library;

import 'dart:async';

import 'package:aru_mobile_kit/aru_mobile_kit.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'analytics_events.dart';

export 'package:aru_mobile_kit/aru_mobile_kit.dart'
    show AnalyticsSink, ConsoleAnalyticsSink, connectFirebaseAnalytics;

class AnalyticsService {
  AnalyticsService([AruAnalytics? inner]) : _inner = inner ?? AruAnalytics();

  static AnalyticsService instance = AnalyticsService(AruAnalytics.instance);

  static const String prefsMatchCount = 'analytics_match_count';

  final AruAnalytics _inner;
  SharedPreferences? _prefs;
  int _matchCount = 0;

  String? get deviceId => _inner.deviceId;
  int get openCount => _inner.openCount;
  int get matchCount => _matchCount;
  bool get isEnabled => _inner.isEnabled;

  @visibleForTesting
  static void debugSetInstance(AnalyticsService service) => instance = service;

  @visibleForTesting
  static void debugResetInstance() {
    instance = AnalyticsService(AruAnalytics());
  }

  Future<void> start(
    SharedPreferences prefs, {
    AnalyticsConnector connect = connectFirebaseAnalytics,
  }) async {
    _prefs = prefs;
    _matchCount = prefs.getInt(prefsMatchCount) ?? 0;
    await _inner.start(prefs, connect: connect);
  }

  /// Per-device match counter (1-based), persisted. Works without Firebase.
  int nextMatchNumber() {
    _matchCount++;
    final prefs = _prefs;
    if (prefs != null) {
      try {
        unawaited(
          prefs.setInt(prefsMatchCount, _matchCount).catchError((_) => false),
        );
      } catch (_) {}
    }
    return _matchCount;
  }

  void logEvent(String name, Map<String, Object?> params) =>
      _inner.log(name, params);

  void logSettingsOpen({String source = AnalyticsValues.sourceHome}) =>
      logEvent(AnalyticsEvents.settingsOpen, {AnalyticsParams.source: source});

  void logHowToPlayOpen({required String source}) =>
      logEvent(AnalyticsEvents.howToPlayOpen, {AnalyticsParams.source: source});

  void logSettingsChange(String setting, String value) => logEvent(
        AnalyticsEvents.settingsChange,
        {
          AnalyticsParams.setting: setting,
          AnalyticsParams.value: value,
        },
      );

  static Map<String, Object> sanitizeParams(Map<String, Object?> raw) =>
      AruAnalytics.sanitizeParams(raw);

  static String newDeviceId() => AruAnalytics.newDeviceId();
}
