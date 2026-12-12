import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/tax_relief.dart';


class TaxReliefRepository extends ChangeNotifier {
  TaxReliefRepository._() {
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
  }
  static final TaxReliefRepository instance = TaxReliefRepository._();

  static const _recordsName = 'taxRecords';
  static const _settingsName = 'taxSettings';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<TaxRecord> _guestRecords = [];
  final Map<int, TaxYearSettings> _guestSettings = {};
  List<TaxRecord> _cloudRecords = [];
  Map<int, TaxYearSettings> _cloudSettings = {};
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _recordsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _settingsSub;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  DocumentReference<Map<String, dynamic>> get _userDoc =>
      _db.collection('users').doc(FirebaseAuth.instance.currentUser!.uid);

  CollectionReference<Map<String, dynamic>> get _records =>
      _userDoc.collection(_recordsName);
  CollectionReference<Map<String, dynamic>> get _settings =>
      _userDoc.collection(_settingsName);

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  // ----------------------------------------------------------------
  // READ
  // ----------------------------------------------------------------

  List<TaxRecord> get all =>
      List.unmodifiable(_loggedIn ? _cloudRecords : _guestRecords);

  List<TaxRecord> recordsFor(int year) =>
      all.where((r) => r.year == year).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  /// The years that have records (newest first), always including [include].
  List<int> years({int? include}) {
    final set = <int>{for (final r in all) r.year};
    if (include != null) set.add(include);
    return set.toList()..sort((a, b) => b.compareTo(a));
  }

  TaxYearSettings settingsFor(int year) =>
      (_loggedIn ? _cloudSettings : _guestSettings)[year] ??
      const TaxYearSettings();

  /// True when this transaction is already recorded (so we never ask twice).
  bool isRecorded(String transactionId) =>
      all.any((r) => r.transactionId == transactionId);

  void _onUserChanged(User? user) {
    _recordsSub?.cancel();
    _settingsSub?.cancel();
    _recordsSub = _settingsSub = null;
    _cloudRecords = [];
    _cloudSettings = {};
    notifyListeners();
    if (user == null) return;

    _recordsSub = _records.snapshots().listen((snap) {
      _cloudRecords =
          snap.docs.map((d) => TaxRecord.fromMap(d.id, d.data())).toList();
      notifyListeners();
    }, onError: (Object e) => debugPrint('Tax records read error: $e'));

    _settingsSub = _settings.snapshots().listen((snap) {
      _cloudSettings = {
        for (final d in snap.docs)
          if (int.tryParse(d.id) != null)
            int.parse(d.id): TaxYearSettings.fromMap(d.data()),
      };
      notifyListeners();
    }, onError: (Object e) => debugPrint('Tax settings read error: $e'));
  }

  // ----------------------------------------------------------------
  // CREATE / DELETE
  // ----------------------------------------------------------------

  Future<void> add({
    required String reliefId,
    required String title,
    required double amount,
    required DateTime date,
    String? transactionId,
  }) async {
    final rec = TaxRecord(
      id: _newId(),
      transactionId: transactionId,
      reliefId: reliefId,
      title: title,
      amount: amount,
      date: date,
    );
    if (!_loggedIn) {
      _guestRecords.add(rec);
      notifyListeners();
      return;
    }
    await _records.doc(rec.id).set(rec.toMap());
  }

  Future<void> delete(String id) async {
    if (!_loggedIn) {
      _guestRecords.removeWhere((r) => r.id == id);
      notifyListeners();
      return;
    }
    await _records.doc(id).delete();
  }

  // ----------------------------------------------------------------
  // SETTINGS (income override, tax already paid)
  // ----------------------------------------------------------------

  Future<void> saveSettings(int year, TaxYearSettings s) async {
    if (!_loggedIn) {
      _guestSettings[year] = s;
      notifyListeners();
      return;
    }
    await _settings.doc('$year').set(s.toMap());
  }

  // ----------------------------------------------------------------
  // GUEST -> ACCOUNT
  // ----------------------------------------------------------------

  /// Call from migrateGuestData() in guest_migration.dart.
  Future<void> migrateGuestData() async {
    if (!_loggedIn) return;
    if (_guestRecords.isEmpty && _guestSettings.isEmpty) return;

    final batch = _db.batch();
    for (final r in _guestRecords) {
      batch.set(_records.doc(r.id), r.toMap());
    }
    _guestSettings.forEach((year, s) {
      batch.set(_settings.doc('$year'), s.toMap());
    });
    await batch.commit();
    _guestRecords.clear();
    _guestSettings.clear();
    notifyListeners();
  }
}
