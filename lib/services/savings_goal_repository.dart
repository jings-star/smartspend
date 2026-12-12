import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/goal_contribution.dart';
import '../models/savings_goal.dart';


class SavingsGoalRepository extends ChangeNotifier {
  SavingsGoalRepository._() {
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
  }
  static final SavingsGoalRepository instance = SavingsGoalRepository._();

  static const String _collectionName = 'savingsGoals';
  static const String _contributionsName = 'contributions';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<SavingsGoal> _guestItems = [];
  final List<GoalContribution> _guestContributions = [];
  List<SavingsGoal> _cloudItems = [];
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  CollectionReference<Map<String, dynamic>> _collectionFor(String uid) =>
      _db.collection('users').doc(uid).collection(_collectionName);

  String get _uid {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please log in first.');
    return user.uid;
  }

  String _newId() => DateTime.now().microsecondsSinceEpoch.toString();

  // ----------------------------------------------------------------
  // READ
  // ----------------------------------------------------------------

  /// The goals of whoever is using the app right now.
  List<SavingsGoal> get items =>
      List.unmodifiable(_loggedIn ? _cloudItems : _guestItems);

  void _onUserChanged(User? user) {
    _subscription?.cancel();
    _subscription = null;

    // Forget the previous user's goals right away.
    _cloudItems = [];
    notifyListeners();

    if (user == null) return; // logged out: guest memory is used again

    _subscription = _collectionFor(user.uid).snapshots().listen(
      (snapshot) {
        _cloudItems =
            snapshot.docs
                .map((doc) => _fromDocument(doc.id, doc.data()))
                .toList()
              ..sort((a, b) => a.targetDate.compareTo(b.targetDate));
        notifyListeners();
      },
      onError: (Object error) =>
          debugPrint('Firestore savingsGoals read error: $error'),
    );

    _migrateGuestGoals(user.uid);
  }

  // ----------------------------------------------------------------
  // CREATE / UPDATE / DELETE a goal
  // ----------------------------------------------------------------

