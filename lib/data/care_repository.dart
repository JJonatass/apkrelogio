import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/util.dart';
import 'pairing_repository.dart';

enum Role { responsavel, cuidador, visualizacao }

Role roleOf(String s) => Role.values.firstWhere((r) => r.name == s, orElse: () => Role.visualizacao);

class FamilyInfo {
  final String id, name;
  final Role role;
  FamilyInfo(this.id, this.name, this.role);
  bool get isOwner => role == Role.responsavel;
  bool get canWrite => role != Role.visualizacao;
}

class Member {
  final String userId, name;
  final Role role;
  Member(this.userId, this.name, this.role);
}

class Invite {
  final String code;
  final DateTime expiresAt;
  Invite(this.code, this.expiresAt);
}

class ElderInfo {
  final String id, name, familyId;
  final bool watchLinked;
  final Role role;
  ElderInfo(this.id, this.name, this.watchLinked, this.role, {this.familyId = ''});
  bool get canPair => role == Role.responsavel; // RF41
  bool get canVerify => role != Role.visualizacao;
  bool get canWrite => role != Role.visualizacao;
}

class CareEvent {
  final String id, type, status;
  final DateTime occurredAt, receivedAt;
  final int? bpm;
  final double? lat, lng;
  CareEvent(this.id, this.type, this.status, this.occurredAt, this.receivedAt, this.bpm, {this.lat, this.lng});
  bool get needsAttention => type != 'estouBem' && type != 'teste' && status != 'verificado';
}

class ElderDetail {
  final String name;
  final int age;
  final String? bloodType;
  final List<String> allergies, conditions;
  final String notes;
  ElderDetail(this.name, this.age, this.bloodType, this.allergies, this.conditions, this.notes);
}

const bloodTypes = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

class ContactInfo {
  final String id; // vazio = novo
  final String name, relation, phone;
  final bool livesNearby;
  final int priority;
  ContactInfo({this.id = '', required this.name, required this.relation, required this.phone, this.livesNearby = false, this.priority = 0});
}

/// Telefone brasileiro: só dígitos, 10 ou 11 (a mesma regra do banco).
String digitsOnly(String s) => s.replaceAll(RegExp(r'\D'), '');
bool validPhone(String s) => RegExp(r'^\d{10,11}$').hasMatch(digitsOnly(s));

class Medication {
  final String id; // vazio = novo
  final String name, dose, time; // time = 'HH:MM'
  final int stockDays;
  final bool takenToday;
  Medication({this.id = '', required this.name, required this.dose, required this.time, this.stockDays = 30, this.takenToday = false});
  Medication copyWith({bool? takenToday}) =>
      Medication(id: id, name: name, dose: dose, time: time, stockDays: stockDays, takenToday: takenToday ?? this.takenToday);
}

enum VitalKind { pressao, glicose, batimentos, peso, agua }

extension VitalKindX on VitalKind {
  String get label => switch (this) {
        VitalKind.pressao => 'Pressão',
        VitalKind.glicose => 'Glicose',
        VitalKind.batimentos => 'Batimentos',
        VitalKind.peso => 'Peso',
        VitalKind.agua => 'Água',
      };
  String get unit => switch (this) {
        VitalKind.pressao => 'mmHg',
        VitalKind.glicose => 'mg/dL',
        VitalKind.batimentos => 'bpm',
        VitalKind.peso => 'kg',
        VitalKind.agua => 'mL',
      };
  bool get hasSecond => this == VitalKind.pressao;
}

class Vital {
  final String id;
  final VitalKind kind;
  final double value;
  final double? value2;
  final DateTime at;
  Vital(this.id, this.kind, this.value, this.value2, this.at);

  static String _n(double v) => v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
  String get text => value2 == null ? '${_n(value)} ${kind.unit}' : '${_n(value)}/${_n(value2!)} ${kind.unit}';
}

class RoutineItem {
  final String id; // vazio = novo
  final String title, time; // time = 'HH:MM'
  final bool doneToday;
  RoutineItem({this.id = '', required this.title, required this.time, this.doneToday = false});
  RoutineItem copyWith({bool? doneToday}) => RoutineItem(id: id, title: title, time: time, doneToday: doneToday ?? this.doneToday);
}

