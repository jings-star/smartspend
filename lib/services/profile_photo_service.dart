import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';

enum PhotoSource { gallery, camera }

/// A short message the screen can show as it is.
class ProfilePhotoException implements Exception {
  final String message;

  ProfilePhotoException(this.message);

  @override
  String toString() => message;
}

/// Picks a profile picture and saves it on the user's profile document:
///   users / {user id}   ->   photoBase64  (the picture turned into text)
///
/// The picture is shrunk to 400x400 first, so it stays small (about
/// 30-100 KB). A Firestore document can hold about 1 MB, so it fits easily,
/// and it needs no Firebase Storage (which requires the paid Blaze plan).
class ProfilePhotoService {
  static final ImagePicker _picker = ImagePicker();

  /// Safety limit for the text version of the picture.
  static const int _maxBase64Length = 600000;

  static DocumentReference<Map<String, dynamic>> _userDoc(String uid) {
    return FirebaseFirestore.instance.collection('users').doc(uid);
  }

  /// Lets the user pick a picture, shrinks it, and saves it.
  /// Returns false if the user cancelled.
  static Future<bool> pickAndSave(PhotoSource source) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw ProfilePhotoException('Please log in first.');

    final file = await _picker.pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 400,
      maxHeight: 400,
      imageQuality: 80,
    );
    if (file == null) return false; // cancelled

    final bytes = await file.readAsBytes();
    final encoded = base64Encode(bytes);
    if (encoded.length > _maxBase64Length) {
      throw ProfilePhotoException(
        'That picture is too large. Please choose a smaller one.',
      );
    }

    await _userDoc(user.uid).set(
      {'photoBase64': encoded},
      SetOptions(merge: true), // keep the other fields (name, email...)
    );
    return true;
  }

  static Future<void> remove() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    await _userDoc(user.uid).set(
      {'photoBase64': FieldValue.delete()},
      SetOptions(merge: true),
    );
  }

  /// Turns the saved text back into a picture (null if there is none).
  static Uint8List? decode(String? base64Text) {
    if (base64Text == null || base64Text.isEmpty) return null;
    try {
      return base64Decode(base64Text);
    } catch (_) {
      return null;
    }
  }
}
