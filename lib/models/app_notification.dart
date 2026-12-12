import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

enum NotifSeverity { critical, warning, success }

extension NotifSeverityLabel on NotifSeverity {
  String get typeLabel => switch (this) {
    NotifSeverity.critical => 'Critical',
    NotifSeverity.warning => 'Warning',
    NotifSeverity.success => 'Success',
  };
}

class AppNotification {
  final String id;
  final String title;
  final String body;
  final String emoji;
  final NotifSeverity severity;
  final DateTime createdAt;
  final bool read;

  final String? categoryId;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.emoji,
    required this.severity,
    required this.createdAt,
    this.read = false,
    this.categoryId,
  });

  AppNotification copyWith({bool? read, NotifSeverity? severity}) =>
      AppNotification(
        id: id,
        title: title,
        body: body,
        emoji: emoji,
        severity: severity ?? this.severity,
        createdAt: createdAt,
        read: read ?? this.read,
        categoryId: categoryId,
      );

  /// NOTIFICATION.message
  String get message {
    final head = '$emoji $title';
    final text = body.isEmpty ? head : '$head\n$body';
    return text.length <= 255 ? text : '${text.substring(0, 252)}...';
  }

  /// name in firebase
  Map<String, dynamic> toMap(String uid) => {
    'notificationID': id,
    'userID': uid,
    'categoryID': categoryId,
    'type': severity.typeLabel,
    'message': message,
    'isRead': read,
    'createdAt': Timestamp.fromDate(createdAt),
  };


  factory AppNotification.fromMap(String id, Map<String, dynamic> map) {
    final created = map['createdAt'];

    final typeRaw = (map['type'] ?? map['severity'] ?? '')
        .toString()
        .toLowerCase();
    final severity = NotifSeverity.values.firstWhere(
      (s) => s.name == typeRaw,
      orElse: () => NotifSeverity.warning,
    );

    String title;
    String body;
    String emoji;
    final message = map['message'];
    if (message is String) {
      final nl = message.indexOf('\n');
      final head = nl == -1 ? message : message.substring(0, nl);
      body = nl == -1 ? '' : message.substring(nl + 1);
      final sp = head.indexOf(' ');
      if (sp > 0) {
        emoji = head.substring(0, sp);
        title = head.substring(sp + 1);
      } else {
        emoji = '🔔';
        title = head;
      }
    } else {
      title = map['title'] as String? ?? '';
      body = map['body'] as String? ?? '';
      emoji = map['emoji'] as String? ?? '🔔';
    }

    return AppNotification(
      id: id,
      title: title,
      body: body,
      emoji: emoji,
      severity: severity,
      createdAt: created is Timestamp ? created.toDate() : DateTime.now(),
      read: (map['isRead'] ?? map['read']) as bool? ?? false,
      categoryId: map['categoryID'] as String?,
    );
  }
}


class _AlertSettings {
  int threshold = NotificationStore.defaultThreshold;
  Set<NotifSeverity> enabled = {...NotifSeverity.values};
  DateTime? snoozedUntil;
  String? lastSummaryWeek;
}

/// budget alert
class NotificationStore extends ChangeNotifier {
  NotificationStore._() {
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
  }
  static final NotificationStore instance = NotificationStore._();

  static const int defaultThreshold = 70;

  static const int criticalFromPercent = 80;

  /// Alert type from how much of a budget is used.
  static NotifSeverity severityForUsage(int percent) =>
      percent >= criticalFromPercent
      ? NotifSeverity.critical
      : NotifSeverity.warning;

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<AppNotification> _guestItems = [];
  List<AppNotification> _cloudItems = [];

