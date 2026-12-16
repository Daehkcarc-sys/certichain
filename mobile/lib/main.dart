import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/l10n/strings.dart';
import 'data/repositories/repositories.dart';
import 'data/services/api_client.dart';
import 'data/services/local_db.dart';
import 'data/services/native_bridge.dart';
import 'data/services/prefs_service.dart';
import 'features/auth/session_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting();
  final prefs = await PrefsService.create();
  final api = ApiClient(prefs);
  final db = LocalDb();
  final native = NativeBridge();
  final auth = AuthRepository(api, prefs, db);

  // Dependency injection with provider, as in the official Flutter architecture guide.
  runApp(MultiProvider(
    providers: [
      Provider.value(value: prefs),
      Provider.value(value: api),
      Provider.value(value: native),
      Provider.value(value: auth),
      Provider(create: (_) => StudentRepository(api, db, prefs)),
      Provider(create: (_) => UniversityRepository(api)),
      Provider(create: (_) => VerifyRepository(api, native)),
      Provider(create: (_) => AiRepository(api, prefs)),
      Provider(create: (_) => SystemRepository(api)),
      ChangeNotifierProvider(create: (_) => LocaleController(prefs)),
      ChangeNotifierProvider(create: (_) => SessionController(auth)),
    ],
    child: const CertiChainApp(),
  ));
}
