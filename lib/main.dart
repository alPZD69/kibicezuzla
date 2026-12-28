import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'models.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/profile_screen.dart';

SupabaseClient get supabase => Supabase.instance.client;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!AppConfig.isConfigured) {
    runApp(const _MissingConfigApp());
    return;
  }
  await Supabase.initialize(
    url: AppConfig.supabaseUrl,
    anonKey: AppConfig.supabaseAnonKey,
  );
  runApp(const KibiceApp());
}

ThemeData _theme() => ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFF6F00),
        brightness: Brightness.dark,
      ),
    );

class KibiceApp extends StatelessWidget {
  const KibiceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: const AuthGate(),
    );
  }
}

/// Decyduje, co pokazać: logowanie, zakładanie profilu albo ekran główny.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final StreamSubscription<AuthState> _sub;
  Session? _session;
  Profile? _profile;
  bool _profileChecked = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _session = supabase.auth.currentSession;
    if (_session != null) _loadProfile();
    _sub = supabase.auth.onAuthStateChange.listen((data) {
      final hadSession = _session != null;
      setState(() => _session = data.session);
      if (data.session == null) {
        setState(() {
          _profile = null;
          _profileChecked = false;
        });
      } else if (!hadSession) {
        _loadProfile();
      }
    });
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return;
    setState(() {
      // Przy odświeżaniu istniejącego profilu nie chowamy ekranu głównego.
      if (_profile == null) _profileChecked = false;
      _error = null;
    });
    try {
      final row = await supabase
          .from('profiles')
          .select('id, nick, club_id')
          .eq('id', uid)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _profile = row == null ? null : Profile.fromMap(row);
        _profileChecked = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Nie udało się wczytać profilu. Sprawdź internet.');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_session == null) return const AuthScreen();

    if (_error != null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!),
              const SizedBox(height: 12),
              FilledButton(
                  onPressed: _loadProfile, child: const Text('Spróbuj ponownie')),
            ],
          ),
        ),
      );
    }

    if (!_profileChecked) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_profile == null) {
      return ProfileScreen(onSaved: _loadProfile);
    }

    return HomeScreen(profile: _profile!, onProfileChanged: _loadProfile);
  }
}

class _MissingConfigApp extends StatelessWidget {
  const _MissingConfigApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: _theme(),
      home: const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
              'Brak danych Supabase.\n\nDodaj sekrety SUPABASE_URL i SUPABASE_ANON_KEY '
              'w ustawieniach repozytorium na GitHubie i zbuduj aplikację ponownie.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }
}