  final _AlertSettings _guestSettings = _AlertSettings();
  _AlertSettings _cloudSettings = _AlertSettings();
  bool _cloudSettingsLoaded = false;

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _itemsSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _settingsSub;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  String get _uid {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please log in first.');
    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> _notifCol(String uid) =>
      _db.collection('users').doc(uid).collection('notifications');

  DocumentReference<Map<String, dynamic>> _alertSettingsDoc(String uid) =>
      _db.collection('users').doc(uid).collection('settings').doc('alerts');

  List<AppNotification> get _items => _loggedIn ? _cloudItems : _guestItems;
  _AlertSettings get _settings => _loggedIn ? _cloudSettings : _guestSettings;

  void _onUserChanged(User? user) {
    _itemsSub?.cancel();
    _settingsSub?.cancel();
    _itemsSub = null;
    _settingsSub = null;

    _cloudItems = [];
    _cloudSettings = _AlertSettings();
    _cloudSettingsLoaded = false;
    notifyListeners();

    if (user == null) return;

    _itemsSub = _notifCol(user.uid).snapshots().listen((snapshot) {
      _cloudItems = snapshot.docs
          .map((doc) => AppNotification.fromMap(doc.id, doc.data()))
          .toList();
      notifyListeners();
    }, onError: (Object e) => debugPrint('Firestore notifications error: $e'));

    _settingsSub = _alertSettingsDoc(user.uid).snapshots().listen((doc) {
      _cloudSettings = _parseSettings(doc.data());
      _cloudSettingsLoaded = true;
      notifyListeners();
    }, onError: (Object e) => debugPrint('Firestore alert settings error: $e'));
  }

  _AlertSettings _parseSettings(Map<String, dynamic>? m) {
    final s = _AlertSettings();
    if (m == null) return s;

    final t = m['thresholdPercent'] ?? m['threshold']; // older name: threshold
    if (t is num) s.threshold = t.toInt();

    final e = m['enabledTypes'];
    if (e is String) {
      final names = e
          .split(',')
          .map((x) => x.trim().toLowerCase())
          .where((x) => x.isNotEmpty)
          .toSet();
      s.enabled = NotifSeverity.values
          .where((v) => names.contains(v.name))
          .toSet();
    }

    final sn = m['snoozedUntil'];
    if (sn is Timestamp) s.snoozedUntil = sn.toDate();

    final w = m['lastSummaryWeek'];
    if (w is String) s.lastSummaryWeek = w;
    return s;
  }


  void _fire(Future<void> write) {
    write.catchError((Object e) {
      debugPrint('Firestore write failed: $e');
    });
  }


  void _saveSettings(Map<String, dynamic> changes) {
    final uid = _uid;
    _fire(
      _alertSettingsDoc(uid).set({
        'alertSettingID': 'alert_$uid', // PK
        'userID': uid, // FK (USER.userID)
        ...changes,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)),
    );
  }

  // ----------------------------------------------------------------
  // READ - notifications
  // ----------------------------------------------------------------

  List<AppNotification> get items {
    final list = [..._items]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return List.unmodifiable(list);
  }

  int get unreadCount => _items.where((n) => !n.read).length;

  String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  // ----------------------------------------------------------------
  // READ - alert settings
  // ----------------------------------------------------------------


  int get threshold => _settings.threshold;

  bool get settingsLoaded => _loggedIn ? _cloudSettingsLoaded : true;

  Set<NotifSeverity> get enabledTypes => Set.unmodifiable(_settings.enabled);

  bool isTypeEnabled(NotifSeverity type) => _settings.enabled.contains(type);

  bool get isSnoozed {
    final until = _settings.snoozedUntil;
    return until != null && until.isAfter(DateTime.now());
  }

  DateTime? get snoozedUntil => isSnoozed ? _settings.snoozedUntil : null;

  String? get lastSummaryWeek => _settings.lastSummaryWeek;


  bool checkThreshold(double spent, double limit) =>
      limit > 0 && spent / limit * 100 >= threshold;

  // ----------------------------------------------------------------
  // CREATE - sendNotification()
  // ----------------------------------------------------------------

  bool add(AppNotification n) {
    if (!isTypeEnabled(n.severity) || isSnoozed) return false;

    if (!_loggedIn) {
      _guestItems.add(n);
      notifyListeners();
      return true;
    }
    final uid = _uid;
    _fire(_notifCol(uid).doc(n.id).set(n.toMap(uid)));
    return true;
  }


  void Function(AppNotification n)? onAdded;


  AppNotification _typedByUsage(AppNotification n) {
    if (!n.id.startsWith('budget-warn-')) return n;
    final m = RegExp(r'reached (\d+)% of its').firstMatch(n.body);
    if (m == null) return n;
    final type = severityForUsage(int.parse(m.group(1)!));
    return type == n.severity ? n : n.copyWith(severity: type);
  }


  void addIfNew(AppNotification n) {
    final typed = _typedByUsage(n);
    if (_items.any((e) => e.id == typed.id)) return;
    if (add(typed)) onAdded?.call(typed);
  }

  // ----------------------------------------------------------------
  // UPDATE
  // ----------------------------------------------------------------

  void markRead(String id) {
    final i = _items.indexWhere((n) => n.id == id);
    if (i == -1 || _items[i].read) return;

    if (!_loggedIn) {
      _guestItems[i] = _guestItems[i].copyWith(read: true);
      notifyListeners();
      return;
    }
    _fire(_notifCol(_uid).doc(id).update({'isRead': true}));
  }

  void markAllRead() {
    if (!_loggedIn) {
      for (var i = 0; i < _guestItems.length; i++) {
        _guestItems[i] = _guestItems[i].copyWith(read: true);
      }
      notifyListeners();
      return;
    }
    final unread = _cloudItems.where((n) => !n.read).toList();
    if (unread.isEmpty) return;
    final col = _notifCol(_uid);
    final batch = _db.batch();
    for (final n in unread) {
      batch.update(col.doc(n.id), {'isRead': true});
    }
    _fire(batch.commit());
  }

  void setThreshold(int value) {
    if (!_loggedIn) {
      _guestSettings.threshold = value;
      notifyListeners();
      return;
    }
    _saveSettings({'thresholdPercent': value});
  }

  void setTypeEnabled(NotifSeverity type, bool enabled) {
    final next = {..._settings.enabled};
    if (enabled) {
      next.add(type);
    } else {
      next.remove(type);
    }

    if (!_loggedIn) {
      _guestSettings.enabled = next;
      notifyListeners();
      return;
    }
    _saveSettings({
      'enabledTypes': NotifSeverity.values
          .where(next.contains)
          .map((s) => s.typeLabel)
          .join(','),
    });
  }

  void snooze(Duration duration) {
    final until = DateTime.now().add(duration);
    if (!_loggedIn) {
      _guestSettings.snoozedUntil = until;
      notifyListeners();
      return;
    }
    _saveSettings({'snoozedUntil': Timestamp.fromDate(until)});
  }

  void clearSnooze() {
    if (!_loggedIn) {
      _guestSettings.snoozedUntil = null;
      notifyListeners();
      return;
    }
    _saveSettings({'snoozedUntil': null});
  }

  void setLastSummaryWeek(String weekKey) {
    if (!_loggedIn) {
      _guestSettings.lastSummaryWeek = weekKey;
      notifyListeners();
      return;
    }
    _saveSettings({'lastSummaryWeek': weekKey});
  }

  // ----------------------------------------------------------------
  // DELETE
  // ----------------------------------------------------------------

  void delete(String id) {
    if (!_loggedIn) {
      _guestItems.removeWhere((n) => n.id == id);
      notifyListeners();
      return;
    }
    _fire(_notifCol(_uid).doc(id).delete());
  }
}

String timeAgo(DateTime t) {
  final now = DateTime.now();
  final diff = now.difference(t);
  if (diff.inMinutes < 1) return 'Just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';

  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final days = today.difference(day).inDays;
  if (days == 0) {
    final h = diff.inHours;
    return '$h hour${h > 1 ? 's' : ''} ago';
  }
  if (days == 1) return 'Yesterday';
  return '$days days ago';
}

bool isToday(DateTime t) {
  final n = DateTime.now();
  return t.year == n.year && t.month == n.month && t.day == n.day;
}
