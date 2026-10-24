import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/app_entry_preferences.dart';
import '../services/currency_data.dart';
import '../services/financial_profile_store.dart';
import '../services/guest_mode.dart';
import '../services/preferences_store.dart';
import '../services/profile_photo_service.dart';
import '../services/user_type_profile.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/ai_insight_card.dart';
import '../widgets/guest_banner.dart';
import '../widgets/logout_sheet.dart';
import '../widgets/profile_avatar.dart';
import 'category_screen.dart';
import 'edit_profile_screen.dart';
import 'payment_methods_screen.dart';
import 'preferences_screen.dart';
import 'recurring_screen.dart';
import '../widgets/primary_button.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _nickname = 'Guest';
  Uint8List? _photo; // picture saved in Firestore
  String? _photoUrl; // Google picture (if they logged in with Google)
  StreamSubscription<User?>? _authSub;

  bool get _isGuest => FirebaseAuth.instance.currentUser == null;

  int _daysTracking = 0;
  int _logged = 0;
  int _thisMonth = 0;

  @override
  void initState() {
    super.initState();
    _loadUser();
    _loadStats();
    PreferencesStore.load();
    // The AI financial profile (label + tips). Safe to call more than once.
    FinancialProfileStore.start();
    // Rebuild whenever the user logs in or out.
    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted) return;
      setState(() {});
      _loadUser();
      _loadStats();
      if (user != null) PreferencesStore.load();
    });
  }

  /// Real stats. Assumes transactions live at users/{uid}/transactions
  /// with a `date` field (Timestamp).
  ///  - Days tracking: days since the account was created
  ///  - Logged: total number of transactions
  ///  - This month: transactions dated in the current month
  Future<void> _loadStats() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _daysTracking = 0;
          _logged = 0;
          _thisMonth = 0;
        });
      }
      return;
    }

    final now = DateTime.now();
    final created = user.metadata.creationTime ?? now;
    final days =
        DateTime(now.year, now.month, now.day)
            .difference(DateTime(created.year, created.month, created.day))
            .inDays +
        1;

    var logged = 0;
    var thisMonth = 0;
    try {
      final col = FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .collection('transactions');

      final total = await col.count().get();
      final month = await col
          .where(
            'date',
            isGreaterThanOrEqualTo: Timestamp.fromDate(
              DateTime(now.year, now.month),
            ),
          )
          .count()
          .get();

      logged = total.count ?? 0;
      thisMonth = month.count ?? 0;
    } catch (_) {
      // offline etc.: keep zeros
    }

    if (mounted) {
      setState(() {
        _daysTracking = days;
        _logged = logged;
        _thisMonth = thisMonth;
      });
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _loadUser() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      if (mounted) {
        setState(() {
          _nickname = 'Guest';
          _photo = null;
          _photoUrl = null;
        });
      }
      return;
    }
    String name = user.displayName ?? user.email?.split('@').first ?? 'User';
    Uint8List? photo;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final saved = doc.data()?['nickname'] as String?;
      if (saved != null && saved.trim().isNotEmpty) name = saved;
      photo = ProfilePhotoService.decode(doc.data()?['photoBase64'] as String?);
    } catch (_) {
      // offline etc.: keep the fallback name
    }
    if (mounted) {
      setState(() {
        _nickname = name;
        _photo = photo;
        _photoUrl = user.photoURL;
      });
    }
  }

  /// Tap the avatar: choose from gallery, take a photo, or remove it.
  Future<void> _changePhoto() async {
    if (_isGuest) return _askToLogin();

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
                    style: TextStyle(
                      color: AppTheme.resolveColor(AppColors.coral),
                    ),
                  ),
                  onTap: () => Navigator.pop(ctx, 'remove'),
                ),
            ],
          ),
        ),
      ),
    );
    if (action == null || !mounted) return;

    try {
      if (action == 'remove') {
        await ProfilePhotoService.remove();
      } else {
        final saved = await ProfilePhotoService.pickAndSave(
          action == 'camera' ? PhotoSource.camera : PhotoSource.gallery,
        );
        if (!saved) return; // the user cancelled
      }
      await _loadUser(); // show the new picture
    } on ProfilePhotoException catch (e) {
      _snack(e.message);
    } catch (_) {
      _snack('Could not update your photo. Please try again.');
    }
  }

  /// Guests cannot use account features: send them to log in.
  void _askToLogin() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        title: Text('Log in required', style: AppTheme.heading(20)),
        content: Text(
          'Log in or create an account to use this feature and save your data.',
          style: AppTheme.body(
            13,
            color: AppTheme.resolveColor(AppColors.textMuted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Not now',
              style: AppTheme.body(13, weight: FontWeight.w700),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              GuestMode.isGuest.value = false; // AuthGate shows login
            },
            child: Text(
              'Log in',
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
  }

  /// Tells the app "this is not a guest", so AuthGate shows the Login screen
  /// (not the landing page) once nobody is signed in.
  /// We do NOT open LoginScreen ourselves: AuthGate does that.
  Future<void> _prepareLoginScreen() async {
    GuestMode.isGuest.value = false;
    await AppEntryPreferences.chooseAccount();
  }

  Future<void> _logout() async {
    final confirmed = await showLogoutSheet(context);
    if (!confirmed || !mounted) return;

    await _prepareLoginScreen();
    await FirebaseAuth.instance.signOut();
    PreferencesStore.reset();
    FinancialProfileStore.reset(); // the next user must not see this label
    // No Navigator here: AuthGate sees that nobody is logged in and shows Login.
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  /// Asks the user to prove who they are before a sensitive action.
  /// Returns true if re-authentication succeeded.
  Future<bool> _reauthenticate(User user) async {
    final isPasswordUser = user.providerData.any(
      (p) => p.providerId == 'password',
    );

    try {
      if (isPasswordUser) {
        final controller = TextEditingController();
        final password = await showDialog<String>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: AppTheme.resolveColor(AppColors.paper),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            title: Text('Confirm your password', style: AppTheme.heading(20)),
            content: TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Current password'),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Cancel',
                  style: AppTheme.body(13, weight: FontWeight.w700),
                ),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, controller.text),
                child: Text(
                  'Confirm',
                  style: AppTheme.body(
                    13,
                    weight: FontWeight.w700,
                    color: AppTheme.resolveColor(AppColors.coral),
                  ),
                ),
              ),
            ],
          ),
        );
        if (password == null || password.isEmpty) return false;

        final cred = EmailAuthProvider.credential(
          email: user.email!,
          password: password,
        );
        await user.reauthenticateWithCredential(cred);
        return true;
      }

      // Google sign-in users
      if (kIsWeb) {
        await user.reauthenticateWithPopup(GoogleAuthProvider());
      } else {
        await user.reauthenticateWithProvider(GoogleAuthProvider());
      }
      return true;
    } on FirebaseAuthException catch (e) {
      if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
        _snack('Password is incorrect.');
      } else if (e.code != 'popup-closed-by-user' &&
          e.code != 'cancelled-popup-request') {
        _snack(e.message ?? 'Could not verify your identity.');
      }
      return false;
    }
  }

  Future<void> _deleteAccount() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Re-authenticate FIRST so we never delete data and then fail on
    // user.delete().
    final ok = await _reauthenticate(user);
    if (!ok || !mounted) return;

    try {
      // Removes the profile document. If you store expenses etc. under
      // users/{uid}/..., delete those too (or use a Cloud Function).
      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .delete();

      await _prepareLoginScreen();
      await user.delete();
      PreferencesStore.reset();
      FinancialProfileStore.reset();
      // AuthGate shows Login by itself once the account is gone.
    } on FirebaseAuthException catch (e) {
      _snack(e.message ?? 'Could not delete account.');
    } catch (_) {
      _snack('Could not delete account. Check your connection and try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final guest = _isGuest;
    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: RefreshIndicator(
          // Pull down to refresh the stats and the AI profile.
          onRefresh: () async {
            await _loadStats();
            await FinancialProfileStore.refresh();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              _TitleBar(),
              const SizedBox(height: 16),
              if (guest) const GuestBanner(),
              _Header(
                name: _nickname,
                initial: _nickname.isEmpty ? '?' : _nickname[0].toUpperCase(),
                photoBytes: _photo,
                photoUrl: _photoUrl,
                onAvatarTap: _changePhoto,
              ),
              const SizedBox(height: 18),
              _StatsCard(
                days: _daysTracking,
                logged: _logged,
                thisMonth: _thisMonth,
              ),
              // AI tips that match the profile label above. They change when the
              // user type changes (Student / Working Adult).
              AnimatedBuilder(
                animation: FinancialProfileStore.profile,
                builder: (_, __) {
                  final p = FinancialProfileStore.profile.value;
                  if (p == null) return const SizedBox.shrink();
                  final lines = [
                    if (p.summary.isNotEmpty) p.summary,
                    ...p.tips,
                  ];
                  if (lines.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: AiInsightCard(insights: lines),
                  );
                },
              ),
              const SizedBox(height: 16),
              _MenuCard(
                items: [
                  _MenuItem(
                    title: 'Edit profile',
                    icon: Icons.manage_accounts_outlined,
                    tint: AppTheme.resolveColor(AppColors.terracottaTint),
                    onTap: () async {
                      if (guest) return _askToLogin();
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const EditProfileScreen(),
                        ),
                      );
                      _loadUser(); // refresh name after editing
                    },
                  ),
                  _MenuItem(
                    title: 'Payment Method',
                    icon: Icons.credit_card_outlined,
                    tint: AppTheme.resolveColor(AppColors.terracottaTint),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PaymentMethodsScreen(),
                      ),
                    ),
                  ),
                  _MenuItem(
                    title: 'Preferences',
                    icon: Icons.pie_chart_outline,
                    tint: AppTheme.resolveColor(AppColors.sageTint),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PreferencesScreen(),
                      ),
                    ),
                  ),
                  _MenuItem(
                    title: 'Recurring Transactions',
                    icon: Icons.event_repeat_outlined,
                    tint: AppTheme.resolveColor(AppColors.goldTint),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const RecurringScreen(),
                      ),
                    ),
                  ),
                  _MenuItem(
                    title: 'Categories',
                    icon: Icons.sell_outlined,
                    tint: AppTheme.resolveColor(AppColors.coralTint),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CategoryScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (!guest) ...[
                _PillButton(
                  label: 'Log out',
                  icon: Icons.logout,
                  color: AppTheme.resolveColor(AppColors.text),
                  onTap: _logout,
                ),
                const SizedBox(height: 12),
                _PillButton(
                  label: 'Delete account',
                  color: AppTheme.resolveColor(AppColors.coral),
                  onTap: () => _confirmDelete(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Warning icon
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.coralTint),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 24,
                  color: AppTheme.resolveColor(AppColors.terracottaDark),
                ),
              ),

              const SizedBox(height: 14),

              // Dialog title
              Text(
                'Delete Account?',
                style: AppTheme.heading(20),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              // Dialog description
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'This permanently removes your account and data. '
                  'This action cannot be undone.',
                  textAlign: TextAlign.center,
                  style: AppTheme.body(
                    12,
                    color: AppTheme.resolveColor(AppColors.textMuted),
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Cancel button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppTheme.resolveColor(AppColors.paper),
                    side: BorderSide(
                      color: AppTheme.resolveColor(AppColors.border),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: Text(
                    'Cancel',
                    style: AppTheme.body(
                      13,
                      weight: FontWeight.w700,
                      color: AppTheme.resolveColor(AppColors.text),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Delete button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: PrimaryButton(
                  label: 'Delete Account',
                  color: AppTheme.resolveColor(AppColors.coral),
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (ok == true && mounted) _deleteAccount();
  }
}

class _TitleBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [Text('My Profile', style: AppTheme.heading(17))],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String name;
  final String initial;
  final Uint8List? photoBytes;
  final String? photoUrl;
  final VoidCallback onAvatarTap;

  const _Header({
    required this.name,
    required this.initial,
    required this.photoBytes,
    required this.photoUrl,
    required this.onAvatarTap,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ProfileAvatar(
          initial: initial,
          photoBytes: photoBytes,
          photoUrl: photoUrl,
          size: 56,
          showEditBadge: true,
          onTap: onAvatarTap,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The user's name, on top of the tags.
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.heading(20),
              ),
              const SizedBox(height: 8),
              AnimatedBuilder(
                animation: Listenable.merge([
                  PreferencesStore.role,
                  PreferencesStore.currency,
                  FinancialProfileStore.profile,
                  FinancialProfileStore.failed,
                ]),
                builder: (_, __) {
                  final profile = FinancialProfileStore.profile.value;
                  final label = profile?.label ?? '';
                  // Waiting for the server (and it has not failed).
                  final analyzing =
                      profile == null && !FinancialProfileStore.failed.value;
                  final gold = AppTheme.resolveColor(AppColors.goldTint);

                  final role = PreferencesStore.role.value;
                  final currency = PreferencesStore.currency.value;

                  return Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      // Tap a chip to see what it means.
                      _Tag(
                        role,
                        AppTheme.resolveColor(AppColors.terracottaTint),
                        icon: role == 'Student'
                            ? Icons.school_outlined
                            : Icons.work_outline,
                      ),
                      _Tag(currency, AppTheme.resolveColor(AppColors.sageTint)),
                      // The AI financial profile, judged by the server for the
                      // user's type (e.g. Balanced Saver, Big Spender).
                      if (label.isNotEmpty)
                        _Tag(
                          label,
                          gold,
                          icon: Icons.auto_awesome,
                          hint: _profileHint(label),
                        )
                      else if (analyzing)
                        _Tag(
                          'Analyzing…',
                          gold,
                          icon: Icons.auto_awesome,
                          hint:
                              "We're checking this month's transactions. "
                              'Your AI financial profile will appear here in a moment.',
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Short reason for the AI chip. The server's one-line summary already
  /// says why, e.g. "You save 13% of your income. The target for a working
  /// adult is 20%."
  static String _profileHint(String label) {
    switch (label) {
      case 'Getting Started':
        return "You haven't recorded any expenses yet. "
            'Start tracking your spending to understand your habits.';

      case 'Overspender':
        return "You're spending more money than you earn. "
            'Review your expenses to improve your financial health.';

      case 'Debt-Heavy':
        return 'A large portion of your income goes towards '
            'loan repayments.';

      case 'Super Saver':
        return "You're saving much more than your savings target. "
            'Keep up your excellent saving habits!';

      case 'Balanced Saver':
        return "You're meeting your savings target and "
            'maintaining a healthy saving habit.';

      case 'Steady Spender':
        return "You're making progress with saving, but "
            'there is still room to improve.';

      case 'Big Spender':
        return "You're saving less than your target. "
            'Try reviewing your spending habits.';

      default:
        return 'Track your income and expenses to build '
            'better financial habits.';
    }
  }
}

class _Tag extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;
  final VoidCallback? onTap;

  /// Explanation shown in a tooltip when the chip is tapped.
  final String? hint;

  const _Tag(this.label, this.color, {this.icon, this.onTap, this.hint});

  @override
  Widget build(BuildContext context) {
    final chip = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 12,
                color: AppTheme.resolveColor(AppColors.terracottaDark),
              ),
              const SizedBox(width: 4),
            ],
            Text(label, style: AppTheme.body(11, weight: FontWeight.w700)),
          ],
        ),
      ),
    );

    if (hint == null) return chip;

    return Tooltip(
      richMessage: TextSpan(
        children: [
          TextSpan(
            text: '$label\n',
            style: AppTheme.body(12.5, weight: FontWeight.w800),
          ),
          TextSpan(
            text: hint,
            style: AppTheme.body(
              11.5,
              color: AppTheme.resolveColor(AppColors.textMuted),
            ),
          ),
        ],
      ),
      // Open on tap (phones), not only on long-press / mouse hover.
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 6),
      preferBelow: true,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      margin: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.paper),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: chip,
    );
  }
}

