import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:one_link/models/geu/surat_jalan_models.dart';
import 'package:one_link/models/surat_jalan.dart';

Map<String, dynamic> _apiDetail({String status = 'progress', String? checkinAt}) => {
      'id': 11,
      'surat_jalan_id': 5,
      'supplier_name': 'PT Sumber',
      'supplier_alamat': 'Jl. Raya 1',
      'supplier_phone': '08123',
      'qty_plan': 100,
      'qty_real': 0,
      'status': status,
      'wo_kode': 'WO-1',
      'tot_liter': 2.5,
      'photo_count': 0,
      'pickup_type': 'pickup',
      'urutan': 3,
      'started_at': '2026-12-26 08:00:00',
      'checkin_at': checkinAt,
      'checkin_distance_m': 42,
      'master_phone': '0811',
      'pic_outlet_nama': 'Budi',
      'pic_outlet_phone': '0822',
      'pic_outlet_pending': true,
      'bukti_lokasi_count': 2,
    };

SuratJalanDetail _legacy({
  String? pickupType = 'pickup',
  String? startedAt = '2026-12-26 08:00:00',
  String? checkinAt,
  String status = 'progress',
}) =>
    SuratJalanDetail(
      suratJalanDetailId: '1',
      supplierName: 'S',
      supplierAlamat: 'A',
      supplierPhone: '',
      workOrderKode: 'WO',
      qtyOrder: '0',
      qtyReal: '0',
      harga: '0',
      satuan: 'L',
      status: status,
      supplierGps: '',
      suratJalanDetailGps: '',
      pickupType: pickupType,
      startedAt: startedAt,
      checkinAt: checkinAt,
    );

GeuRutePoo _poo({
  int detailId = 1,
  int? urutan,
  bool hasGps = true,
  String pickupType = 'pickup',
  String status = 'progress',
  String? startedAt,
  String? checkinAt,
}) =>
    GeuRutePoo(
      detailId: detailId,
      suratJalanId: 1,
      sjKode: 'SJ',
      pickupType: pickupType,
      hasGps: hasGps,
      status: status,
      urutan: urutan,
      startedAt: startedAt,
      checkinAt: checkinAt,
    );

