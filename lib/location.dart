import 'package:geolocator/geolocator.dart';

/// Wynik próby pobrania lokalizacji: pozycja albo powód, dla którego jej nie ma.
class LocationResult {
  final Position? position;
  final String? problem;

  const LocationResult.ok(Position this.position) : problem = null;
  const LocationResult.fail(String this.problem) : position = null;
}

/// Pyta o zgodę (jeśli trzeba) i pobiera aktualną pozycję telefonu.
Future<LocationResult> getCurrentLocation() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      return const LocationResult.fail('Włącz lokalizację w telefonie.');
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied) {
      return const LocationResult.fail('Aplikacja nie ma zgody na lokalizację.');
    }
    if (perm == LocationPermission.deniedForever) {
      return const LocationResult.fail(
          'Zgoda na lokalizację jest zablokowana. Włącz ją w ustawieniach telefonu.');
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
    return LocationResult.ok(pos);
  } catch (_) {
    return const LocationResult.fail(
        'Nie udało się ustalić lokalizacji. Spróbuj ponownie na zewnątrz.');
  }
}
