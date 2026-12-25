import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class KeepAliveStatus {
  final int sdkInt;
  final String manufacturer;
  final bool notificationsEnabled;
  final bool ignoringBatteryOptimizations;
  final bool canScheduleExactAlarms;

  const KeepAliveStatus({
    required this.sdkInt,
    required this.manufacturer,
    required this.notificationsEnabled,
    required this.ignoringBatteryOptimizations,
    required this.canScheduleExactAlarms,
  });

  bool get allRecommendedGranted =>
      notificationsEnabled &&
      ignoringBatteryOptimizations &&
      canScheduleExactAlarms;

  static const KeepAliveStatus unsupported = KeepAliveStatus(
    sdkInt: 0,
    manufacturer: '',
    notificationsEnabled: true,
    ignoringBatteryOptimizations: true,
    canScheduleExactAlarms: true,
  );
}

class KeepAliveService {
  static const MethodChannel _channel = MethodChannel('yishijie/keepalive');

  static bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<KeepAliveStatus> getStatus() async {
    if (!isAndroid) return KeepAliveStatus.unsupported;
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'getPermissionStatus',
      );
      if (map == null) return KeepAliveStatus.unsupported;
      return KeepAliveStatus(
        sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
        manufacturer: (map['manufacturer'] as String?) ?? '',
        notificationsEnabled: (map['notificationsEnabled'] as bool?) ?? true,
        ignoringBatteryOptimizations:
            (map['ignoringBatteryOptimizations'] as bool?) ?? false,
        canScheduleExactAlarms:
            (map['canScheduleExactAlarms'] as bool?) ?? true,
      );
    } catch (e) {
      debugPrint('KeepAliveService.getStatus error: $e');
      return KeepAliveStatus.unsupported;
    }
  }

  static Future<void> requestIgnoreBatteryOptimizations() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('requestIgnoreBatteryOptimizations');
    } catch (e) {
      debugPrint('requestIgnoreBatteryOptimizations error: $e');
    }
  }

  static Future<void> openNotificationSettings() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openNotificationSettings');
    } catch (e) {
      debugPrint('openNotificationSettings error: $e');
    }
  }

  static Future<void> openExactAlarmSettings() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    } catch (e) {
      debugPrint('openExactAlarmSettings error: $e');
    }
  }

  static Future<void> openManufacturerAutoStart() async {
    if (!isAndroid) return;
    try {
      await _channel.invokeMethod<void>('openManufacturerAutoStart');
    } catch (e) {
      debugPrint('openManufacturerAutoStart error: $e');
    }
  }
}
