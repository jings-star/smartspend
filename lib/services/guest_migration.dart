import 'package:firebase_auth/firebase_auth.dart';

import 'budget_store.dart';
import 'expense_repository.dart';
import 'payment_repository.dart';
import 'recurring_store.dart';
import 'tax_relief_repository.dart';
import 'transaction_repository.dart';

Future<void> migrateGuestData() async {
  final remap = await PaymentRepository.instance.migrateGuestData();
  RecurringStore.instance.remapGuestPaymentIds(remap);
  TransactionRepository.instance.remapGuestPaymentIds(remap);
  await RecurringStore.instance.migrateGuestData();
  await TransactionRepository.instance.migrateGuestData();
  await BudgetStore.instance.migrateGuestData();
  await TaxReliefRepository.instance.migrateGuestData();

  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return;

  final memory = MemoryExpenseRepository.instance;
  final guestItems = memory.items;
  if (guestItems.isEmpty) return;

  final cloud = FirestoreExpenseRepository(user.uid);
  for (final e in guestItems) {
    await cloud.add(e);
  }
  memory.clear();
}


