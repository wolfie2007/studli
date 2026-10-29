import 'package:flutter/services.dart';

import 'models.dart';

class PlatformBridge {
  static const channel = MethodChannel('study_library/platform');
  static const runtime = MethodChannel('studli/runtime');
  static Future<Map<String, dynamic>?> consumeNotice() async {
    final result = await channel.invokeMapMethod<String, dynamic>(
      'consumeNotice',
    );
    return result == null ? null : Map<String, dynamic>.from(result);
  }

  /// Opens the document picker.
  ///
  /// [pdfOnly] narrows it to PDFs, so an action that says "Add PDFs" cannot
  /// quietly import a screenshot instead.
  static Future<List<IncomingFile>> pick({
    bool images = false,
    bool backup = false,
    bool pdfOnly = false,
  }) async {
    final files = await channel.invokeListMethod<dynamic>('pick', {
      'images': images,
      'backup': backup,
      'pdfOnly': pdfOnly,
    });
    return (files ?? []).map((e) => IncomingFile.fromMap(e as Map)).toList();
  }

  static Future<List<IncomingFile>> pickFolder() async {
    final files = await channel.invokeListMethod<dynamic>('pickFolder');
    return (files ?? []).map((e) => IncomingFile.fromMap(e as Map)).toList();
  }

  static Future<bool> notificationPermission({bool request = false}) async =>
      await channel.invokeMethod<bool>('notifications', {'request': request}) ??
      false;
  static Future<void> reminder(String rhythm) =>
      channel.invokeMethod('reminder', {'rhythm': rhythm});
  static Future<void> notificationSettings({String? channelId}) =>
      channel.invokeMethod('notificationSettings', {'channelId': channelId});
  static Future<bool> consumeBackupReminder() async =>
      await channel.invokeMethod<bool>('consumeBackupReminder') ?? false;
  static Future<String?> consumeInitialDeepLink() async {
    try {
      return await channel.invokeMethod<String>('consumeInitialDeepLink');
    } catch (_) {
      return null;
    }
  }

  static Future<void> timetableReminders({
    required bool enabled,
    required int leadMinutes,
    required List<Map<String, Object?>> reminders,
  }) => runtime.invokeMethod('timetableReminders', {
    'enabled': enabled,
    'lead': leadMinutes,
    'reminders': reminders,
  });
  static Future<bool> timetableTest() async =>
      await channel.invokeMethod<bool>('timetableTest') ?? false;
  static Future<Map<String, dynamic>> timetablePermission() async =>
      Map<String, dynamic>.from(
        await channel.invokeMapMethod<String, dynamic>('timetablePermission') ??
            {},
      );
  static Future<void> timetableExactAlarmSettings() =>
      channel.invokeMethod('timetableExactAlarmSettings');
  static Future<void> batteryOptimizationSettings() =>
      channel.invokeMethod('batteryOptimizationSettings');
  static Future<void> clearIncoming(List<String> paths) =>
      channel.invokeMethod('clearIncoming', {'paths': paths});
  static Future<Map<String, dynamic>> saveReceipt() async =>
      Map<String, dynamic>.from(
        await channel.invokeMapMethod<String, dynamic>('saveReceipt') ?? {},
      );
  static Future<List<IncomingFile>> pendingShares() async {
    final files = await channel.invokeListMethod<dynamic>('pendingShares');
    return (files ?? []).map((e) => IncomingFile.fromMap(e as Map)).toList();
  }

  static Future<void> clearShares(List<String> paths) =>
      channel.invokeMethod('clearShares', {'paths': paths});
  static Future<void> share(String path, String name, String mime) =>
      channel.invokeMethod('share', {'path': path, 'name': name, 'mime': mime});
  static Future<void> externalOpen(String path, String mime) =>
      channel.invokeMethod('open', {'path': path, 'mime': mime});
  static Future<void> openWeb(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      throw const FormatException('This source has no supported web link.');
    }
    await channel.invokeMethod('openWeb', {'url': uri.toString()});
  }

  static Future<bool> saveImage(String path, String name) async =>
      await channel.invokeMethod<bool>('save', {
        'path': path,
        'name': name,
        'image': true,
      }) ??
      false;
  static Future<bool> save(String path, String name) async =>
      await channel.invokeMethod<bool>('save', {'path': path, 'name': name}) ??
      false;

  static Future<bool> savePdf(String path, String name) async =>
      await channel.invokeMethod<bool>('save', {
        'path': path,
        'name': name,
        'mime': 'application/pdf',
      }) ??
      false;

  /// Native capture owns its review UI. Only a completed PDF crosses this bridge.
  static Future<Map<String, dynamic>?> scanDocument() =>
      channel.invokeMapMethod<String, dynamic>('scanDocument');

  /// Recovers a completed scan after Activity/process recreation.
  static Future<Map<String, dynamic>?> latestScan() =>
      channel.invokeMapMethod<String, dynamic>('latestScan');

  static Future<void> discardScan(String path) =>
      channel.invokeMethod('discardScan', {'path': path});

  static Future<void> nameScan(String path, String title) =>
      channel.invokeMethod('nameScan', {'path': path, 'title': title});

  static Future<Map<String, dynamic>?> filterScan(String path, String filter) =>
      channel.invokeMapMethod<String, dynamic>('filterScan', {
        'path': path,
        'filter': filter,
      });

  static Future<void> scannerSettings() =>
      channel.invokeMethod('scannerSettings');

  static Future<void> setToolPrivacy(bool enabled) =>
      channel.invokeMethod('setToolPrivacy', {'enabled': enabled});
  static Future<int> freeSpace(String path) async =>
      await runtime.invokeMethod<int>('freeSpace', {'path': path}) ?? 0;

  /// Mirrors the in-app appearance into the native launch window.
  ///
  /// The launch window is painted before Flutter runs, so it used to follow
  /// the system night mode and flashed white at a person who chose dark in
  /// the app (V9).
  static Future<void> setLaunchTheme({required bool dark}) =>
      channel.invokeMethod('setLaunchTheme', {'dark': dark});
}