/// Área combinada (cerca virtual). [agreed] = a pessoa acompanhada concordou (grava authorized_at).
class Geofence {
  final String id; // vazio = nova
  final String name;
  final double lat, lng;
  final int radius; // 50 a 5000 m
  final int graceMin; // minutos fora da área antes de avisar (1 a 120)
  final bool active, agreed;
  Geofence({this.id = '', required this.name, required this.lat, required this.lng, required this.radius, this.graceMin = 5, this.active = true, this.agreed = true});
  Geofence copyWith({bool? active}) => Geofence(id: id, name: name, lat: lat, lng: lng, radius: radius, graceMin: graceMin, active: active ?? this.active, agreed: agreed);
}

/// ADR-02 da doc: a UI só conhece esta interface; Mock e Supabase ficam atrás dela.
abstract class CareRepository {
  PairingRepository get pairing;
  Future<List<FamilyInfo>> families();
  Future<String> createFamily(String name);
  Future<void> acceptInvite(String code);
  Future<Invite> createInvite(String familyId, Role role);
  Future<List<Member>> members(String familyId);
  Future<void> removeMember(String familyId, String userId);
  Future<void> addElder(String familyId, {required String name, required int age});
  Future<List<ElderInfo>> elders();
  Future<ElderDetail> elderDetail(String elderId);
  Future<void> updateElder(String elderId, ElderDetail d);
  Future<List<ContactInfo>> contacts(String elderId);
  Future<void> saveContact(String elderId, ContactInfo c);
  Future<void> deleteContact(String id);
  Future<List<Medication>> medications(String elderId);
  Future<void> saveMedication(String elderId, Medication m);
  Future<void> deleteMedication(String id);
  Future<void> markMedication(String medId, bool taken);
  Future<List<Vital>> vitals(String elderId); // mais recentes primeiro, todos os tipos
  Future<void> addVital(String elderId, VitalKind k, double v, double? v2);
  Future<void> deleteVital(String id);
  Future<List<RoutineItem>> routine(String elderId);
  Future<void> saveRoutine(String elderId, RoutineItem r);
  Future<void> deleteRoutine(String id);
  Future<void> markRoutine(String id, bool done);
  Future<List<Geofence>> geofences(String elderId);
  Future<void> saveGeofence(String elderId, Geofence g);
  Future<void> deleteGeofence(String id);
  /// Trilha de auditoria da exportação do relatório (LGPD).
  Future<void> logReportExport(String elderId, int days);
  Future<List<CareEvent>> events(String elderId);
  Future<void> verify(String eventId);
  /// SOS / perdido / estou bem enviados pelo celular. Lança se não conseguir gravar (o app avisa a pessoa).
  Future<void> sendEvent(String elderId, String type, {double? lat, double? lng});
}

// ====================================================================== Mock (modo demonstração e testes)

class MockCareRepository implements CareRepository {
  @override
  final MockPairingRepository pairing = MockPairingRepository();
  final _verified = <String>{};
  final List<FamilyInfo> _families;
  final List<ElderInfo> _elders;
  final List<Member> _members = [Member('u1', 'Você', Role.responsavel), Member('u2', 'Lucas', Role.cuidador)];
  final sentEvents = <String>[];
  bool failSend = false;
  ElderDetail _detail = ElderDetail('Lúcia', 79, 'O+', ['dipirona'], ['hipertensão'], 'Usa bengala.');
  final _contacts = <ContactInfo>[ContactInfo(id: 'c1', name: 'Marina', relation: 'Filha', phone: '81999990000', livesNearby: true, priority: 1)];
  final _meds = <Medication>[
    Medication(id: 'm1', name: 'Losartana', dose: '50 mg', time: '08:00', stockDays: 12),
    Medication(id: 'm2', name: 'Metformina', dose: '850 mg', time: '20:00', stockDays: 2),
  ];
  final _vitals = <Vital>[];
  final _routine = <RoutineItem>[RoutineItem(id: 'r1', title: 'Caminhar 20 minutos', time: '07:00'), RoutineItem(id: 'r2', title: 'Beber água', time: '10:00')];
  final _fences = <Geofence>[Geofence(id: 'g1', name: 'Casa', lat: -8.0476, lng: -34.877, radius: 300)];
  final exports = <int>[];
  int _seq = 10;

