import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show databaseFactoryFfi;

import 'config.dart';
import 'data/api.dart';
import 'data/files.dart';
import 'data/local_db.dart';
import 'data/session.dart';
import 'data/store.dart';
import 'platform.dart';
import 'screens/auth_screen.dart';
import 'screens/desktop_shell.dart';
import 'screens/home_shell.dart';
import 'screens/setup_screen.dart';
import 'services/reminder.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.dark);
  final session = Session(Api(apiUrl), DeviceSecretStore());
  await session.load();
  final dir = await getApplicationSupportDirectory();
  final store = Store(
    // On Windows in %APPDATA%\Polash Mahmud\Bhara Hisab, with the files.
    isDesktop
        ? await LocalDb.open(
            factory: databaseFactoryFfi,
            path: p.join(dir.path, 'bhara_hisab.db'),
          )
        : await LocalDb.open(),
    session,
    FileBox(Directory(p.join(dir.path, 'files')), session.api),
  );
  await store.load();
  if (session.signedIn) await store.attach();
  unawaited(Reminder.plan(on: store.reminding, dueDay: store.dueDay));
  runApp(BharaApp(session: session, store: store));
}

class BharaApp extends StatelessWidget {
  final Session session;
  final Store store;

  const BharaApp({super.key, required this.session, required this.store});

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: session),
      ChangeNotifierProvider.value(value: store),
    ],
    child: MaterialApp(
      title: 'ভাড়া হিসাব',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      locale: const Locale('bn'),
      supportedLocales: const [Locale('bn'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const _Gate(),
    ),
  );
}

/// Sign-in, the first steps, or the app. When a sign-in ends by itself,
/// whatever is open over the app is closed so the sign-in page is what shows.
class _Gate extends StatefulWidget {
  const _Gate();

  @override
  State<_Gate> createState() => _GateState();
}

class _GateState extends State<_Gate> {
  bool _wasIn = false;

  @override
  Widget build(BuildContext context) {
    final signedIn = context.select<Session, bool>((s) => s.signedIn);
    if (_wasIn && !signedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      });
    }
    _wasIn = signedIn;
    final stage = context.select<Store, Stage>((s) => s.stage);
    if (!signedIn) return const AuthScreen();
    return switch (stage) {
      Stage.loading => const LoadingScreen(),
      Stage.setup => const SetupScreen(),
      Stage.ready => isDesktop ? const DesktopShell() : const HomeShell(),
    };
  }
}
