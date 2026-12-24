import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:timezone/data/latest.dart' as tz_data;

import 'core/api_client.dart';
import 'core/config.dart';
import 'providers/auth_provider.dart';
import 'screens/admin/admin_home.dart';
import 'screens/auth/login_screen.dart';
import 'screens/student/student_home.dart';
import 'screens/tutor/tutor_home.dart';
import 'services/studymate_api.dart';
import 'theme/app_theme.dart';
import 'widgets/common.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  tz_data.initializeTimeZones();
  if (!AppConfig.isConfigured) {
    runApp(const MissingConfigApp());
    return;
  }
  runApp(ChangeNotifierProvider(
    create: (_) => AuthProvider(StudyMateApi(ApiClient()))..restore(),
    child: const StudyMateApp(),
  ));
}

class MissingConfigApp extends StatelessWidget {
  const MissingConfigApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: buildTheme(),
        home: const Scaffold(
          body: Center(
            child: StateMessage(
              icon: Icons.settings_ethernet,
              text: 'This build has no server address.\nRebuild with\n--dart-define=API_BASE_URL=https://your-host/api',
            ),
          ),
        ),
      );
}

class StudyMateApp extends StatefulWidget {
  const StudyMateApp({super.key});

  @override
  State<StudyMateApp> createState() => _StudyMateAppState();
}

class _StudyMateAppState extends State<StudyMateApp> with WidgetsBindingObserver {
  final _navigator = GlobalKey<NavigatorState>();
  late final AuthProvider _auth;
  int? _shownUserId;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>()..addListener(_onAuthChanged);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Close any open pages when the user signs out or the session ends.
  void _onAuthChanged() {
    if (_auth.user?.id != _shownUserId) {
      _shownUserId = _auth.user?.id;
      _navigator.currentState?.popUntil((route) => route.isFirst);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _auth.checkExpiry();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'StudyMate',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        navigatorKey: _navigator,
        home: const AuthGate(),
      );
}

/// Each role gets its own panel.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return switch (auth.user?.role) {
      'student' => const StudentHome(),
      'tutor' => const TutorHome(),
      'admin' => const AdminHome(),
      _ => const LoginScreen(),
    };
  }
}
