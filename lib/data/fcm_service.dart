import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Push (RF25). Só liga se as chaves do Firebase vierem por --dart-define; sem elas o app funciona sem push.
class FcmService {
  static const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static bool _on = false;

  static Future<void> init() async {
    if (_project.isEmpty) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
          appId: String.fromEnvironment('FIREBASE_APP_ID'),
          messagingSenderId: String.fromEnvironment('FIREBASE_SENDER_ID'),
          projectId: _project,
        ),
      );
      _on = true;
    } catch (_) {}
  }

  /// Chame depois do login: guarda o token do aparelho em push_tokens (RLS: só o próprio usuário).
  static Future<void> register(SupabaseClient c) async {
    if (!_on) return;
    try {
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      Future<void> save(String? t) async {
        if (t == null) return;
        await c.from('push_tokens').upsert({'user_id': c.auth.currentUser!.id, 'token': t, 'platform': 'android'}, onConflict: 'token');
      }
      await save(await m.getToken());
      m.onTokenRefresh.listen(save);
    } catch (_) {}
  }
}
