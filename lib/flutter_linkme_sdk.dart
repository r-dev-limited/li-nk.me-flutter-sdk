import 'dart:async';

import 'flutter_linkme_sdk_platform_interface.dart';
import 'src/models.dart';

export 'src/models.dart';

class LinkMe {
  LinkMe({FlutterLinkmeSdkPlatform? platform})
    : _platform = platform ?? FlutterLinkmeSdkPlatform.instance;

  final FlutterLinkmeSdkPlatform _platform;

  Stream<LinkMePayload> get onLink => _platform.onLink;

  Future<void> configure(LinkMeConfig config) {
    config.validate();
    return _platform.configure(config);
  }

  /// Explicit host consent and onboarding classification. False indicates an older native core.
  Future<bool> configureInstall(
    LinkMeConfig config, {
    required String consent,
    String? ingestionKey,
    String? environmentId,
    String lifecycle = 'unknown',
    String basis = 'host',
  }) {
    config.validate();
    if (config.appId == null ||
        !['unknown', 'granted', 'denied'].contains(consent)) {
      throw ArgumentError(
        'Install measurement requires an app and an explicit consent state',
      );
    }
    return _platform.configureInstall({
      'baseUrl': config.baseUrl ?? 'https://li-nk.me',
      'appId': config.appId!,
      if (config.appKey != null) 'appKey': config.appKey!,
      'ingestionKey': ?ingestionKey,
      'environmentId': ?environmentId,
      'consent': consent,
      'lifecycle': lifecycle,
      'basis': basis,
    });
  }

  Future<bool> recoverAccount(String reference, {bool crossDevice = false}) =>
      _platform.recoverAccount(reference, crossDevice: crossDevice);

  Future<LinkMePayload?> getInitialLink() {
    return _platform.getInitialLink();
  }

  Future<LinkMePayload?> claimDeferredIfAvailable() {
    return _platform.claimDeferredIfAvailable();
  }

  /// iOS only. Pass text submitted by the user. True means dispatched.
  /// Listen to onLink for the resolved destination.
  Future<bool> handlePastedLink(String text) =>
      _platform.handlePastedLink(text);

  Future<void> setUserId(String? userId) {
    return _platform.setUserId(userId);
  }

  Future<void> setAdvertisingConsent(bool granted) {
    return _platform.setAdvertisingConsent(granted);
  }

  Future<void> track(String event, {Map<String, dynamic>? properties}) {
    return _platform.track(event, properties: properties);
  }

  Future<void> cancelPendingRequests() => _platform.cancelPendingRequests();

  Future<void> dispose() => _platform.dispose();

  Future<void> setReady() {
    return _platform.setReady();
  }

  Future<int?> debugVisitUrl(String url, {Map<String, String>? headers}) {
    return _platform.debugVisitUrl(url, headers: headers);
  }
}

/// Instance-based client for DI/testing, mirroring Node SDK style
class LinkMeClient {
  LinkMeClient({FlutterLinkmeSdkPlatform? platform})
    : _platform = platform ?? FlutterLinkmeSdkPlatform.instance;

  final FlutterLinkmeSdkPlatform _platform;

  Stream<LinkMePayload> get onLink => _platform.onLink;

  Future<void> configure(LinkMeConfig config) {
    config.validate();
    return _platform.configure(config);
  }

  /// Explicit host consent and onboarding classification. False indicates an older native core.
  Future<bool> configureInstall(
    LinkMeConfig config, {
    required String consent,
    String? ingestionKey,
    String? environmentId,
    String lifecycle = 'unknown',
    String basis = 'host',
  }) {
    config.validate();
    if (config.appId == null ||
        !['unknown', 'granted', 'denied'].contains(consent)) {
      throw ArgumentError(
        'Install measurement requires an app and an explicit consent state',
      );
    }
    return _platform.configureInstall({
      'baseUrl': config.baseUrl ?? 'https://li-nk.me',
      'appId': config.appId!,
      if (config.appKey != null) 'appKey': config.appKey!,
      'ingestionKey': ?ingestionKey,
      'environmentId': ?environmentId,
      'consent': consent,
      'lifecycle': lifecycle,
      'basis': basis,
    });
  }

  Future<bool> recoverAccount(String reference, {bool crossDevice = false}) =>
      _platform.recoverAccount(reference, crossDevice: crossDevice);

  Future<LinkMePayload?> getInitialLink() {
    return _platform.getInitialLink();
  }

  Future<LinkMePayload?> claimDeferredIfAvailable() {
    return _platform.claimDeferredIfAvailable();
  }

  /// iOS only. Pass text submitted by the user. True means dispatched.
  /// Listen to onLink for the resolved destination.
  Future<bool> handlePastedLink(String text) =>
      _platform.handlePastedLink(text);

  Future<void> setUserId(String? userId) {
    return _platform.setUserId(userId);
  }

  Future<void> setAdvertisingConsent(bool granted) {
    return _platform.setAdvertisingConsent(granted);
  }

  Future<void> track(String event, {Map<String, dynamic>? properties}) {
    return _platform.track(event, properties: properties);
  }

  Future<void> cancelPendingRequests() => _platform.cancelPendingRequests();

  Future<void> dispose() => _platform.dispose();

  Future<void> setReady() {
    return _platform.setReady();
  }

  Future<int?> debugVisitUrl(String url, {Map<String, String>? headers}) {
    return _platform.debugVisitUrl(url, headers: headers);
  }
}
