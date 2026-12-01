import 'package:geolocator/geolocator.dart';

/// Posição atual para SOS / "estou perdido". Nunca bloqueia o aviso: sem permissão ou sem sinal, devolve null.
Future<(double, double)?> deviceLocation() async {
  try {
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied || p == LocationPermission.deniedForever) return null;
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 6)),
    );
    return (pos.latitude, pos.longitude);
  } catch (_) {
    return null;
  }
}