void main() {
  test('API json -> detail -> copyWithPhotoUrls -> toLegacy keeps new fields', () {
    final detail = GeuSuratJalanDetail.fromJson(_apiDetail(checkinAt: '2026-12-26 08:10:00'))
        .copyWithPhotoUrls(['https://x/a.webp']);
    final legacy = detail.toLegacy();

    expect(legacy.totLiter, 2.5);
    expect(legacy.photoUrls, ['https://x/a.webp']);
    expect(legacy.supplierPhone, '08123');
    expect(legacy.pickupType, 'pickup');
    expect(legacy.urutan, 3);
    expect(legacy.startedAt, '2026-12-26 08:00:00');
    expect(legacy.checkinAt, '2026-12-26 08:10:00');
    expect(legacy.checkinDistanceM, 42);
    expect(legacy.masterPhone, '0811');
    expect(legacy.picOutletNama, 'Budi');
    expect(legacy.picOutletPhone, '0822');
    expect(legacy.picOutletPending, isTrue);
    expect(legacy.buktiLokasiCount, 2);
  });

  test('SuratJalanDetail survives offline cache round trip', () {
    final original = SuratJalanDetail.fromJson({
      ..._apiDetail(),
      'supplier_phone': '08123',
      'tot_liter': '2.5',
      'photo_urls': ['https://x/a.webp', 'https://x/b.webp'],
    });
    final restored = SuratJalanDetail.fromJson(
      jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>,
    );

    expect(restored.totLiter, 2.5);
    expect(restored.supplierPhone, '08123');
    expect(restored.photoUrls, ['https://x/a.webp', 'https://x/b.webp']);
    expect(restored.pickupType, 'pickup');
    expect(restored.urutan, 3);
    expect(restored.checkinDistanceM, 42);
    expect(restored.picOutletPending, isTrue);
    expect(restored.buktiLokasiCount, 2);
  });

  test('legacy fromJson tolerates missing or invalid tot_liter and photo_urls', () {
    final d = SuratJalanDetail.fromJson({'tot_liter': 'abc'});
    expect(d.totLiter, 1);
    expect(d.photoUrls, isEmpty);
  });

  group('SuratJalanDetail check-in flags', () {
    test('not started: no check-in, no skip', () {
      final d = _legacy(startedAt: null);
      expect(d.needsCheckin, isFalse);
      expect(d.canCheckin, isFalse);
      expect(d.canSkip, isFalse);
    });

    test('started, not checked in: can check-in and skip', () {
      final d = _legacy();
      expect(d.needsCheckin, isTrue);
      expect(d.canCheckin, isTrue);
      expect(d.canSkip, isTrue);
    });

    test('checked in: no check-in, can still skip', () {
      final d = _legacy(checkinAt: '2026-12-26 08:10:00');
      expect(d.needsCheckin, isFalse);
      expect(d.canCheckin, isFalse);
      expect(d.canSkip, isTrue);
    });

    test('done: nothing allowed', () {
      final d = _legacy(status: 'done');
      expect(d.canCheckin, isFalse);
      expect(d.canSkip, isFalse);
    });

    test('pickup_type mandiri: nothing allowed', () {
      final d = _legacy(pickupType: 'mandiri');
      expect(d.isJemput, isFalse);
      expect(d.needsCheckin, isFalse);
      expect(d.canCheckin, isFalse);
      expect(d.canSkip, isFalse);
    });
  });

  group('GeuRuteGudang', () {
    test('ordered / unordered / noGps / canCancelStart', () {
      final gudang = GeuRuteGudang(
        gudangId: 1,
        gudangName: 'G',
        onTrip: true,
        canStart: false,
        canDrive: true,
        items: [
          _poo(detailId: 1, urutan: 2),
          _poo(detailId: 2, urutan: 1),
          _poo(detailId: 3, hasGps: true),
          _poo(detailId: 4, hasGps: false),
          _poo(detailId: 5, pickupType: 'mandiri', urutan: 9),
          _poo(detailId: 6, hasGps: true, status: 'done'),
        ],
      );

      expect(gudang.ordered.map((i) => i.detailId), [2, 1]);
      expect(gudang.unordered.map((i) => i.detailId), [3]);
      expect(gudang.noGps.map((i) => i.detailId), [4]);
      expect(gudang.canCancelStart, isTrue);
    });

    test('canCancelStart is false once a started stop is checked in', () {
      final gudang = GeuRuteGudang(
        gudangId: 1,
        gudangName: 'G',
        onTrip: true,
        canStart: false,
        canDrive: true,
        items: [
          _poo(detailId: 1, urutan: 1, startedAt: 'x', checkinAt: 'y'),
        ],
      );
      expect(gudang.canCancelStart, isFalse);
    });

    test('fromJson accepts null items', () {
      final g = GeuRuteGudang.fromJson({'gudang_id': 1, 'gudang_name': 'G', 'items': null});
      expect(g.items, isEmpty);
    });
  });

  test('GeuWaEstimasi parses with nulls', () {
    final wa = GeuWaEstimasi.fromJson({
      'detail_id': 7,
      'supplier_name': 'S',
      'phone': '',
      'phone_source': 'none',
      'straight_line': false,
      'stop_minutes': 5,
      'message': 'hai',
      'osrm_minutes': null,
      'urutan': null,
      'eta_jam': null,
      'wa_url': null,
      'note': null,
    });
    expect(wa.detailId, 7);
    expect(wa.urutan, isNull);
    expect(wa.osrmMinutes, isNull);
    expect(wa.etaJam, isNull);
    expect(wa.waUrl, isNull);
    expect(wa.note, isNull);
    expect(wa.stopMinutes, 5);
  });
}
