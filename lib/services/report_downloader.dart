import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

/// What the Download button tells the user afterwards.
class DownloadResult {
  const DownloadResult(this.message, {this.uri});

  final String message;

  /// Android content:// address of the saved file (null on web / iOS / fallback).
  final String? uri;
}


class ReportDownloader {
  ReportDownloader._();

  static const _channel = MethodChannel('smartspend/downloads');

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Returns null only if a future fallback needs to report "cancelled".
  static Future<DownloadResult?> savePdf({
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (_isAndroid) {
      try {
        final allowed =
            await _channel.invokeMethod<bool>(
              'requestNotificationPermission',
            ) ??
            false;
        final uri = await _channel.invokeMethod<String>('savePdfToDownloads', {
          'name': fileName,
          'bytes': bytes,
        });
        return DownloadResult(
          allowed
              ? '$fileName was saved to your Downloads folder.\n'
                    'Pull down the notification bar and tap "Download complete" to open it.'
              : '$fileName was saved to your Downloads folder.\n'
                    'Notifications are turned off for SmartSpend, so tap Open below '
                    'or find the file in your Files app.',
          uri: uri,
        );
      } on PlatformException catch (e) {
        debugPrint('Native download failed (${e.code}): ${e.message}');
      } on MissingPluginException {
        debugPrint('Native download channel not found - using the fallback');
      }
    }

    // Fallback (web / iOS / old Android): uses the printing package.
    await Printing.sharePdf(bytes: bytes, filename: fileName);
    if (kIsWeb) {
      return const DownloadResult('Your browser is downloading the PDF.');
    }
    return DownloadResult('$fileName is ready - choose where to save it.');
  }

  /// Opens a saved PDF in the phone's PDF viewer (Android only).
  static Future<void> openPdf(String uri) async {
    try {
      await _channel.invokeMethod<void>('openPdf', {'uri': uri});
    } on PlatformException catch (e) {
      debugPrint('Could not open PDF (${e.code}): ${e.message}');
    }
  }
}
