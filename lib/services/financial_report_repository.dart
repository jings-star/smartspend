import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';


class FinancialReportRepository {
  FinancialReportRepository._();
  static final FinancialReportRepository instance =
      FinancialReportRepository._();

  CollectionReference<Map<String, dynamic>>? _collection() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    return FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('financialReports');
  }

  DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);


  String? generateReport({
    required DateTime rangeStart,
    required DateTime rangeEnd,
    required String sectionsIncluded,
    required String filePath,
  }) {
    final col = _collection();
    final user = FirebaseAuth.instance.currentUser;
    if (col == null || user == null) return null;

    final id = DateTime.now().microsecondsSinceEpoch.toString();
    col
        .doc(id)
        .set({
          'reportID': id,
          'userID': user.uid,
          'rangeStart': Timestamp.fromDate(_dateOnly(rangeStart)),
          'rangeEnd': Timestamp.fromDate(_dateOnly(rangeEnd)),
          'sectionsIncluded': sectionsIncluded,
          'filePath': filePath,
          'generatedAt': Timestamp.fromDate(DateTime.now()),
        })
        .catchError((Object e) {
          debugPrint('Could not save report record: $e');
        });
    return id;
  }

  void exportReport(String reportId, String filePath) {
    final col = _collection();
    if (col == null) return;
    col.doc(reportId).update({'filePath': filePath}).catchError((Object e) {
      debugPrint('Could not update report record: $e');
    });
  }
}
