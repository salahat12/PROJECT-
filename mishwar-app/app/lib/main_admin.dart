import 'package:material_ui/material_ui.dart';

import 'admin/dashboard.dart';
import 'api.dart';
import 'screens/account.dart';
import 'session.dart';
import 'widgets.dart';
import 'theme.dart';

/// Admin web dashboard (decision D-13): flutter run -d chrome -t lib/main_admin.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await prepareMaps();
  final session = Session(Api(), SecureTokenStore('admin_token'), realtime: false, forAdmins: true);
  runApp(AdminApp(session: session..start()));
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.session});
  final Session session;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'مشوار، لوحة المشرف',
    debugShowCheckedModeBanner: false,
    theme: mishwarTheme(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        if (session.starting || session.startError != null) {
          return SplashScreen(error: session.startError, retry: session.start);
        }
        return session.me == null ? AdminLogin(session: session) : Dashboard(session: session);
      },
    ),
  );
}
