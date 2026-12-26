import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Stop dengan [urutan] dari kepala gudang didahulukan, diurutkan per [group]
/// lalu per urutan. Urutan dinomori per gudang, jadi group wajib ikut diurutkan
/// agar angka dari gudang berbeda tidak saling sisip. Sisa stop mengikuti
/// nearest-neighbour dari stop terurut terakhir, atau dari [start] jika belum
/// ada. Tanpa titik awal sama sekali, sisa stop mempertahankan urutan input.
List<T> orderStops<T>(
  List<T> stops, {
  required LatLng? start,
  required LatLng Function(T) position,
  required int? Function(T) urutan,
  required String Function(T) group,
}) {
  final sequenced = stops.where((s) => urutan(s) != null).toList()
    ..sort((a, b) {
      final byGroup = group(a).compareTo(group(b));
      return byGroup != 0 ? byGroup : urutan(a)!.compareTo(urutan(b)!);
    });
  final remaining = stops.where((s) => urutan(s) == null).toList();

  final origin = sequenced.isNotEmpty ? position(sequenced.last) : start;
  if (origin == null) return [...sequenced, ...remaining];

  final ordered = [...sequenced];
  var current = origin;
  while (remaining.isNotEmpty) {
    var nearest = 0;
    var nearestDistance = double.infinity;
    for (var i = 0; i < remaining.length; i++) {
      final p = position(remaining[i]);
      final d = Geolocator.distanceBetween(
        current.latitude,
        current.longitude,
        p.latitude,
        p.longitude,
      );
      if (d < nearestDistance) {
        nearestDistance = d;
        nearest = i;
      }
    }
    final next = remaining.removeAt(nearest);
    ordered.add(next);
    current = position(next);
  }
  return ordered;
}