  /// [empty] = conta nova, sem família (mostra o cadastro inicial).
  MockCareRepository({bool empty = false, Role role = Role.responsavel})
      : _families = empty ? [] : [FamilyInfo('f1', 'Família Oliveira', role)],
        _elders = empty ? [] : [ElderInfo('e1', 'Lúcia', false, role, familyId: 'f1')] {
    final now = DateTime.now();
    if (!empty) {
      _vitals.addAll([
        Vital('v1', VitalKind.pressao, 128, 82, now.subtract(const Duration(hours: 5))),
        Vital('v2', VitalKind.pressao, 135, 85, now.subtract(const Duration(days: 1))),
        Vital('v3', VitalKind.glicose, 104, null, now.subtract(const Duration(hours: 6))),
      ]);
    }
  }

  @override
  Future<List<FamilyInfo>> families() async => List.of(_families);

  @override
  Future<String> createFamily(String name) async {
    _families.add(FamilyInfo('f${_families.length + 1}', name.trim(), Role.responsavel));
    return _families.last.id;
  }

  @override
  Future<void> acceptInvite(String code) async {
    final c = code.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (c.length != 8 || c == 'ZZZZZZZZ') throw Exception('convite inválido ou expirado');
    _families.add(FamilyInfo('fx', 'Família convidada', Role.cuidador));
  }

  @override
  Future<Invite> createInvite(String familyId, Role role) async =>
      Invite('K7M2QX9P', DateTime.now().add(const Duration(days: 7)));

  @override
  Future<List<Member>> members(String familyId) async => List.of(_members);

  @override
  Future<void> removeMember(String familyId, String userId) async => _members.removeWhere((m) => m.userId == userId);

  @override
  Future<void> addElder(String familyId, {required String name, required int age}) async {
    _elders.add(ElderInfo('e${_elders.length + 1}', name.trim(), false, Role.responsavel, familyId: familyId));
    _detail = ElderDetail(name.trim(), age, null, [], [], '');
  }

  @override
  Future<List<ElderInfo>> elders() async => List.of(_elders);

  @override
  Future<ElderDetail> elderDetail(String elderId) async => _detail;

  @override
  Future<void> updateElder(String elderId, ElderDetail d) async => _detail = d;

  @override
  Future<List<ContactInfo>> contacts(String elderId) async => List.of(_contacts);

  @override
  Future<void> saveContact(String elderId, ContactInfo c) async {
    _contacts.removeWhere((x) => x.id == c.id && c.id.isNotEmpty);
    _contacts.add(ContactInfo(id: c.id.isEmpty ? 'c${_seq++}' : c.id, name: c.name, relation: c.relation, phone: digitsOnly(c.phone), livesNearby: c.livesNearby, priority: c.priority));
  }

  @override
  Future<void> deleteContact(String id) async => _contacts.removeWhere((c) => c.id == id);

  @override
  Future<List<Medication>> medications(String elderId) async => List.of(_meds)..sort((a, b) => a.time.compareTo(b.time));

  @override
  Future<void> saveMedication(String elderId, Medication m) async {
    final i = _meds.indexWhere((x) => x.id == m.id);
    final n = Medication(id: m.id.isEmpty ? 'm${_seq++}' : m.id, name: m.name, dose: m.dose, time: m.time, stockDays: m.stockDays, takenToday: i >= 0 ? _meds[i].takenToday : false);
    i >= 0 ? _meds[i] = n : _meds.add(n);
  }

  @override
  Future<void> deleteMedication(String id) async => _meds.removeWhere((m) => m.id == id);

  @override
  Future<void> markMedication(String medId, bool taken) async {
    final i = _meds.indexWhere((m) => m.id == medId);
    if (i >= 0) _meds[i] = _meds[i].copyWith(takenToday: taken);
  }

  @override
  Future<List<Vital>> vitals(String elderId) async => List.of(_vitals)..sort((a, b) => b.at.compareTo(a.at));

  @override
  Future<void> addVital(String elderId, VitalKind k, double v, double? v2) async =>
      _vitals.add(Vital('v${_seq++}', k, v, v2, DateTime.now()));

  @override
  Future<void> deleteVital(String id) async => _vitals.removeWhere((v) => v.id == id);

  @override
  Future<List<RoutineItem>> routine(String elderId) async => List.of(_routine)..sort((a, b) => a.time.compareTo(b.time));

  @override
  Future<void> saveRoutine(String elderId, RoutineItem r) async {
    final i = _routine.indexWhere((x) => x.id == r.id);
    final n = RoutineItem(id: r.id.isEmpty ? 'r${_seq++}' : r.id, title: r.title, time: r.time, doneToday: i >= 0 ? _routine[i].doneToday : false);
    i >= 0 ? _routine[i] = n : _routine.add(n);
  }

