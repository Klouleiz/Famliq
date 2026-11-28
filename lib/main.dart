import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/famliq_api.dart';
import 'data/models.dart';
import 'screens/home_screen.dart';
import 'screens/start_family_screen.dart';
import 'screens/welcome_screen.dart';
import 'theme.dart';
import 'widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  if (url.isEmpty || key.isEmpty) {
    runApp(const _MissingConfig());
    return;
  }
  await Supabase.initialize(url: url, anonKey: key);
  runApp(FamliqApp(api: FamliqApi(Supabase.instance.client)));
}

class FamliqApp extends StatelessWidget {
  const FamliqApp({super.key, required this.api});
  final FamliqApi api;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Famliq',
        debugShowCheckedModeBanner: false,
        theme: famliqTheme(Brightness.light),
        darkTheme: famliqTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        home: AuthGate(api: api),
      );
}

/// Shows the welcome flow when signed out and the family flow when signed in.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.api});
  final FamliqApi api;

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: api.client.auth.onAuthStateChange,
        builder: (context, _) {
          final user = api.user;
          if (user == null) return WelcomeScreen(api: api);
          // Keyed by user so switching accounts never shows the previous account's data.
          return FamilyGate(key: ValueKey(user.id), api: api);
        },
      );
}

/// Loads the signed-in adult's families: none → create or join, some → home.
class FamilyGate extends StatefulWidget {
  const FamilyGate({super.key, required this.api});
  final FamliqApi api;

  @override
  State<FamilyGate> createState() => _FamilyGateState();
}

class _FamilyGateState extends State<FamilyGate> {
  List<Family>? _families;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh({String? select}) async {
    try {
      final families = await widget.api.families();
      if (!mounted) return;
      setState(() {
        _families = families;
        _error = null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final families = _families;
    if (_error != null && families == null) {
      return Scaffold(
        body: PageBody(children: [
          const SizedBox(height: 80),
          Text('Couldn’t reach Famliq', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(friendlyError(_error!), textAlign: TextAlign.center),
          const SizedBox(height: 20),
          FilledButton(onPressed: _refresh, child: const Text('Try again')),
          TextButton(onPressed: widget.api.signOut, child: const Text('Sign out')),
        ]),
      );
    }
    if (families == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (families.isEmpty) {
      return StartFamilyScreen(api: widget.api, onReady: (_) => _refresh());
    }
    return HomeScreen(api: widget.api, families: families, onFamiliesChanged: _refresh);
  }
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();

  @override
  Widget build(BuildContext context) => MaterialApp(
        theme: famliqTheme(Brightness.light),
        home: const Scaffold(
          body: Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Start Famliq with --dart-define=SUPABASE_URL=… and --dart-define=SUPABASE_ANON_KEY=…',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      );
}
