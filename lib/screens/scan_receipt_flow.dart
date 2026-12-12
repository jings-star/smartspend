import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/transaction_item.dart';
import '../services/receipt_scanner.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'add_transaction_screen.dart';


Future<List<TransactionItem>?> startReceiptScan(
  BuildContext context, {
  List<TransactionItem> existing = const [],
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);

  if (!ReceiptScanner.isSupported) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Receipt scanning works on Android and iOS only')));
    return null;
  }

  final source = await _pickSource(context);
  if (source == null || !context.mounted) return null;

  XFile? photo;
  try {
    photo = await ReceiptScanner.pick(source);
  } catch (e) {
    messenger.showSnackBar(
        SnackBar(content: Text('Could not open the camera or gallery: $e')));
    return null;
  }
  if (photo == null || !context.mounted) return null;

  // Blocking progress dialog while OCR runs.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: Center(
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.resolveColor(AppColors.paper),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 16),
              Text('Reading receipt…',
                  style: AppTheme.body(13, weight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    ),
  );

  ReceiptData? data;
  Object? error;
  try {
    data = await ReceiptScanner.scan(photo);
  } catch (e) {
    error = e;
  }
  if (navigator.mounted) navigator.pop(); // close the progress dialog
  if (!context.mounted) return null;

  if (data == null) {
    messenger.showSnackBar(SnackBar(content: Text('Could not read receipt: $error')));
    return null;
  }
  if (!data.foundAnything) {
    messenger.showSnackBar(const SnackBar(
        content: Text('Could not find any details. Please fill them in.')));
  } else {
    messenger.showSnackBar(
        const SnackBar(content: Text('Receipt scanned. Please check the details.')));
  }

  return navigator.push<List<TransactionItem>>(
    MaterialPageRoute(
      builder: (_) => AddTransactionScreen(existing: existing, prefill: data),
    ),
  );
}

Future<ImageSource?> _pickSource(BuildContext context) {
  return showModalBottomSheet<ImageSource>(
    context: context,
    backgroundColor: AppTheme.resolveColor(AppColors.paper),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Scan receipt', style: AppTheme.heading(18)),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text('Take a photo',
                  style: AppTheme.body(14, weight: FontWeight.w600)),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.photo_library_outlined),
              title: Text('Choose from gallery',
                  style: AppTheme.body(14, weight: FontWeight.w600)),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
          ],
        ),
      ),
    ),
  );
}