  @override
  Future<void> deleteRoutine(String id) async => _routine.removeWhere((r) => r.id == id);

  @override
  Future<void> markRoutine(String id, bool done) async {
    final i = _routine.indexWhere((r) => r.id == id);
    if (i >= 0) _routine[i] = _routine[i].copyWith(doneToday: done);
  }

  @override
  Future<List<Geofence>> geofences(String elderId) async => List.of(_fences);

  @override
  Future<void> saveGeofence(String elderId, Geofence g) async {
    final i = _fences.indexWhere((x) => x.id == g.id);
    final n = Geofence(id: g.id.isEmpty ? 'g${_seq++}' : g.id, name: g.name, lat: g.lat, lng: g.lng, radius: g.radius, graceMin: g.graceMin, active: g.active, agreed: g.agreed);
    i >= 0 ? _fences[i] = n : _fences.add(n);
  }

  @override
  Future<void> deleteGeofence(String id) async => _fences.removeWhere((g) => g.id == id);

  @override
  Future<void> logReportExport(String elderId, int days) async => exports.add(days);

  @override
  Future<List<CareEvent>> events(String elderId) async {
    final now = DateTime.now();
    String st(String id) => _verified.contains(id) ? 'verificado' : 'recebido';
    return [
      CareEvent('q1', 'quedaPossivel', st('q1'), now.subtract(const Duration(minutes: 6)), now.subtract(const Duration(minutes: 5)), 88),
      CareEvent('s1', 'sos', st('s1'), now.subtract(const Duration(hours: 3)), now.subtract(const Duration(hours: 3)), null),
      CareEvent('b1', 'estouBem', 'recebido', now.subtract(const Duration(hours: 5)), now.subtract(const Duration(hours: 5)), null),
    ];
  }

  @override
  Future<void> verify(String eventId) async => _verified.add(eventId);

  @override
  Future<void> sendEvent(String elderId, String type, {double? lat, double? lng}) async {
    if (failSend) throw Exception('sem conexão');
    sentEvents.add(type);
  }
}

// ====================================================================== Supabase

class SupabaseCareRepository implements CareRepository {
  final SupabaseClient _c;
  SupabaseCareRepository(this._c);

  @override
  late final PairingRepository pairing = SupabasePairingRepository(_c);

  String get _uid => _c.auth.currentUser!.id;

  @override
  Future<List<FamilyInfo>> families() async {
    final mine = await _c.from('family_members').select('family_id, role').eq('user_id', _uid);
    if (mine.isEmpty) return [];
    final fams = await _c.from('families').select('id, name');
    final names = {for (final f in fams) f['id'] as String: f['name'] as String};
    return [for (final m in mine) FamilyInfo(m['family_id'], names[m['family_id']] ?? 'Família', roleOf(m['role']))];
  }

  @override
  Future<String> createFamily(String name) async => (await _c.rpc('create_family', params: {'p_name': name})) as String;

  @override
  Future<void> acceptInvite(String code) async => _c.rpc('accept_invite', params: {'p_code': code});

  @override
  Future<Invite> createInvite(String familyId, Role role) async {
    final d = await _c.rpc('create_invite', params: {'p_family': familyId, 'p_role': role.name}) as Map;
    return Invite(d['code'] as String, DateTime.parse(d['expires_at'] as String));
  }

  @override
  Future<List<Member>> members(String familyId) async {
    final rows = await _c.rpc('list_members', params: {'p_family': familyId}) as List;
    return [for (final r in rows) Member(r['user_id'], r['name'], roleOf(r['role']))];
  }

  @override
  Future<void> removeMember(String familyId, String userId) async =>
      _c.rpc('remove_member', params: {'p_family': familyId, 'p_user': userId});

