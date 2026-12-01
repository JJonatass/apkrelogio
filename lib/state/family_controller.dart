import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/care_repository.dart';

typedef Locate = Future<(double, double)?> Function();

/// Estado do app da família (camada "Estado" da doc: UI → Estado → Repositório).
class FamilyController extends ChangeNotifier {
  final CareRepository repo;
  final bool live;
  final Locate? locate;
  FamilyController(this.repo, {this.live = false, this.locate});

  bool loading = true;
  String? error;
  List<FamilyInfo> families = [];
  List<ElderInfo> elders = [];
  ElderInfo? elder;
  List<CareEvent> events = [];
  List<Medication> meds = [];
  List<Vital> vitals = [];
  List<RoutineItem> routine = [];
  Timer? _timer;
  bool _disposed = false;

  bool get needsOnboarding => !loading && error == null && families.isEmpty;
  FamilyInfo? get family {
    if (families.isEmpty) return null;
    return families.firstWhere((f) => f.id == elder?.familyId, orElse: () => families.first);
  }

  bool get canWrite => elder?.canWrite ?? false;

  void _notify() { if (!_disposed) notifyListeners(); }

  Future<void> load() async {
    loading = true; error = null; _notify();
    try {
      families = await repo.families();
      elders = families.isEmpty ? [] : await repo.elders();
      elder = elders.isEmpty ? null : elders.firstWhere((x) => x.id == elder?.id, orElse: () => elders.first);
      if (elder != null) await _loadElderData();
    } catch (_) {
      error = 'Não foi possível carregar. Verifique a conexão e puxe para atualizar.';
    }
    loading = false; _notify();
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) => refreshEvents());
  }

  Future<void> _loadElderData() async {
    final id = elder!.id;
    final r = await Future.wait([repo.events(id), repo.medications(id), repo.vitals(id), repo.routine(id)]);
    events = r[0] as List<CareEvent>;
    meds = r[1] as List<Medication>;
    vitals = r[2] as List<Vital>;
    routine = r[3] as List<RoutineItem>;
  }

  /// Puxar para atualizar: tudo da pessoa selecionada.
  Future<void> refreshAll() async {
    if (elder == null) return load();
    try {
      await _loadElderData();
      error = null;
    } catch (_) {
      error = 'Sem conexão. Mostrando o que já foi carregado.';
    }
    _notify();
  }

  /// A cada 15 s: só os avisos (o resto muda por ação da própria pessoa).
  Future<void> refreshEvents() async {
    if (elder == null || _disposed) return;
    try {
      events = await repo.events(elder!.id);
      error = null;
      _notify();
    } catch (_) {/* mantém o que já tem */}
  }

  Future<void> select(ElderInfo e) async {
    elder = e; events = []; meds = []; vitals = []; routine = [];
    _notify();
    await refreshAll();
  }

  // ---------------- ações
  Future<void> verify(String eventId) async { await repo.verify(eventId); await refreshEvents(); }

  Future<void> markMed(Medication m, bool taken) async {
    final i = meds.indexWhere((x) => x.id == m.id);
    if (i >= 0) { meds[i] = m.copyWith(takenToday: taken); _notify(); } // atualiza na hora
    try {
      await repo.markMedication(m.id, taken);
    } catch (_) {
      if (i >= 0) { meds[i] = m; error = 'Não foi possível registrar. Tente de novo.'; _notify(); }
    }
  }

  Future<void> markRoutine(RoutineItem r, bool done) async {
    final i = routine.indexWhere((x) => x.id == r.id);
    if (i >= 0) { routine[i] = r.copyWith(doneToday: done); _notify(); }
    try {
      await repo.markRoutine(r.id, done);
    } catch (_) {
      if (i >= 0) { routine[i] = r; error = 'Não foi possível registrar. Tente de novo.'; _notify(); }
    }
  }

  Future<void> saveRoutine(RoutineItem r) async { await repo.saveRoutine(elder!.id, r); routine = await repo.routine(elder!.id); _notify(); }
  Future<void> deleteRoutine(String id) async { await repo.deleteRoutine(id); routine = await repo.routine(elder!.id); _notify(); }

  Future<void> saveMed(Medication m) async { await repo.saveMedication(elder!.id, m); meds = await repo.medications(elder!.id); _notify(); }
  Future<void> deleteMed(String id) async { await repo.deleteMedication(id); meds = await repo.medications(elder!.id); _notify(); }
  Future<void> addVital(VitalKind k, double v, double? v2) async { await repo.addVital(elder!.id, k, v, v2); vitals = await repo.vitals(elder!.id); _notify(); }
  Future<void> deleteVital(String id) async { await repo.deleteVital(id); vitals = await repo.vitals(elder!.id); _notify(); }

  /// SOS / perdido / estou bem. Devolve true se gravou. Localização é opcional e nunca atrasa mais que alguns segundos.
  Future<bool> sendEvent(String type) async {
    if (elder == null) return false;
    try {
      final loc = (type == 'estouBem' || locate == null) ? null : await locate!();
      await repo.sendEvent(elder!.id, type, lat: loc?.$1, lng: loc?.$2);
      await refreshEvents();
      return true;
    } catch (_) {
      return false;
    }
  }

  // ---------------- derivados para o início
  List<CareEvent> get attention {
    final limit = DateTime.now().subtract(const Duration(hours: 24));
    return events.where((e) => e.needsAttention && e.occurredAt.isAfter(limit)).toList();
  }

  int get routineDone => routine.where((r) => r.doneToday).length;

  int get medsTaken => meds.where((m) => m.takenToday).length;

  Vital? latest(VitalKind k) {
    for (final v in vitals) { if (v.kind == k) return v; }
    return null;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
