import 'package:material_ui/material_ui.dart';

import 'screens/account.dart';
import 'screens/driver_home.dart';
import 'screens/passenger_home.dart';
import 'server.dart';
import 'session.dart';
import 'widgets.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await prepareMaps();
  runApp(MishwarApp(session: Session(await openApi(), SecureTokenStore())..start()));
}

class MishwarApp extends StatelessWidget {
  const MishwarApp({super.key, required this.session});
  final Session session;

  static final navigator = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'مشوار',
    navigatorKey: navigator,
    debugShowCheckedModeBanner: false,
    theme: mishwarTheme(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: _Home(session),
  );
}

/// One app, and the role stored on the account decides what opens (decision D-01).
class _Home extends StatefulWidget {
  const _Home(this.session);
  final Session session;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  bool _wasIn = false;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_changed);
  }

  void _changed() {
    final isIn = widget.session.me != null;
    if (isIn != _wasIn) MishwarApp.navigator.currentState?.popUntil((r) => r.isFirst);
    _wasIn = isIn;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.session.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.session;
    if (s.starting || s.startError != null) return SplashScreen(error: s.startError, retry: s.start, api: s.api);
    if (s.isPassenger) return PassengerHome(session: s);
    if (s.isDriver) return DriverHome(session: s);
    return LoginScreen(session: s);
  }
}
