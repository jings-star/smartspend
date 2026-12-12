import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_notification.dart';


class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  static const _channel = AndroidNotificationChannel(
    'budget_alerts',
    'Budget alerts',
    description: 'Warnings when a budget is close to or over its limit',
    importance: Importance.high,
  );

  /// Savings goal messages (for example "Goal is already covered").
  static const _goalChannel = AndroidNotificationChannel(
    'goal_updates',
    'Savings goal updates',
    description: 'Messages about your savings goals',
    importance: Importance.high,
  );

  static const _pushedKey = 'pushed_notification_ids';
  static const _maxRemembered = 300;

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();


  final Set<String> _pushed = <String>{};

  bool _ready = false;
  bool _allowed = false;
  bool _askedAndroid = false;

  Future<void> init() async {
    if (kIsWeb) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      _pushed.addAll(prefs.getStringList(_pushedKey) ?? const <String>[]);

      await _plugin.initialize(
        const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // Permission is asked later, when the first alert needs it.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );

      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await android?.createNotificationChannel(_channel);
      await android?.createNotificationChannel(_goalChannel);

      _ready = true;
    } catch (e) {
      debugPrint('Push notifications could not start: $e');
    }
  }


  Future<void> show(AppNotification n, {bool force = false}) async {
    if (!_ready) return;
    if (!force && n.severity == NotifSeverity.success) return;
    if (_pushed.contains(n.id)) return; // already shown on this phone

    _pushed.add(n.id);
    unawaited(_savePushed());

    final channel = n.severity == NotifSeverity.success
        ? _goalChannel
        : _channel;

    try {
      if (!await _hasPermission()) return;

      await _plugin.show(
        n.id.hashCode & 0x7fffffff,
        '${n.emoji} ${n.title}',
        n.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            channel.id,
            channel.name,
            channelDescription: channel.description,
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: const DarwinNotificationDetails(
            presentAlert: true,
            presentBanner: true,
            presentSound: true,
          ),
        ),
      );
    } catch (e) {
      debugPrint('Could not show phone notification: $e');
    }
  }

  Future<bool> _hasPermission() async {
    if (_allowed) return true;

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();

    bool? ok;
    if (android != null) {
      ok = await android.areNotificationsEnabled();
      if (ok != true && !_askedAndroid) {
        _askedAndroid = true; // Android 13+: asks the user once per launch
        ok = await android.requestNotificationsPermission();
      }
    } else if (ios != null) {
      // Shows the iOS prompt the first time, then just returns the answer.
      ok = await ios.requestPermissions(alert: true, badge: true, sound: true);
    }

    _allowed = ok == true;
    return _allowed;
  }

  Future<void> _savePushed() async {
    while (_pushed.length > _maxRemembered) {
      _pushed.remove(_pushed.first);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_pushedKey, _pushed.toList());
  }
}

// NOTE: if you later need alerts while the app is fully closed (for example
// "a recurring bill is due tomorrow" with the app not opened), local
// notifications can't do that. You would add Firebase Cloud Messaging and a
// Cloud Function that watches Firestore and sends the push.