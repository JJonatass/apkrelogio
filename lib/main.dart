import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/cuida_tokens.dart';
import 'data/care_repository.dart';
import 'data/fcm_service.dart';
import 'package:provider/provider.dart';
import 'data/location_service.dart';
import 'features/family/app_root.dart';
import 'state/family_controller.dart';
import 'features/login_page.dart';

/// Celular da família.
///   Demonstração (sem servidor):  flutter run --flavor phone
///   Com servidor: flutter run --flavor phone --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// Push é opcional: FIREBASE_PROJECT_ID, FIREBASE_API_KEY, FIREBASE_APP_ID, FIREBASE_SENDER_ID.
const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final live = _url.isNotEmpty && _key.isNotEmpty;
  if (live) {
    await Supabase.initialize(url: _url, anonKey: _key);
    await FcmService.init();
  }
  runApp(CuidaApp(
    repo: live ? SupabaseCareRepository(Supabase.instance.client) : MockCareRepository(),
    live: live,
    locate: deviceLocation,
  ));
}

class CuidaApp extends StatelessWidget {
  final CareRepository repo;
  final bool live;
  final Locate? locate;
  const CuidaApp({super.key, required this.repo, required this.live, this.locate});

  @override
  Widget build(BuildContext context) {
    // O controller fica ACIMA do MaterialApp para que todas as telas empilhadas o enxerguem.
    return ChangeNotifierProvider(
      create: (_) => FamilyController(repo, live: live, locate: locate),
      child: MaterialApp(
        title: 'CuidaTech',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: Cuida.primary, scaffoldBackgroundColor: Cuida.surface),
        home: !live
            ? const AppRoot()
            : StreamBuilder<AuthState>(
                stream: Supabase.instance.client.auth.onAuthStateChange,
                builder: (_, __) => Supabase.instance.client.auth.currentSession == null ? const LoginPage() : const AppRoot(),
              ),
      ),
    );
  }
}
