import 'dart:async';
import 'package:flutter/services.dart';

/// Tipos que o relógio envia (subconjunto de care_events.type).
enum WatchEventType { sos, perdido, estouBem, quedaPossivel, teste }

enum Phase { idle, countdown, cancelled, sent }

/// Foto do estado mantido pelo serviço nativo (que continua rodando sem a tela).
class WatchSnapshot {
  final bool paired;
  final String? elderName;
  final bool tracking;
  final Phase phase;
  final int secondsLeft;
  final int queued; // eventos aguardando rede (RF24)
  final DateTime? lastDeliveredAt;
  // Modo demonstração (sensores reais, sem servidor):
  final List<String> events;
  final double accel; // m/s²
  final double gyro; // rad/s

  const WatchSnapshot({
    this.paired = false,
    this.elderName,
    this.tracking = false,
    this.phase = Phase.idle,
    this.secondsLeft = 0,
    this.queued = 0,
    this.lastDeliveredAt,
    this.events = const [],
    this.accel = 0,
    this.gyro = 0,
  });

  factory WatchSnapshot.fromMap(Map m) => WatchSnapshot(
        paired: m['paired'] == true,
        elderName: m['elderName'] as String?,
        tracking: m['tracking'] == true,
        phase: Phase.values.firstWhere((p) => p.name == m['phase'], orElse: () => Phase.idle),
        secondsLeft: (m['secondsLeft'] as num?)?.toInt() ?? 0,
        queued: (m['queued'] as num?)?.toInt() ?? 0,
        lastDeliveredAt: m['lastDeliveredAt'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch((m['lastDeliveredAt'] as num).toInt()),
        events: ((m['events'] as List?) ?? const []).map((e) => e.toString()).toList(),
        accel: (m['accel'] as num?)?.toDouble() ?? 0,
        gyro: (m['gyro'] as num?)?.toDouble() ?? 0,
      );
}

abstract class WatchPlatform {
  Stream<WatchSnapshot> get states;
  Future<WatchSnapshot> current();
  Future<void> configure({required String supabaseUrl, required String anonKey});
  /// Troca o código de 12 caracteres por um token de dispositivo (guardado no nativo).
  /// Lança [PairingFailed] se inválido/expirado.
  Future<void> pair(String code);
  Future<void> startTracking();
  Future<void> sendEvent(WatchEventType type);
  /// "Estou bem" durante a contagem: só cancela a contagem pendente (RN09).
  Future<void> cancelCountdown();
}

class PairingFailed implements Exception {
  final String message;
  PairingFailed(this.message);
  @override
  String toString() => message;
}

/// Ponte para o serviço Kotlin (android/app/src/watch/...).
class MethodChannelWatchPlatform implements WatchPlatform {
  static const _m = MethodChannel('cuidatech/watch');
  static const _e = EventChannel('cuidatech/watch/state');

  @override
  Stream<WatchSnapshot> get states =>
      _e.receiveBroadcastStream().map((e) => WatchSnapshot.fromMap(e as Map));

  @override
  Future<WatchSnapshot> current() async =>
      WatchSnapshot.fromMap(await _m.invokeMethod<Map>('current') ?? {});

  @override
  Future<void> configure({required String supabaseUrl, required String anonKey}) =>
      _m.invokeMethod('configure', {'url': supabaseUrl, 'anonKey': anonKey});

  /// APK de teste: sensores reais, mas pareamento e envio ficam só no aparelho.
  Future<void> configureDemo() => _m.invokeMethod('configure', {'url': '', 'anonKey': '', 'demo': true});

  Future<void> simulateFall() => _m.invokeMethod('simulateFall');

  @override
  Future<void> pair(String code) async {
    try {
      await _m.invokeMethod('pair', {'code': code});
    } on PlatformException catch (e) {
      throw PairingFailed(e.message ?? 'Não foi possível parear');
    }
  }

  @override
  Future<void> startTracking() => _m.invokeMethod('startTracking');

  @override
  Future<void> sendEvent(WatchEventType type) => _m.invokeMethod('sendEvent', {'type': type.name});

  @override
  Future<void> cancelCountdown() => _m.invokeMethod('cancelCountdown');
}

/// Para testes e para rodar sem relógio (dados de teste, como na doc ADR-02).
class MockWatchPlatform implements WatchPlatform {
  final _c = StreamController<WatchSnapshot>.broadcast();
  WatchSnapshot _s = const WatchSnapshot();
  final sent = <WatchEventType>[];
  Timer? _t;
  bool online = true;

  void _emit(WatchSnapshot s) {
    _s = s;
    _c.add(s);
  }

  @override
  Stream<WatchSnapshot> get states => _c.stream;
  @override
  Future<WatchSnapshot> current() async => _s;
  @override
  Future<void> configure({required String supabaseUrl, required String anonKey}) async {}

  @override
  Future<void> pair(String code) async {
    final clean = code.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (clean.length != 12 || clean == 'ZZZZZZZZZZZZ') throw PairingFailed('Código inválido ou expirado');
    _emit(const WatchSnapshot(paired: true, elderName: 'Lúcia'));
  }

  @override
  Future<void> startTracking() async => _emit(WatchSnapshot(paired: true, elderName: _s.elderName, tracking: true));

  @override
  Future<void> sendEvent(WatchEventType type) async {
    sent.add(type);
    _emit(WatchSnapshot(
      paired: true, elderName: _s.elderName, tracking: _s.tracking,
      queued: online ? 0 : _s.queued + 1,
      lastDeliveredAt: online ? DateTime.now() : _s.lastDeliveredAt,
    ));
  }

  /// Simula a detecção de queda (o serviço nativo faz isso com os sensores).
  void simulateFall({int seconds = 30}) {
    var left = seconds;
    _emit(WatchSnapshot(paired: true, elderName: _s.elderName, tracking: true, phase: Phase.countdown, secondsLeft: left));
    _t = Timer.periodic(const Duration(seconds: 1), (t) {
      left--;
      if (left <= 0) {
        t.cancel();
        sendEvent(WatchEventType.quedaPossivel);
        _emit(WatchSnapshot(paired: true, elderName: _s.elderName, tracking: true, phase: Phase.sent, queued: _s.queued, lastDeliveredAt: _s.lastDeliveredAt));
      } else {
        _emit(WatchSnapshot(paired: true, elderName: _s.elderName, tracking: true, phase: Phase.countdown, secondsLeft: left));
      }
    });
  }

  @override
  Future<void> cancelCountdown() async {
    _t?.cancel();
    _emit(WatchSnapshot(paired: true, elderName: _s.elderName, tracking: true, phase: Phase.cancelled));
  }
}
