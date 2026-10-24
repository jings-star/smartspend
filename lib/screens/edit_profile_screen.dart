import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:flutter/material.dart';

import '../services/profile_photo_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/app_text_field.dart';
import '../widgets/primary_button.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/round_back_button.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nickname = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _idController = TextEditingController();

  final _currentPw = TextEditingController();
  final _newPw = TextEditingController();
  final _confirmPw = TextEditingController();

  bool _showPassword = false;
  bool _saving = false;
  bool _loading = true;

  // Password change flow:
  //   1) user types the current password
  //   2) when they stop typing, it is checked automatically
  //   3) if correct, New / Confirm fields unlock
  //   4) on "Save Changes" a confirmation popup is shown first
  bool _currentVerified = false;
  bool _verifying = false;
  String? _currentError;
  Timer? _verifyTimer;
  int _verifyId = 0; // lets us ignore results of outdated checks
  String _lastCurrent = ''; // last text seen in the current-password field

  Uint8List? _photo; // picture saved in Firestore
  bool _photoBusy = false;

  User? get _user => FirebaseAuth.instance.currentUser;

  /// Only email+password accounts can change their password here.
  /// (Google sign-in accounts manage it in their Google account.)
  /// The email itself can never be edited on this screen.
  bool get _hasPassword =>
      _user?.providerData.any((p) => p.providerId == 'password') ?? false;

  DocumentReference<Map<String, dynamic>> get _doc =>
      FirebaseFirestore.instance.collection('users').doc(_user!.uid);

  @override
  void initState() {
    super.initState();
    _currentPw.addListener(_onCurrentChanged);
    _load();
  }

  /// Runs on every keystroke in "Current password": locks the new-password
  /// fields again, then checks the password automatically once the user
  /// stops typing for a moment.
  void _onCurrentChanged() {
    // A TextEditingController also notifies on cursor/focus changes. Ignore
    // those, or they cancel the check that is running and start a new one
    // forever.
    if (_currentPw.text == _lastCurrent) return;
    _lastCurrent = _currentPw.text;

    _verifyTimer?.cancel();
    _verifyId++; // any check still running is now outdated

    if (_currentVerified || _currentError != null || _verifying) {
      setState(() {
        if (_currentVerified) {
          _currentVerified = false;
          _newPw.clear();
          _confirmPw.clear();
        }
        _currentError = null;
        _verifying = false;
      });
    }

    // Firebase passwords are at least 6 characters, so don't bother
    // checking anything shorter.
    if (_currentPw.text.length >= 6) {
      _verifyTimer = Timer(const Duration(milliseconds: 700), _verifyCurrent);
    }
  }

  Future<void> _load() async {
    final user = _user;
    if (user == null) {
      // Guests should never reach this screen, but be safe.
      if (mounted) Navigator.pop(context);
      return;
    }
    _email.text = user.email ?? '';
    _nickname.text = user.displayName ?? '';
    _idController.text = user.uid.substring(0, 7).toUpperCase();
    try {
      final data = (await _doc.get()).data();
      if (data != null) {
        _nickname.text = (data['nickname'] as String?) ?? _nickname.text;
        _phone.text = (data['phone'] as String?) ?? '';
        final studentId = data['studentId'] as String?;
        if (studentId != null && studentId.isNotEmpty) {
          _idController.text = studentId;
        }
        _photo = ProfilePhotoService.decode(data['photoBase64'] as String?);
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _verifyTimer?.cancel();
    _currentPw.removeListener(_onCurrentChanged);
    for (final c in [
      _nickname,
      _email,
      _phone,
      _idController,
      _currentPw,
      _newPw,
      _confirmPw,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: AppTheme.body(13, color: Colors.white)),
      ),
    );
  }

  // ---------------------------------------------------------------- photo

  /// Tap the avatar: choose from gallery, take a photo, or remove it.
  /// The picture is saved straight away (no need to press "Save Changes").
  Future<void> _changePhoto() async {
    if (_photoBusy) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose from gallery'),
                onTap: () => Navigator.pop(ctx, 'gallery'),
              ),
              if (!kIsWeb)
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Take a photo'),
                  onTap: () => Navigator.pop(ctx, 'camera'),
                ),
              if (_photo != null)
                ListTile(
                  leading: Icon(
                    Icons.delete_outline,
                    color: AppTheme.resolveColor(AppColors.coral),
                  ),
                  title: Text(
                    'Remove photo',
                    style: TextStyle(color: AppTheme.resolveColor(AppColors.coral)),
                  ),
                  onTap: () => Navigator.pop(ctx, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;

    setState(() => _photoBusy = true);
    try {
      if (action == 'remove') {
        await ProfilePhotoService.remove();
      } else {
        final saved = await ProfilePhotoService.pickAndSave(
          action == 'camera' ? PhotoSource.camera : PhotoSource.gallery,
        );
        if (!saved) return; // cancelled (finally still resets _photoBusy)
      }
      // Reload the picture from Firestore.
      final doc = await _doc.get();
      if (mounted) {
        setState(() {
          _photo = ProfilePhotoService.decode(
            doc.data()?['photoBase64'] as String?,
          );
        });
      }
    } on ProfilePhotoException catch (e) {
      _snack(e.message);
    } catch (e, st) {
      debugPrint('Photo error: $e\n$st');
      _snack('Could not update your photo. Please try again.');
    } finally {
      if (mounted) setState(() => _photoBusy = false);
    }
  }

  // ------------------------------------------------------------- password

  /// Checks the current password with Firebase (called automatically after
  /// the user stops typing). If correct, unlocks the New password / Confirm
  /// fields.
  Future<void> _verifyCurrent() async {
    final user = _user;
    final pw = _currentPw.text;
    if (user == null || pw.isEmpty || !mounted) return;

    final id = ++_verifyId;
    setState(() {
      _verifying = true;
      _currentError = null;
    });

    try {
      final cred = EmailAuthProvider.credential(
        email: user.email!,
        password: pw,
      );
      await user.reauthenticateWithCredential(cred);
      if (!mounted || id != _verifyId) return; // user kept typing
      setState(() => _currentVerified = true);
    } on FirebaseAuthException catch (e) {
      if (!mounted || id != _verifyId) return;
      setState(() {
        _currentVerified = false;
        if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
          _currentError = 'Current password is incorrect.';
        } else if (e.code == 'too-many-requests') {
          _currentError = 'Too many attempts. Please try again later.';
        } else {
          _currentError = e.message ?? 'Could not verify your password.';
        }
      });
    } catch (_) {
      if (!mounted || id != _verifyId) return;
      setState(() {
        _currentError = 'Could not verify. Check your connection.';
      });
    } finally {
      if (mounted && id == _verifyId) setState(() => _verifying = false);
    }
  }

  /// Popup asked before the password is really changed.
  Future<bool> _confirmPasswordChange() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Change password?', style: AppTheme.heading(20)),
        content: Text(
          'Your password will be changed. Use the new password the next '
          'time you log in.',
          style: AppTheme.body(13, color: AppTheme.resolveColor(AppColors.textMuted)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: AppTheme.body(13, weight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Confirm',
              style: AppTheme.body(
                13,
                weight: FontWeight.w700,
                color: AppTheme.resolveColor(AppColors.terracotta),
              ),
            ),
          ),
        ],
      ),
    );
    return ok ?? false;
  }

  // ----------------------------------------------------------------- save

  Future<void> _save() async {
    // The user typed something in the password section but never verified.
    final touchedPassword =
        _hasPassword &&
        _showPassword &&
        (_currentPw.text.isNotEmpty ||
            _newPw.text.isNotEmpty ||
            _confirmPw.text.isNotEmpty);
    if (touchedPassword && !_currentVerified) {
      _snack('Please verify your current password first.');
      return;
    }

    if (!(_formKey.currentState?.validate() ?? false)) return;
    final user = _user;
    if (user == null) return;

    final changingPassword =
        _hasPassword &&
        _showPassword &&
        _currentVerified &&
        _newPw.text.isNotEmpty;

    if (changingPassword && _newPw.text != _confirmPw.text) {
      _snack('Passwords do not match.');
      return;
    }

    // Ask for confirmation BEFORE saving anything.
    if (changingPassword) {
      final confirmed = await _confirmPasswordChange();
      if (!confirmed || !mounted) return;
    }

    setState(() => _saving = true);

    try {
      // 1) Nickname + phone (merge: true keeps photoBase64 and other fields)
      final nickname = _nickname.text.trim();
      await user.updateDisplayName(nickname);
      await _doc.set({
        'nickname': nickname,
        'phone': _phone.text.trim(),
      }, SetOptions(merge: true));

      // 2) Password (the current password was already verified above)
      if (changingPassword) {
        await user.updatePassword(_newPw.text);
      }

      if (!mounted) return;
      setState(() => _saving = false);
      _snack(
        changingPassword ? 'Profile and password updated.' : 'Profile updated.',
      );
      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      switch (e.code) {
        case 'wrong-password':
        case 'invalid-credential':
          _snack('Current password is incorrect.');
          break;
        case 'requires-recent-login':
          _snack('Please log out and log in again, then retry.');
          break;
        case 'weak-password':
          _snack('New password is too weak.');
          break;
        default:
          _snack(e.message ?? 'Something went wrong.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      _snack('Could not save. Check your connection and try again.');
    }
  }

  // ----------------------------------------------------------- validators

  String? _validateNew(String? v) {
    if (!_showPassword || !_currentVerified) return null;
    final value = v ?? '';
    if (value.isEmpty) return null; // not changing the password
    if (value.length < 8) return 'Use at least 8 characters';
    if (value == _currentPw.text) {
      return 'New password must be different from the current one';
    }
    return null;
  }

  // ------------------------------------------------------------------ UI

  /// Status text under the "Current password" field (checked automatically).
  Widget _statusRow() {
    Widget status;
    if (_verifying) {
      status = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.resolveColor(AppColors.terracotta),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Checking...',
            style: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.textMuted)),
          ),
        ],
      );
    } else if (_currentVerified) {
      status = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle, size: 16, color: AppTheme.resolveColor(AppColors.sage)),
          const SizedBox(width: 6),
          Text(
            'Password verified',
            style: AppTheme.body(
              12,
              weight: FontWeight.w700,
              color: AppTheme.resolveColor(AppColors.sage),
            ),
          ),
        ],
      );
    } else if (_currentError != null) {
      status = Text(
        _currentError!,
        style: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.coral)),
      );
    } else {
      return const SizedBox.shrink(); // nothing to show yet
    }

    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(alignment: Alignment.centerLeft, child: status),
    );
  }

  /// Live "Passwords match / do not match" text under the confirm field,
  /// in the same style as the "Password verified" text.
  Widget _matchRow() {
    return AnimatedBuilder(
      animation: Listenable.merge([_newPw, _confirmPw]),
      builder: (_, __) {
        if (!_currentVerified ||
            _newPw.text.isEmpty ||
            _confirmPw.text.isEmpty) {
          return const SizedBox.shrink();
        }
        final match = _newPw.text == _confirmPw.text;
        final color = match ? AppTheme.resolveColor(AppColors.sage) : AppTheme.resolveColor(AppColors.coral);
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  match ? Icons.check_circle : Icons.cancel,
                  size: 16,
                  color: color,
                ),
                const SizedBox(width: 6),
                Text(
                  match ? 'Passwords match' : 'Passwords do not match',
                  style: AppTheme.body(
                    12,
                    weight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Greys out and blocks taps/focus on a field until [enabled] is true.
  Widget _lockable({required bool enabled, required Widget child}) {
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: IgnorePointer(
        ignoring: !enabled,
        child: ExcludeFocus(excluding: !enabled, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Scaffold(
        backgroundColor: AppTheme.resolveColor(AppColors.background),
        body: Center(
          child: CircularProgressIndicator(color: AppTheme.resolveColor(AppColors.terracotta)),
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              SizedBox(
                height: 36,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: RoundBackButton(),
                    ),
                    Text('Edit profile', style: AppTheme.heading(17)),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              Center(
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _nickname,
                  builder: (_, v, __) => Stack(
                    alignment: Alignment.center,
                    children: [
                      ProfileAvatar(
                        initial: v.text.isEmpty ? '?' : v.text[0].toUpperCase(),
                        photoBytes: _photo,
                        photoUrl: _user?.photoURL, // Google picture fallback
                        size: 66,
                        showEditBadge: true,
                        onTap: _changePhoto,
                      ),
                      if (_photoBusy)
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppTheme.resolveColor(AppColors.terracotta),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              _InlineField(
                label: 'ID',
                controller: _idController,
                readOnly: true,
              ),
              const SizedBox(height: 12),
              _InlineField(label: 'NICKNAME', controller: _nickname),
              const SizedBox(height: 12),
              _InlineField(
                label: 'EMAIL',
                controller: _email,
                readOnly: true, // email cannot be changed
                keyboardType: TextInputType.emailAddress,
              ),
              const SizedBox(height: 12),
              _InlineField(
                label: 'PHONE NUMBER',
                controller: _phone,
                hint: 'Add phone number',
                keyboardType: TextInputType.phone,
                action: TextInputAction.done,
              ),
              if (_hasPassword) ...[
                const SizedBox(height: 22),
                Divider(color: AppTheme.resolveColor(AppColors.border), height: 1),
                const SizedBox(height: 10),
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _showPassword = !_showPassword),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppTheme.resolveColor(AppColors.coralTint),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.lock_outline,
                            size: 20,
                            color: AppTheme.resolveColor(AppColors.coral),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            'Change password',
                            style: AppTheme.body(13.5, weight: FontWeight.w700),
                          ),
                        ),
                        AnimatedRotation(
                          turns: _showPassword ? 0.5 : 0,
                          duration: const Duration(milliseconds: 200),
                          child: Icon(
                            Icons.keyboard_arrow_down,
                            size: 22,
                            color: AppTheme.resolveColor(AppColors.textFaint),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  alignment: Alignment.topCenter,
                  child: _showPassword
                      ? Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: Column(
                            children: [
                              AppTextField(
                                label: 'Current password',
                                hint: 'Enter current password',
                                icon: Icons.lock_outline,
                                controller: _currentPw,
                                isPassword: true,
                                validator: (_) => null,
                              ),
                              _statusRow(),
                              const SizedBox(height: 16),
                              _lockable(
                                enabled: _currentVerified,
                                child: AppTextField(
                                  label: 'New password',
                                  hint: 'At least 8 characters',
                                  icon: Icons.lock_outline,
                                  controller: _newPw,
                                  isPassword: true,
                                  validator: _validateNew,
                                ),
                              ),
                              const SizedBox(height: 16),
                              _lockable(
                                enabled: _currentVerified,
                                child: AppTextField(
                                  label: 'Confirm new password',
                                  hint: 'Repeat new password',
                                  icon: Icons.lock_outline,
                                  controller: _confirmPw,
                                  isPassword: true,
                                  textInputAction: TextInputAction.done,
                                  validator: (_) => null,
                                ),
                              ),
                              _matchRow(),
                            ],
                          ),
                        )
                      : const SizedBox(width: double.infinity),
                ),
              ],
              const SizedBox(height: 22),
              PrimaryButton(
                label: 'Save Changes',
                color: AppTheme.resolveColor(AppColors.sage),
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Label on the left, value on the right, all in one rounded box.
class _InlineField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool readOnly;
  final String? hint;
  final TextInputType keyboardType;
  final TextInputAction action;

  const _InlineField({
    required this.label,
    required this.controller,
    this.readOnly = false,
    this.hint,
    this.keyboardType = TextInputType.text,
    this.action = TextInputAction.next,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.paper),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: AppTheme.body(
              11,
              weight: FontWeight.w700,
              color: AppTheme.resolveColor(AppColors.textFaint),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: controller,
              readOnly: readOnly,
              keyboardType: keyboardType,
              textInputAction: action,
              textAlign: TextAlign.right,
              cursorColor: AppTheme.resolveColor(AppColors.terracotta),
              style: AppTheme.body(13, weight: FontWeight.w700),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hint,
                hintStyle: AppTheme.body(13, color: AppTheme.resolveColor(AppColors.textFaint)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
