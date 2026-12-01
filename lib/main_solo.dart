import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/cuida_tokens.dart';
import 'data/watch_platform.dart';
import 'features/solo/solo_home.dart';
import 'state/watch_controller.dart';

/// Versão "só celular": o próprio celular do idoso detecta a queda.
///   flutter run --flavor solo -t lib/main_solo.dart --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// Usa o mesmo serviço nativo, o mesmo pareamento (código de 12 caracteres) e as mesmas
/// Edge Functions do relógio: nenhuma mudança no servidor.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = MethodChannelWatchPlatform();
  await platform.configure(
    supabaseUrl: const String.fromEnvironment('SUPABASE_URL'),
    anonKey: const String.fromEnvironment('SUPABASE_ANON_KEY'),
  );
  final controller = WatchController(platform);
  await controller.init();
  runApp(ChangeNotifierProvider.value(value: controller, child: const SoloApp()));
}

class SoloApp extends StatelessWidget {
  const SoloApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'CuidaTech Queda',
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Cuida.primary, scaffoldBackgroundColor: Cuida.surface),
        home: const SoloHome(),
      );
}