  Future<void> add(SavingsGoal goal) async {
    if (!_loggedIn) {
      _guestItems.add(goal);
      notifyListeners();
      return;
    }
    final uid = _uid;
    await _collectionFor(uid).doc(goal.id).set({
      ..._toDocument(goal, uid),
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> update(SavingsGoal goal) async {
    if (!_loggedIn) {
      final i = _guestItems.indexWhere((g) => g.id == goal.id);
      if (i == -1) return;
      _guestItems[i] = goal;
      notifyListeners();
      return;
    }
    final uid = _uid;
    await _collectionFor(
      uid,
    ).doc(goal.id).set(_toDocument(goal, uid), SetOptions(merge: true));
  }

  Future<void> delete(String id) async {
    if (!_loggedIn) {
      _guestItems.removeWhere((g) => g.id == id);
      _guestContributions.removeWhere((c) => c.goalId == id);
      notifyListeners();
      return;
    }
    final goalRef = _collectionFor(_uid).doc(id);
    // Remove the goal's contribution records too (Firestore does not do this itself).
    final contributions = await goalRef.collection(_contributionsName).get();
    final batch = _db.batch();
    for (final doc in contributions.docs) {
      batch.delete(doc.reference);
    }
    batch.delete(goalRef);
    await batch.commit();
  }

  // ----------------------------------------------------------------
  // addFunds(): updates savedAmt/status AND saves a GOAL_CONTRIBUTION record
  // ----------------------------------------------------------------

  Future<void> addFunds(SavingsGoal goal, double amount) async {
    final now = DateTime.now();
    var updated = goal.copyWith(saved: goal.saved + amount);

    if (!_loggedIn) {
      if (updated.isCompleted && updated.completedDate == null) {
        updated = updated.copyWith(completedDate: now);
      }
      final i = _guestItems.indexWhere((g) => g.id == goal.id);
      if (i != -1) _guestItems[i] = updated;
      _guestContributions.add(
        GoalContribution(
          id: _newId(),
          goalId: goal.id,
          amount: amount,
          contributedAt: now,
        ),
      );
      notifyListeners();
      return;
    }

    final uid = _uid;
    final goalRef = _collectionFor(uid).doc(goal.id);
    final contributionId = _newId();

    final batch = _db.batch();
    batch.set(goalRef, _toDocument(updated, uid), SetOptions(merge: true));
    batch.set(goalRef.collection(_contributionsName).doc(contributionId), {
      'contributionID': contributionId, // PK
      'goalID': goal.id, // FK
      'amount': amount,
      'contributedAt': Timestamp.fromDate(now),
    });
    await batch.commit();
  }

  // ----------------------------------------------------------------
  // GUEST -> ACCOUNT
  // ----------------------------------------------------------------

  Future<void> _migrateGuestGoals(String uid) async {
    if (_guestItems.isEmpty) return;
    try {
      final goals = List<SavingsGoal>.of(_guestItems);
      final contributions = List<GoalContribution>.of(_guestContributions);

      final batch = _db.batch();
      for (final g in goals) {
        batch.set(_collectionFor(uid).doc(g.id), {
          ..._toDocument(g, uid),
          'createdAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      }
      for (final c in contributions) {
        batch.set(
          _collectionFor(
            uid,
          ).doc(c.goalId).collection(_contributionsName).doc(c.id),
          {
            'contributionID': c.id,
            'goalID': c.goalId,
            'amount': c.amount,
            'contributedAt': Timestamp.fromDate(c.contributedAt),
          },
        );
      }
      await batch.commit();
      _guestItems.clear();
      _guestContributions.clear();
      notifyListeners();
    } catch (e) {
      debugPrint('Could not move guest goals to the account: $e');
    }
  }

  // ----------------------------------------------------------------
  // SavingsGoal  <->  Firestore Map   (field names follow the ERD)
  //   goalID, userID, goalName, icon, targetAmount, targetDate,
  //   savedAmt, status, createdAt, updatedAt
  // ----------------------------------------------------------------

  Map<String, dynamic> _toDocument(SavingsGoal g, String uid) {
    return {
      'goalID': g.id, // PK
      'userID': uid, // FK (USER.userID)
      'goalName': g.name,
      'icon': g.category.emoji,
      'category': g.category.name,
      'targetAmount': g.target,
      'targetDate': Timestamp.fromDate(g.targetDate),
      'savedAmt': g.saved,
      'status': g.isCompleted ? 'Completed' : 'In Progress',
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  /// Also understands the older field names (name / category / savedAmount),
  /// so goals saved before this change still load.
  SavingsGoal _fromDocument(String id, Map<String, dynamic> map) {
    final target = map['targetDate'];
    final saved =
        ((map['savedAmt'] ?? map['savedAmount']) as num?)?.toDouble() ?? 0;
    final targetAmount = (map['targetAmount'] as num?)?.toDouble() ?? 0;

    final icon = map['icon'];
    final legacyCategory = map['category'];
    final category = GoalCategory.fromStored(
      name: legacyCategory is String ? legacyCategory : null,
      emoji: icon is String ? icon : null,
    );

    // The ERD has no completedDate: a completed goal's updatedAt is used.
    DateTime? completedDate;
    if (targetAmount > 0 && saved >= targetAmount) {
      final legacy = map['completedDate'];
      final updated = map['updatedAt'];
      completedDate = legacy is Timestamp
          ? legacy.toDate()
          : (updated is Timestamp ? updated.toDate() : DateTime.now());
    }

    return SavingsGoal(
      id: id,
      name: (map['goalName'] ?? map['name']) as String? ?? '',
      category: category,
      target: targetAmount,
      saved: saved,
      targetDate: target is Timestamp ? target.toDate() : DateTime.now(),
      completedDate: completedDate,
    );
  }
}