import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/cuida_tokens.dart';
import 'data/watch_platform.dart';
import 'features/watch/watch_home.dart';
import 'state/watch_controller.dart';

/// Ponto de entrada do relógio: flutter run --flavor watch -t lib/main_watch.dart \
///   --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// Não usa supabase_flutter: o relógio fala só com o serviço nativo (token de dispositivo).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = MethodChannelWatchPlatform();
  await platform.configure(
    supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  final controller = WatchController(platform);
  await controller.init();
  runApp(ChangeNotifierProvider.value(value: controller, child: const WatchApp()));
}

class WatchApp extends StatelessWidget {
  const WatchApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          colorSchemeSeed: Cuida.primary,
          scaffoldBackgroundColor: Cuida.watchBg,
        ),
        home: const WatchHome(),
      );
}