  @override
  Future<void> addElder(String familyId, {required String name, required int age}) async {
    // authorized_at: o responsável confirmou na tela que a pessoa foi informada e concorda (consentimento).
    await _c.from('elders').insert({
      'family_id': familyId, 'name': name.trim(), 'age': age,
      'authorized_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<List<ElderInfo>> elders() async {
    final mine = await _c.from('family_members').select('family_id, role').eq('user_id', _uid);
    final roles = {for (final m in mine) m['family_id'] as String: roleOf(m['role'] as String)};
    final rows = await _c.from('elders').select('id, name, watch_linked, family_id').order('name');
    return [
      for (final r in rows)
        ElderInfo(r['id'], r['name'], r['watch_linked'] == true, roles[r['family_id']] ?? Role.visualizacao, familyId: r['family_id']),
    ];
  }

  List<String> _list(dynamic v) => [for (final x in (v as List? ?? [])) x.toString()];

  @override
  Future<ElderDetail> elderDetail(String elderId) async {
    final r = await _c.from('elders').select('name, age, blood_type, allergies, conditions, notes').eq('id', elderId).single();
    return ElderDetail(r['name'], r['age'], r['blood_type'], _list(r['allergies']), _list(r['conditions']), (r['notes'] ?? '') as String);
  }

  @override
  Future<void> updateElder(String elderId, ElderDetail d) => _c.from('elders').update({
        'name': d.name.trim(), 'age': d.age, 'blood_type': d.bloodType,
        'allergies': d.allergies, 'conditions': d.conditions, 'notes': d.notes,
      }).eq('id', elderId);

  @override
  Future<List<ContactInfo>> contacts(String elderId) async {
    final rows = await _c.from('contacts').select().eq('elder_id', elderId).order('priority', ascending: false).order('name');
    return [
      for (final r in rows)
        ContactInfo(id: r['id'], name: r['name'], relation: r['relation'], phone: r['phone'], livesNearby: r['lives_nearby'] == true, priority: r['priority'] ?? 0),
    ];
  }

  @override
  Future<void> saveContact(String elderId, ContactInfo c) async {
    final row = {
      'elder_id': elderId, 'name': c.name.trim(), 'relation': c.relation.trim(),
      'phone': digitsOnly(c.phone), 'lives_nearby': c.livesNearby, 'priority': c.priority,
    };
    if (c.id.isEmpty) {
      await _c.from('contacts').insert(row);
    } else {
      await _c.from('contacts').update(row).eq('id', c.id);
    }
  }

  @override
  Future<void> deleteContact(String id) => _c.from('contacts').delete().eq('id', id);

  @override
  Future<List<Medication>> medications(String elderId) async {
    final meds = await _c.from('medications').select().eq('elder_id', elderId).order('time');
    if (meds.isEmpty) return [];
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day).toUtc().toIso8601String();
    final logs = await _c
        .from('medication_logs')
        .select('medication_id, taken, logged_at')
        .inFilter('medication_id', [for (final m in meds) m['id']])
        .gte('logged_at', startOfDay)
        .order('logged_at');
    final taken = <String, bool>{}; // o último registro do dia vale
    for (final l in logs) {
      taken[l['medication_id']] = l['taken'] == true;
    }
    return [
      for (final m in meds)
        Medication(
          id: m['id'], name: m['name'], dose: m['dose'],
          time: (m['time'] as String).substring(0, 5), stockDays: m['stock_days'] ?? 0,
          takenToday: taken[m['id']] ?? false,
        ),
    ];
  }

  @override
  Future<void> saveMedication(String elderId, Medication m) async {
    final row = {'elder_id': elderId, 'name': m.name.trim(), 'dose': m.dose.trim(), 'time': m.time, 'stock_days': m.stockDays};
    if (m.id.isEmpty) {
      await _c.from('medications').insert(row);
    } else {
      await _c.from('medications').update(row).eq('id', m.id);
    }
  }

  @override
  Future<void> deleteMedication(String id) => _c.from('medications').delete().eq('id', id);

  @override
  Future<void> markMedication(String medId, bool taken) =>
      _c.from('medication_logs').insert({'medication_id': medId, 'taken': taken});

  @override
  Future<List<Vital>> vitals(String elderId) async {
    final rows = await _c.from('vitals').select().eq('elder_id', elderId).order('measured_at', ascending: false).limit(200);
    return [
      for (final r in rows)
        Vital(r['id'], VitalKind.values.firstWhere((k) => k.name == r['kind']), (r['value'] as num).toDouble(),
            (r['value2'] as num?)?.toDouble(), DateTime.parse(r['measured_at']).toLocal()),
    ];
  }

  @override
  Future<void> addVital(String elderId, VitalKind k, double v, double? v2) =>
      _c.from('vitals').insert({'elder_id': elderId, 'kind': k.name, 'value': v, 'value2': v2});

  @override
  Future<void> deleteVital(String id) => _c.from('vitals').delete().eq('id', id);

  @override
  Future<List<RoutineItem>> routine(String elderId) async {
    final items = await _c.from('routine_items').select().eq('elder_id', elderId).order('time');
    if (items.isEmpty) return [];
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day).toUtc().toIso8601String();
    final logs = await _c
        .from('routine_logs')
        .select('routine_id, done, logged_at')
        .inFilter('routine_id', [for (final i in items) i['id']])
        .gte('logged_at', startOfDay)
        .order('logged_at');
    final done = <String, bool>{};
    for (final l in logs) {
      done[l['routine_id']] = l['done'] == true;
    }
    return [for (final i in items) RoutineItem(id: i['id'], title: i['title'], time: (i['time'] as String).substring(0, 5), doneToday: done[i['id']] ?? false)];
  }

