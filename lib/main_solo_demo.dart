import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'core/cuida_tokens.dart';
import 'data/watch_platform.dart';
import 'features/solo/solo_home.dart';
import 'state/watch_controller.dart';

/// Demonstração da versão "só celular" com dados simulados: não usa sensores, internet nem servidor.
///   flutter run --flavor solo -t lib/main_solo_demo.dart
/// Pareie com qualquer código de 12 caracteres (ZZZZ ZZZZ ZZZZ simula código inválido).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final platform = MockWatchPlatform();
  final controller = WatchController(platform);
  await controller.init();
  runApp(MultiProvider(
    providers: [
      Provider<MockWatchPlatform>.value(value: platform),
      ChangeNotifierProvider.value(value: controller),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'CuidaTech Queda (demo)',
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Cuida.primary, scaffoldBackgroundColor: Cuida.surface),
      home: const _DemoShell(),
    ),
  ));
}

class _DemoShell extends StatefulWidget {
  const _DemoShell();
  @override
  State<_DemoShell> createState() => _DemoShellState();
}

class _DemoShellState extends State<_DemoShell> {
  bool offline = false;

  @override
  Widget build(BuildContext context) {
    final p = context.read<MockWatchPlatform>();
    final s = context.watch<WatchController>().snapshot;
    return Column(children: [
      Expanded(child: const SoloHome()),
      Material(
        color: const Color(0xFF263238),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('MODO DEMONSTRAÇÃO · dados simulados, nada é enviado',
                  style: TextStyle(color: Colors.amber, fontSize: 12, fontWeight: FontWeight.w700)),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                    onPressed: s.tracking && s.phase != Phase.countdown ? () => p.simulateFall() : null,
                    icon: const Icon(Icons.personal_injury_outlined),
                    label: const Text('Simular queda'),
                  ),
                ),
                const SizedBox(width: 12),
                const Text('Sem internet', style: TextStyle(color: Colors.white70, fontSize: 12)),
                Switch(value: offline, onChanged: (v) => setState(() { offline = v; p.online = !v; })),
              ]),
            ]),
          ),
        ),
      ),
    ]);
  }
}
