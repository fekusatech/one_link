import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:one_link/utils/stop_order.dart';

class _Stop {
  final String id;
  final LatLng pos;
  final int? urutan;
  final String gudang;

  const _Stop(this.id, this.pos, {this.urutan, this.gudang = 'G1'});
}

List<String> _ids(List<_Stop> stops, {LatLng? start}) => orderStops<_Stop>(
  stops,
  start: start,
  position: (s) => s.pos,
  urutan: (s) => s.urutan,
  group: (s) => s.gudang,
).map((s) => s.id).toList();

void main() {
  const origin = LatLng(0, 0);

  test('tanpa urutan: nearest-neighbour dari start', () {
    final stops = [
      const _Stop('a', LatLng(0, 3)),
      const _Stop('b', LatLng(0, 1)),
      const _Stop('c', LatLng(0, 2)),
    ];
    expect(_ids(stops, start: origin), ['b', 'c', 'a']);
  });

  test('semua punya urutan: jarak diabaikan', () {
    final stops = [
      const _Stop('far', LatLng(0, 50), urutan: 1),
      const _Stop('near', LatLng(0, 0.1), urutan: 3),
      const _Stop('mid', LatLng(0, 5), urutan: 2),
    ];
    expect(_ids(stops, start: origin), ['far', 'mid', 'near']);
  });

  test('campuran: urutan dulu, sisanya nearest dari stop terurut terakhir', () {
    final stops = [
      const _Stop('p', LatLng(0, 0.5)), // paling dekat start, jauh dari 'y'
      const _Stop('y', LatLng(0, 20), urutan: 2),
      const _Stop('x', LatLng(0, 10), urutan: 1),
      const _Stop('q', LatLng(0, 21)),
    ];
    expect(_ids(stops, start: origin), ['x', 'y', 'q', 'p']);
  });

  test('dua gudang dengan angka sama tidak saling sisip', () {
    final stops = [
      const _Stop('B2', LatLng(0, 0), urutan: 2, gudang: 'B'),
      const _Stop('A1', LatLng(0, 0), urutan: 1, gudang: 'A'),
      const _Stop('B1', LatLng(0, 0), urutan: 1, gudang: 'B'),
      const _Stop('A2', LatLng(0, 0), urutan: 2, gudang: 'A'),
    ];
    expect(_ids(stops), ['A1', 'A2', 'B1', 'B2']);
  });

  test('start null tanpa urutan: pertahankan urutan input', () {
    final stops = [
      const _Stop('c', LatLng(0, 3)),
      const _Stop('a', LatLng(0, 1)),
      const _Stop('b', LatLng(0, 2)),
    ];
    expect(_ids(stops), ['c', 'a', 'b']);
  });

  test('input tidak berubah', () {
    final stops = [
      const _Stop('b', LatLng(0, 2), urutan: 2),
      const _Stop('a', LatLng(0, 1)),
      const _Stop('c', LatLng(0, 3), urutan: 1),
    ];
    final before = List<_Stop>.from(stops);
    _ids(stops, start: origin);
    expect(stops, before);
  });
}