  @override
  Future<void> saveRoutine(String elderId, RoutineItem r) async {
    final row = {'elder_id': elderId, 'title': r.title.trim(), 'time': r.time};
    if (r.id.isEmpty) {
      await _c.from('routine_items').insert(row);
    } else {
      await _c.from('routine_items').update(row).eq('id', r.id);
    }
  }

  @override
  Future<void> deleteRoutine(String id) => _c.from('routine_items').delete().eq('id', id);

  @override
  Future<void> markRoutine(String id, bool done) => _c.from('routine_logs').insert({'routine_id': id, 'done': done});

  @override
  Future<List<Geofence>> geofences(String elderId) async {
    final rows = await _c.from('geofences').select().eq('elder_id', elderId).order('name');
    return [
      for (final r in rows)
        Geofence(
          id: r['id'], name: r['name'], lat: (r['center_lat'] as num).toDouble(), lng: (r['center_lng'] as num).toDouble(),
          radius: r['radius_m'], graceMin: (r['grace_min'] as num?)?.toInt() ?? 5, active: r['active'] == true, agreed: r['authorized_at'] != null,
        ),
    ];
  }

  @override
  Future<void> saveGeofence(String elderId, Geofence g) async {
    final row = {
      'elder_id': elderId, 'name': g.name.trim(), 'center_lat': g.lat, 'center_lng': g.lng,
      'radius_m': g.radius, 'grace_min': g.graceMin, 'active': g.active,
      'authorized_at': g.agreed ? DateTime.now().toUtc().toIso8601String() : null,
    };
    if (g.id.isEmpty) {
      await _c.from('geofences').insert(row);
    } else {
      await _c.from('geofences').update(row).eq('id', g.id);
    }
  }

  @override
  Future<void> deleteGeofence(String id) => _c.from('geofences').delete().eq('id', id);

  @override
  Future<void> logReportExport(String elderId, int days) async {
    try {
      await _c.rpc('log_report_export', params: {'p_elder': elderId, 'p_days': days});
    } catch (_) {/* a auditoria não impede o relatório, mas o erro fica no log do servidor */}
  }

  @override
  Future<List<CareEvent>> events(String elderId) async {
    final rows = await _c
        .from('care_events')
        .select('id, type, status, occurred_at, received_at, lat, lng, details')
        .eq('elder_id', elderId)
        .order('occurred_at', ascending: false)
        .limit(100);
    return [
      for (final r in rows)
        CareEvent(
          r['id'], r['type'], r['status'],
          DateTime.parse(r['occurred_at']).toLocal(), DateTime.parse(r['received_at']).toLocal(),
          ((r['details'] as Map?)?['bpm'] as num?)?.toInt(),
          lat: (r['lat'] as num?)?.toDouble(), lng: (r['lng'] as num?)?.toDouble(),
        ),
    ];
  }

  @override
  Future<void> verify(String eventId) => _c.from('care_events').update({
        'status': 'verificado',
        'verified_by': _uid,
        'verified_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', eventId);

  @override
  Future<void> sendEvent(String elderId, String type, {double? lat, double? lng}) async {
    final id = newUuid();
    await _c.from('care_events').insert({
      'id': id, 'elder_id': elderId, 'type': type,
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
      if (lat != null) 'lat': lat, if (lng != null) 'lng': lng,
    });
    // O evento já está salvo. Se o push falhar, a família ainda o vê ao abrir o app.
    try {
      await _c.functions.invoke('notify-event', body: {'event_id': id});
    } catch (_) {}
  }
}
