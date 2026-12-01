import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/watch_platform.dart';

/// Estado da tela do relógio (camada "Estado" da doc: UI → Estado → Plataforma).
class WatchController extends ChangeNotifier {
  final WatchPlatform _p;
  WatchSnapshot snapshot = const WatchSnapshot();
  String? error;
  bool busy = false;
  bool batteryOk = true;
  StreamSubscription<WatchSnapshot>? _sub;

  WatchController(this._p);

  Future<void> init() async {
    snapshot = await _p.current();
    _sub = _p.states.listen((s) {
      snapshot = s;
      notifyListeners();
    });
    notifyListeners();
  }

  Future<void> pair(String code) async {
    busy = true; error = null; notifyListeners();
    try {
      await _p.pair(code);
    } on PairingFailed catch (e) {
      error = e.message;
    } finally {
      busy = false; notifyListeners();
    }
  }

  Future<void> startTracking() => _p.startTracking();
  Future<void> sos() => _p.sendEvent(WatchEventType.sos);
  Future<void> lost() => _p.sendEvent(WatchEventType.perdido);
  Future<void> imOk() => _p.sendEvent(WatchEventType.estouBem);
  Future<void> cancelCountdown() => _p.cancelCountdown();
  Future<void> markDone(String id) => _p.markDone(id);
  Future<void> stopTracking() => _p.stopTracking();

  /// Só faz sentido no celular; o relógio sempre responde "ok".
  Future<void> refreshBattery() async {
    batteryOk = await _p.batteryOk();
    notifyListeners();
  }

  Future<void> allowBattery() async {
    await _p.ignoreBattery();
    await refreshBattery();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
