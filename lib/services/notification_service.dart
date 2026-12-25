import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class ScheduledNotificationItem {
  final String title;
  final String body;
  final int delayOffsetMs;

  const ScheduledNotificationItem({
    required this.title,
    required this.body,
    required this.delayOffsetMs,
  });
}

class NotificationService {
  NotificationService({this.enabled = true});

  final bool enabled;
  // Fresh v2 channel ID so Android picks up MAX importance + custom sound cleanly
  static const _channelId = 'yishijie_msg_v2';
  static const _channelName = '通讯消息提醒';
  static const _channelDesc = '收到新消息或联系人重新上线时的提示音与横幅通知';
  static const _groupKey = 'com.yishijie.comm.demo.CHAT_MESSAGES';
  static const _waitNotificationIdBase = 1001;
  static const _maxScheduledBurstCount = 12;

  late final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  int _msgSeq = 2000;
  final Set<int> _deliveredMsgIds = {};

  Future<void> init() async {
    if (!enabled || kIsWeb || _initialized) return;
    try {
      tzdata.initializeTimeZones();
      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
      );
      await _plugin.initialize(initSettings);
      _initialized = true;

      final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      try {
        await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      } catch (e) {
        debugPrint('iOS requestPermissions skipped: $e');
      }

      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      try {
        await androidPlugin?.requestNotificationsPermission();
      } catch (e) {
        debugPrint('requestNotificationsPermission skipped: $e');
      }
      try {
        await androidPlugin?.requestExactAlarmsPermission();
      } catch (e) {
        debugPrint('requestExactAlarmsPermission skipped: $e');
      }

      const channel = AndroidNotificationChannel(
        _channelId,
        _channelName,
        description: _channelDesc,
        importance: Importance.max,
        playSound: true,
        sound: RawResourceAndroidNotificationSound('msg_chime'),
        enableVibration: true,
      );
      await androidPlugin?.createNotificationChannel(channel);
    } catch (e) {
      debugPrint('NotificationService.init error: $e');
    }
  }

  NotificationDetails _details({required bool playSound}) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.max,
        priority: Priority.max,
        ticker: '新消息',
        groupKey: _groupKey,
        playSound: playSound,
        sound: playSound
            ? const RawResourceAndroidNotificationSound('msg_chime')
            : null,
        enableVibration: true,
        visibility: NotificationVisibility.public,
      ),
      iOS: DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: playSound,
      ),
    );
  }

  Future<void> showMessageNotification({
    required String title,
    required String body,
    required bool playSound,
  }) async {
    if (!enabled || kIsWeb) return;
    if (!_initialized) await init();
    if (!_initialized) return;
    try {
      final id = _msgSeq++;
      _deliveredMsgIds.add(id);
      await _plugin.show(
        id,
        title,
        body,
        _details(playSound: playSound),
      );
    } catch (e) {
      debugPrint('NotificationService.showMessageNotification error: $e');
    }
  }

  Future<void> clearDeliveredNotifications() async {
    if (!enabled || kIsWeb || !_initialized) return;
    try {
      for (final id in _deliveredMsgIds.toList()) {
        await _plugin.cancel(id);
      }
      _deliveredMsgIds.clear();
      // Also clear any previously fired offline burst notifications
      for (int i = 0; i < _maxScheduledBurstCount; i++) {
        await _plugin.cancel(_waitNotificationIdBase + i);
      }
    } catch (e) {
      debugPrint('NotificationService.clearDeliveredNotifications error: $e');
    }
  }

  Future<void> scheduleOfflineBurstNotifications({
    required int startAtMs,
    required List<ScheduledNotificationItem> items,
    required bool playSound,
  }) async {
    if (!enabled || kIsWeb || items.isEmpty) return;
    if (!_initialized) await init();
    if (!_initialized) return;
    await cancelScheduledOnlineNotification();
    try {
      final nowMs = DateTime.now().millisecondsSinceEpoch;
      final count = items.length.clamp(0, _maxScheduledBurstCount);
      for (int i = 0; i < count; i++) {
        final item = items[i];
        final fireAtMs = startAtMs + item.delayOffsetMs;
        final diffMs = fireAtMs - nowMs;
        if (diffMs <= 1200) continue;
        final scheduled =
            tz.TZDateTime.now(tz.local).add(Duration(milliseconds: diffMs));
        final id = _waitNotificationIdBase + i;
        try {
          await _plugin.zonedSchedule(
            id,
            item.title,
            item.body,
            scheduled,
            _details(playSound: playSound),
            androidScheduleMode: AndroidScheduleMode.alarmClock,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        } catch (_) {
          try {
            await _plugin.zonedSchedule(
              id,
              item.title,
              item.body,
              scheduled,
              _details(playSound: playSound),
              androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
            );
          } catch (_) {
            await _plugin.zonedSchedule(
              id,
              item.title,
              item.body,
              scheduled,
              _details(playSound: playSound),
              androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
              uiLocalNotificationDateInterpretation:
                  UILocalNotificationDateInterpretation.absoluteTime,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('NotificationService.scheduleOfflineBurst error: $e');
    }
  }

  Future<void> scheduleOnlineNotification({
    required int resumeAtMs,
    required String contactName,
    required bool playSound,
  }) async {
    await scheduleOfflineBurstNotifications(
      startAtMs: resumeAtMs,
      items: [
        ScheduledNotificationItem(
          title: contactName,
          body: '$contactName 已重新上线，发来了新消息',
          delayOffsetMs: 0,
        ),
      ],
      playSound: playSound,
    );
  }

  Future<void> cancelScheduledOnlineNotification() async {
    if (!enabled || kIsWeb || !_initialized) return;
    try {
      for (int i = 0; i < _maxScheduledBurstCount; i++) {
        await _plugin.cancel(_waitNotificationIdBase + i);
      }
    } catch (e) {
      debugPrint('NotificationService.cancelScheduled error: $e');
    }
  }
}
