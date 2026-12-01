import 'package:supabase_flutter/supabase_flutter.dart';

class PairingCode {
  final String code; // 12 caracteres, sem ambíguos
  final DateTime expiresAt;
  PairingCode(this.code, this.expiresAt);

  /// Exibição agrupada 4-4-4 (tela S09).
  String get grouped => '${code.substring(0, 4)} ${code.substring(4, 8)} ${code.substring(8, 12)}';
}

/// Parte do CareRepository (doc ADR-02): Mock e Supabase atrás da mesma interface.
abstract class PairingRepository {
  Future<PairingCode> createCode(String elderId); // só responsável (RF41)
  Future<void> unlink(String elderId); // S36
}

class MockPairingRepository implements PairingRepository {
  int n = 0;
  bool unlinked = false;
  @override
  Future<PairingCode> createCode(String elderId) async {
    n++;
    return PairingCode('AB7K9M2XQ4T${n % 10 == 0 ? 2 : n % 10}', DateTime.now().add(const Duration(minutes: 10)));
  }

  @override
  Future<void> unlink(String elderId) async => unlinked = true;
}

class SupabasePairingRepository implements PairingRepository {
  final SupabaseClient _c;
  SupabasePairingRepository(this._c);

  Future<Map<String, dynamic>> _call(Map<String, dynamic> body) async {
    final r = await _c.functions.invoke('pair-device', body: body);
    if (r.status != 200) {
      throw Exception((r.data is Map ? r.data['error'] : null) ?? 'Falha (${r.status})');
    }
    return Map<String, dynamic>.from(r.data as Map);
  }

  @override
  Future<PairingCode> createCode(String elderId) async {
    final d = await _call({'action': 'create', 'elder_id': elderId});
    return PairingCode(d['code'] as String, DateTime.parse(d['expires_at'] as String));
  }

  @override
  Future<void> unlink(String elderId) async => _call({'action': 'unlink', 'elder_id': elderId});
}
