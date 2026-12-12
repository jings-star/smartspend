import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';


class ReceiptData {
  final String? merchant;
  final double? total;
  final DateTime? date;

  final String imagePath;

  final String rawText;

  const ReceiptData({
    required this.imagePath,
    required this.rawText,
    this.merchant,
    this.total,
    this.date,
  });

  bool get foundAnything => merchant != null || total != null || date != null;
}

class ReceiptLine {
  final String text;
  final double top;
  final double height;
  const ReceiptLine(this.text, this.top, this.height);
}

class ReceiptScanner {
  ReceiptScanner._();

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static Future<XFile?> pick(ImageSource source) => ImagePicker().pickImage(
        source: source,
        maxWidth: 2200,
        imageQuality: 90,
      );

  static Future<ReceiptData> scan(XFile file) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result =
          await recognizer.processImage(InputImage.fromFilePath(file.path));
      final lines = _linesOf(result);
      debugPrint('OCR TEXT >>>\n${result.text}\n<<< OCR TEXT');
      final geo = _geoOf(result);
      final saved = await _keep(file);
      return ReceiptData(
        imagePath: saved,
        rawText: result.text,
        merchant: parseMerchantFromGeometry(geo) ?? parseMerchant(lines),
        total: parseTotal(lines),
        date: parseDate(lines),
      );
    } finally {
      recognizer.close();
    }
  }

  static Future<String> _keep(XFile file) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final folder = Directory(p.join(dir.path, 'receipts'));
      if (!await folder.exists()) await folder.create(recursive: true);
      final dest = p.join(folder.path,
          '${DateTime.now().millisecondsSinceEpoch}${p.extension(file.path)}');
      await File(file.path).copy(dest);
      return dest;
    } catch (_) {
      return file.path;
    }
  }

  static List<ReceiptLine> _geoOf(RecognizedText t) => [
        for (final b in t.blocks)
          for (final l in b.lines)
            if (l.text.trim().isNotEmpty)
              ReceiptLine(l.text.trim(), l.boundingBox.top.toDouble(),
                  l.boundingBox.height.toDouble()),
      ];

  static List<String> _linesOf(RecognizedText t) => [
        for (final b in t.blocks)
          for (final l in b.lines)
            if (l.text.trim().isNotEmpty) l.text.trim(),
      ];

  // ---------------------------------------------------------------------
  // Parsing (public + pure so it can be unit tested without a camera)
  // ---------------------------------------------------------------------

  // 1,234.50 | 12.30 | 12,30 (comma decimals)
  static final _money = RegExp(r'(?<![\d.,])(\d{1,3}(?:[,\s]\d{3})*[.,]\d{2}|\d+[.,]\d{2})(?![\d])');

  static double? _toDouble(String s) {
    var v = s.replaceAll(RegExp(r'\s'), '');
    final lastDot = v.lastIndexOf('.');
    final lastComma = v.lastIndexOf(',');
    if (lastComma > lastDot) {
      // 12,30 or 1.234,50 -> comma is the decimal separator
      v = v.replaceAll('.', '').replaceAll(',', '.');
    } else {
      v = v.replaceAll(',', '');
    }
    return double.tryParse(v);
  }

  static List<double> _amountsIn(String line) => [
        for (final m in _money.allMatches(line))
          if (_toDouble(m.group(1)!) != null) _toDouble(m.group(1)!)!,
      ];

  // English + Malay receipt wording.
  static final _totalWords = RegExp(
      r'(grand\s*total|total\s*(due|amount|payable|bayaran)?|amount\s*due|jumlah|jumlah\s*bayaran|net\s*total|balance\s*due)',
      caseSensitive: false);
  static final _notTotalWords = RegExp(
      r'(sub\s*-?\s*total|total\s*(item|qty|quantity|discount|saving)|tax|sst|gst|service|rounding|change|baki|cash|tunai|tendered|points?)',
      caseSensitive: false);

  static double? parseTotal(List<String> lines) {
    final candidates = <double>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (!_totalWords.hasMatch(line) || _notTotalWords.hasMatch(line)) {
        continue;
      }
      var amounts = _amountsIn(line);
      // OCR often puts the number on the next line.
      if (amounts.isEmpty && i + 1 < lines.length) {
        amounts = _amountsIn(lines[i + 1]);
      }
      candidates.addAll(amounts);
    }
    if (candidates.isNotEmpty) {
      // "Total" can appear several times (per-section); the biggest is the bill.
      return candidates.reduce((a, b) => a > b ? a : b);
    }
    // Fallback: the largest money-looking value on the receipt.
    final all = [for (final l in lines) ..._amountsIn(l)];
    if (all.isEmpty) return null;
    return all.reduce((a, b) => a > b ? a : b);
  }

  static const _monthNames = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'mei': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'ogo': 8, 'sep': 9, 'oct': 10, 'okt': 10,
    'nov': 11, 'dec': 12, 'dis': 12,
  };

  static DateTime? parseDate(List<String> lines) {
    // dd/mm/yyyy. OCR sometimes splits the year ("20 18"), so allow a space
    // inside 19xx/20xx, but never swallow a following time like "20 10:35".
    final numeric = RegExp(
        r'\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{4}|(?:19|20)\s?\d{2}(?![\d:])|\d{2})(?!\d)');
    final iso = RegExp(r'\b(\d{4})[/\-.](\d{1,2})[/\-.](\d{1,2})\b');
    final named = RegExp(r'\b(\d{1,2})\s*([A-Za-z]{3})[a-z]*\.?,?\s*(\d{2,4})\b');
    final now = DateTime.now();

    DateTime? make(int y, int m, int d) {
      if (y < 100) y += 2000;
      if (m < 1 || m > 12 || d < 1 || d > 31) return null;
      final dt = DateTime(y, m, d, now.hour, now.minute);
      if (dt.month != m) return null; // e.g. 31 Feb rolled over
      if (dt.isAfter(now.add(const Duration(days: 1)))) return null;
      if (y < 2000) return null;
      return dt;
    }

    for (final line in lines) {
      final a = iso.firstMatch(line);
      if (a != null) {
        final d = make(int.parse(a.group(1)!), int.parse(a.group(2)!),
            int.parse(a.group(3)!));
        if (d != null) return d;
      }
      final b = numeric.firstMatch(line);
      if (b != null) {
        // Malaysian receipts are day-first.
        final d = make(int.parse(b.group(3)!.replaceAll(RegExp(r'\s'), '')),
            int.parse(b.group(2)!), int.parse(b.group(1)!));
        if (d != null) return d;
      }
      final c = named.firstMatch(line);
      if (c != null) {
        final m = _monthNames[c.group(2)!.toLowerCase()];
        if (m != null) {
          final d = make(int.parse(c.group(3)!), m, int.parse(c.group(1)!));
          if (d != null) return d;
        }
      }
    }
    return null;
  }

  static final _junkLine = RegExp(
      r'(receipt|invoice|tax|gst|sst|tel|phone|fax|www\.|\.com|@|jalan|lorong|no\.\s*\d|cashier|date|time|bil|resit)',
      caseSensitive: false);

  // "SERVER: MARIA", "TABLE 12", "GUESTS 2" etc. are never the shop name.
  static final _labelLine = RegExp(
      r'(:|server|guests?|table|cashier|receipt|invoice|order|card|type|entry|status|ref\b|total|qty|item)',
      caseSensitive: false);

  /// Shop names are printed biggest. Look at the top third of the receipt
  /// and pick the tallest acceptable line (OCR block order can't fool this).
  static String? parseMerchantFromGeometry(List<ReceiptLine> lines) {
    if (lines.isEmpty) return null;
    final sorted = [...lines]..sort((a, b) => a.top.compareTo(b.top));
    final bottom = sorted.map((l) => l.top + l.height).reduce((a, b) => a > b ? a : b);
    final limit = sorted.first.top + (bottom - sorted.first.top) * 0.33;

    ReceiptLine? best;
    for (final l in sorted.where((l) => l.top <= limit)) {
      if (!_acceptable(l.text)) continue;
      if (best == null || l.height > best.height * 1.05) best = l;
    }
    if (best == null) return null;

    // A name can wrap over two equally tall lines ("DINEFINE" / "RESTAURANT").
    final parts = [
      for (final l in sorted.where((l) => l.top <= limit))
        if (_acceptable(l.text) && (l.height - best.height).abs() <= best.height * 0.2)
          l.text,
    ];
    return _tidy(parts.take(2).join(' '));
  }

  static bool _acceptable(String line) {
    final letters = RegExp(r'[A-Za-z]').allMatches(line).length;
    return letters >= 3 &&
        !_junkLine.hasMatch(line) &&
        !_labelLine.hasMatch(line) &&
        _amountsIn(line).isEmpty &&
        !RegExp(r'^\d').hasMatch(line); // street numbers etc.
  }

  static String _tidy(String s) => s
      .replaceAll(RegExp(r'[^A-Za-z0-9&\x27\-\s]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');

  /// Fallback: the shop name is usually one of the first few lines.
  static String? parseMerchant(List<String> lines) {
    for (final line in lines.take(6)) {
      final letters = RegExp(r'[A-Za-z]').allMatches(line).length;
      if (letters < 3) continue;
      if (_junkLine.hasMatch(line) || _labelLine.hasMatch(line)) continue;
      if (_amountsIn(line).isNotEmpty) continue;
      final cleaned = line
          .replaceAll(RegExp(r'[^A-Za-z0-9&\x27\-\s]'), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (cleaned.length < 3) continue;
      return cleaned
          .split(' ')
          .map((w) =>
              w.isEmpty ? w : w[0].toUpperCase() + w.substring(1).toLowerCase())
          .join(' ');
    }
    return null;
  }
}