BoxDecoration _cardDecoration() => BoxDecoration(
  color: AppTheme.resolveColor(AppColors.paper),
  borderRadius: BorderRadius.circular(22),
  border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
);

class _StatsCard extends StatelessWidget {
  final int days, logged, thisMonth;
  const _StatsCard({
    required this.days,
    required this.logged,
    required this.thisMonth,
  });

  Widget _stat(IconData icon, int value, String label) => Expanded(
    child: Column(
      children: [
        Icon(icon, size: 18, color: AppTheme.resolveColor(AppColors.textMuted)),
        const SizedBox(height: 8),
        Text('$value', style: AppTheme.heading(20)),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTheme.body(
            11,
            color: AppTheme.resolveColor(AppColors.textMuted),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final divider = Container(
      width: 1,
      height: 46,
      color: AppTheme.resolveColor(AppColors.border),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18),
      decoration: _cardDecoration(),
      child: Row(
        children: [
          _stat(Icons.calendar_today_outlined, days, 'Days tracking'),
          divider,
          _stat(Icons.assignment_outlined, logged, 'Logged'),
          divider,
          _stat(Icons.account_balance_wallet_outlined, thisMonth, 'This month'),
        ],
      ),
    );
  }
}

class _MenuItem {
  final String title;
  final IconData icon;
  final Color tint;
  final VoidCallback onTap;
  const _MenuItem({
    required this.title,
    required this.icon,
    required this.tint,
    required this.onTap,
  });
}

class _MenuCard extends StatelessWidget {
  final List<_MenuItem> items;
  const _MenuCard({required this.items});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            InkWell(
              onTap: items[i].onTap,
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: items[i].tint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        items[i].icon,
                        size: 20,
                        color: AppTheme.resolveColor(AppColors.text),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        items[i].title,
                        style: AppTheme.body(13.5, weight: FontWeight.w700),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 20,
                      color: AppTheme.resolveColor(AppColors.textFaint),
                    ),
                  ],
                ),
              ),
            ),
            if (i != items.length - 1)
              Divider(
                height: 1,
                color: AppTheme.resolveColor(AppColors.border),
              ),
          ],
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;
  const _PillButton({
    required this.label,
    this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppTheme.resolveColor(AppColors.paper),
          side: BorderSide(color: AppTheme.resolveColor(AppColors.border)),
          shape: const StadiumBorder(),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: AppTheme.body(13.5, weight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
