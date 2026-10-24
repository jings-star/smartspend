import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'screens/app_shell.dart';
import 'screens/landing_screen.dart';
import 'screens/login_screen.dart';
import 'services/app_entry_preferences.dart';
import 'services/guest_migration.dart';
import 'services/preferences_store.dart';
import 'theme/app_colors.dart';
import 'theme/app_theme.dart';
import 'widgets/onboarding_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await AppEntryPreferences.initialize();
  await PreferencesStore.initialize();

  runApp(const SmartSpendApp());
}

class SmartSpendApp extends StatelessWidget {
  const SmartSpendApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: PreferencesStore.theme,
      builder: (context, selectedTheme, _) {
        final wasDark = AppTheme.isDark;
        AppTheme.isDark =
            selectedTheme == 'Dark' ||
            (selectedTheme == 'System' &&
                WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                    Brightness.dark);
        // Colors are read from AppTheme.isDark when each widget builds, so
        // rebuild every screen once when the theme flips. This keeps the
        // current page and navigation as they are.
        if (wasDark != AppTheme.isDark) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildAll());
        }
        return MaterialApp(
          title: 'SmartSpend',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: PreferencesStore.toThemeMode(selectedTheme),
          home: const AuthGate(),
        );
      },
    );
  }
}

void _rebuildAll() {
  void visit(Element element) {
    element.markNeedsBuild();
    element.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(visit);
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        // Wait until Firebase has restored the login session.
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Scaffold(
            body: Center(
              child: CircularProgressIndicator(color: AppTheme.resolveColor(AppColors.terracotta)),
            ),
          );
        }

        // An authenticated user goes straight to the app.
        if (snapshot.hasData) {
          return const LoggedInEntry();
        }

        // No signed-in account: restore the saved entry choice.
        // Guests also get onboarding the first time.
        if (AppEntryPreferences.isGuest) {
          return const OnboardingGate(child: AppShell());
        }

        // A first-time user sees the landing page.
        if (!AppEntryPreferences.hasChosenEntry) {
          return const LandingScreen();
        }

        // A returning user who chose account access sees login.
        return const LoginScreen();
      },
    );
  }
}

class LoggedInEntry extends StatefulWidget {
  const LoggedInEntry({super.key});

  @override
  State<LoggedInEntry> createState() => _LoggedInEntryState();
}

class _LoggedInEntryState extends State<LoggedInEntry> {
  @override
  void initState() {
    super.initState();

    // A signed-in user should no longer be treated as a guest.
    AppEntryPreferences.chooseAccount();
    PreferencesStore.load();

    // Transfer guest data after login, if applicable.
    migrateGuestData();
  }

  @override
  Widget build(BuildContext context) {
    // Logged-in users get onboarding the first time too.
    return const OnboardingGate(child: AppShell());
  }
}
