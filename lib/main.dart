import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/screen_rotation.dart';
import 'app/system_ui.dart';
import 'data/app_data.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemUi.configure();
  final data = await AppData.open();
  themeMode.value = await data.loadThemeMode();
  await applyScreenRotation(await data.loadScreenRotation());
  // Tidy up photos orphaned by an interrupted save (cheap, off the UI path).
  data.measurements.purgeOrphanImages().ignore();
  runApp(SurfEyeApp(data: data));
}
