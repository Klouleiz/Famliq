import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'data/famliq_api.dart';
import 'data/models.dart';
import 'screens/kids/kid_link.dart';
import 'screens/name_screen.dart';
import 'screens/shell.dart';
import 'screens/start_family_screen.dart';
import 'screens/welcome_screen.dart';
import 'state/app_settings.dart';
import 'state/family_controller.dart';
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
  final results = await Future.wait<Object>([
    Supabase.initialize(url: url, anonKey: key),
    ThemeController.load(),
    PayPrefs.load().then((_) => true),
  ]);
  runApp(FamliqApp(api: FamliqApi(Supabase.instance.client), theme: results[1] as ThemeController));
}

class FamliqApp extends StatelessWidget {
  const FamliqApp({super.key, required this.api, required this.theme});
  final FamliqApi api;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: theme,
        builder: (context, mode, _) => MaterialApp(
          title: 'Famliq',
          debugShowCheckedModeBanner: false,
          theme: famliqTheme(Brightness.light),
          darkTheme: famliqTheme(Brightness.dark),
          themeMode: mode,
          home: AuthGate(api: api, theme: theme),
        ),
      );
}

/// Shows the welcome flow when signed out and the family flow when signed in.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.api, required this.theme});
  final FamliqApi api;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) => StreamBuilder<AuthState>(
        stream: api.client.auth.onAuthStateChange,
        builder: (context, _) {
          final user = api.user;
          if (user == null) return WelcomeScreen(api: api);
          // Email-less sign-ins are kid devices (ON16): link with a parent's code, then the kids app.
          if (user.isAnonymous) return KidDeviceGate(key: ValueKey(user.id), api: api);
          // Keyed by user so switching accounts never shows the previous account's data.
          return FamilyGate(key: ValueKey(user.id), api: api, theme: theme);
        },
      );
}

/// After sign-in: ask for a name once, then create/join a family, then the app.
class FamilyGate extends StatefulWidget {
  const FamilyGate({super.key, required this.api, required this.theme});
  final FamliqApi api;
  final ThemeController theme;

  @override
  State<FamilyGate> createState() => _FamilyGateState();
}

class _FamilyGateState extends State<FamilyGate> {
  List<Family>? _families;
  String? _name;
  bool _nameLoaded = false;
  Object? _error;
  FamilyController? _controller;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _refresh({String? select}) async {
    try {
      final results = await Future.wait<Object?>([widget.api.families(), widget.api.myName()]);
      if (!mounted) return;
      final families = results[0] as List<Family>;
      setState(() {
        _families = families;
        _name = results[1] as String?;
        _nameLoaded = true;
        _error = null;
      });
      final controller = _controller;
      if (families.isEmpty) {
        _controller = null;
        // Dispose after the frame, once the shell that listens to it is gone.
        WidgetsBinding.instance.addPostFrameCallback((_) => controller?.dispose());
      } else if (controller == null) {
        _controller = FamilyController(
          api: widget.api,
          families: families,
          userId: widget.api.user?.id ?? '',
          email: widget.api.user?.email ?? '',
          reloadFamilies: _refresh,
          myName: _name,
        );
        if (select != null) {
          _controller!.updateFamilies(families, select: select);
        } else {
          unawaited(_controller!.load());
        }
        unawaited(_controller!.restoreKidsMode());
      } else {
        controller.updateFamilies(families, select: select);
      }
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
    if (families == null || !_nameLoaded) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    // '' means the server supports names and this adult hasn't chosen one yet.
    if (_name == '') return NameScreen(api: widget.api, onDone: _refresh);
    final controller = _controller;
    if (families.isEmpty || controller == null) {
      return StartFamilyScreen(api: widget.api, onReady: (id) => _refresh(select: id));
    }
    return ValueListenableBuilder<String?>(
      valueListenable: controller.kidsMode,
      builder: (context, kid, _) {
        if (kid == null) return MainShell(family: controller, theme: widget.theme);
        // Kids mode stays on across restarts until a parent leaves it with the PIN.
        if (controller.data == null) {
          return ListenableBuilder(
            listenable: controller,
            builder: (context, _) => controller.data == null
                ? const Scaffold(body: Center(child: CircularProgressIndicator()))
                : _kidsOrShell(controller, kid),
          );
        }
        return _kidsOrShell(controller, kid);
      },
    );
  }

  Widget _kidsOrShell(FamilyController controller, String kid) => controller.kid(kid) == null
      ? MainShell(family: controller, theme: widget.theme)
      : KidsModeView(key: ValueKey('kids-$kid'), family: controller, childId: kid);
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
