import '../surat_jalan.dart';

/// Raw shapes returned by the new Go API (apipi.greenenergiutama.co.id,
/// /api-tms/surat-jalan/*). Kept separate from the legacy `SuratJalan`
/// model (lib/models/surat_jalan.dart) because the field sets genuinely
/// differ; `toLegacy()` below adapts them so the existing driver screens
/// (dashboard, detail, navigation, pickup process) keep working unchanged.

const _indoMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Ags', 'Sep', 'Okt', 'Nov', 'Des',
];

/// The list endpoint sends plain "YYYY-MM-DD" while the raw header model
/// (GetByID) sends full RFC3339 ("YYYY-MM-DDT00:00:00Z") — this handles
/// both and always returns a human date ("14 Ags 2026"), never a raw
/// timestamp string, so screens never need to know which shape they got.
String formatIndoDate(String? raw) {
  if (raw == null || raw.isEmpty) return '-';
  final datePart = raw.split('T').first;
  final parts = datePart.split('-');
  if (parts.length != 3) return raw;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final day = int.tryParse(parts[2]);
  if (year == null || month == null || day == null || month < 1 || month > 12) {
    return raw;
  }
  return '${day.toString().padLeft(2, '0')} ${_indoMonths[month - 1]} $year';
}

class GeuPagination {
  final int currentPage;
  final int perPage;
  final int totalRecords;
  final int totalPages;
  final bool hasNext;
  final bool hasPrev;

  GeuPagination({
    required this.currentPage,
    required this.perPage,
    required this.totalRecords,
    required this.totalPages,
    required this.hasNext,
    required this.hasPrev,
  });

  factory GeuPagination.fromJson(Map<String, dynamic> json) {
    return GeuPagination(
      currentPage: json['current_page'] ?? 1,
      perPage: json['per_page'] ?? 10,
      totalRecords: json['total_records'] ?? 0,
      totalPages: json['total_pages'] ?? 1,
      hasNext: json['has_next'] ?? false,
      hasPrev: json['has_prev'] ?? false,
    );
  }
}

/// GET /api-tms/surat-jalan (list item) — shallow summary, no per-supplier
/// detail (backend does NOT embed `t_surat_jalan_detail` rows here).
class GeuSuratJalanListItem {
  final int id;
  final String? kode;
  final String? tgl;
  final int? pickupId;
  final String? kodePickup;
  final String status;
  final String? gudangName;
  final String? driverName;
  final String? fleetPlat;
  final double qtyReal;
  final String? satuanName;
  final int totalSupplier;
  final int selesaiSupplier;

  GeuSuratJalanListItem({
    required this.id,
    this.kode,
    this.tgl,
    this.pickupId,
    this.kodePickup,
    required this.status,
    this.gudangName,
    this.driverName,
    this.fleetPlat,
    required this.qtyReal,
    this.satuanName,
    required this.totalSupplier,
    required this.selesaiSupplier,
  });

  factory GeuSuratJalanListItem.fromJson(Map<String, dynamic> json) {
    return GeuSuratJalanListItem(
      id: json['id'] ?? 0,
      kode: json['kode']?.toString(),
      tgl: json['tgl']?.toString(),
      pickupId: json['pickup_id'],
      kodePickup: json['kode_pickup']?.toString(),
      status: json['status']?.toString() ?? 'progress',
      gudangName: json['gudang_name']?.toString(),
      driverName: json['driver_name']?.toString(),
      fleetPlat: json['fleet_plat']?.toString(),
      qtyReal: (json['qty_real'] as num?)?.toDouble() ?? 0,
      satuanName: json['satuan_name']?.toString(),
      totalSupplier: json['total_supplier'] ?? 0,
      selesaiSupplier: json['selesai_supplier'] ?? 0,
    );
  }

  /// Adapts to the legacy card shape used by dashboard_screen.dart /
  /// pickup_history_screen.dart. `suratJalanDetail` is intentionally left
  /// empty here — the list endpoint doesn't carry per-supplier rows; call
  /// GeuSuratJalanService.getById() when the user opens a card to get the
  /// fully-hydrated object (with real supplier names, photos, etc).
  SuratJalan toLegacy() {
    final percentage = totalSupplier > 0
        ? ((selesaiSupplier / totalSupplier) * 100).round()
        : 0;
    return SuratJalan(
      suratJalanId: id.toString(),
      kode: kode ?? '-',
      tanggal: tgl ?? '',
      tanggalFormatted: formatIndoDate(tgl),
      status: status,
      kodePickup: kodePickup ?? '-',
      driverName: driverName ?? '-',
      plat: fleetPlat ?? '-',
      gudangName: gudangName ?? '-',
      gudangGps: '',
      supplierNames: '-',
      totalSuppliers: totalSupplier.toString(),
      totalQty: qtyReal.toString(),
      totalQtyReal: qtyReal.toString(),
      totalLiter: qtyReal.toString(),
      totalHarga: '0',
      progress: Progress(
        totalItems: totalSupplier.toString(),
        completedItems: selesaiSupplier.toString(),
        pickupItems: '0',
        cancelledItems: '0',
        percentage: percentage,
        statusSummary: StatusSummary(
          done: selesaiSupplier.toString(),
          pickup: '0',
          pending: 0,
          cancelled: '0',
        ),
      ),
      createdAt: '',
      updatedAt: '',
      suratJalanDetail: const [],
    );
  }
}

/// GET /api-tms/surat-jalan/:id -> "header" (raw t_surat_jalan row, GORM
/// model JSON tags incl. nested `pickup`).
class GeuSuratJalanHeader {
  final int id;
  final String? kode;
  final String? tgl;
  final int? pickupId;
  final String status;
  final Map<String, dynamic>? pickup;

  GeuSuratJalanHeader({
    required this.id,
    this.kode,
    this.tgl,
    this.pickupId,
    required this.status,
    this.pickup,
  });

  factory GeuSuratJalanHeader.fromJson(Map<String, dynamic> json) {
    return GeuSuratJalanHeader(
      id: json['id'] ?? 0,
      kode: json['kode']?.toString(),
      tgl: json['tgl']?.toString(),
      pickupId: json['pickup_id'],
      status: json['status']?.toString() ?? 'progress',
      pickup: json['pickup'] is Map
          ? Map<String, dynamic>.from(json['pickup'])
          : null,
    );
  }

  String get kodePickup => pickup?['kode']?.toString() ?? '-';
  int? get driverId => pickup?['driver_id'];
  int? get fleetId => pickup?['fleet_id'];
}

/// One row of GET /api-tms/surat-jalan/:id -> "details".
class GeuSuratJalanDetail {
  final int id;
  final int? suratJalanId;
  final int? pickupDetailId;
  final String? supplierName;
  final String? supplierAlamat;
  final String? supplierPhone;
  final double qtyPlan;
  final double qtyReal;
  final String status;
  final String? keteranganCancel;
  final String? gps;
  final String? foto;
  final String? supplierGps;
  final String? woKode;
  final String? picName;
  final String? kemasanPlanName;
  final String? satuanName;
  final String? ttd;
  final String? fotoAt;
  final String? ttdAt;
  final int photoCount;
  /// Liter-per-kemasan conversion factor (m_kemasan.tot_liter) — powers the
  /// "Per Kemasan" / "Per Liter" toggle on the confirm screen, same as
  /// totLiter in application/views/surat-jalan/detail_form.php (web).
  final double totLiter;
  /// Populated separately via GeuSuratJalanService.getDetailPhotos() when
  /// photoCount > 0 — `foto` above is the legacy singular column, which the
  /// multi-photo upload flow never backfills (see getById() in
  /// surat_jalan_service.dart), so it's usually null even when real photos
  /// exist.
  final List<String> photoUrls;
  final String? pickupType;
  final int? urutan;
  final String? startedAt;
  final String? skippedAt;
  final String? checkinAt;
  final int? checkinDistanceM;
  final String? checkoutAt;
  final String? masterPhone;
  final String? picOutletNama;
  final String? picOutletPhone;
  final bool picOutletPending;
  final int buktiLokasiCount;

  GeuSuratJalanDetail({
    required this.id,
    this.suratJalanId,
    this.pickupDetailId,
    this.supplierName,
    this.supplierAlamat,
    this.supplierPhone,
    required this.qtyPlan,
    required this.qtyReal,
    required this.status,
    this.keteranganCancel,
    this.gps,
    this.foto,
    this.supplierGps,
    this.woKode,
    this.picName,
    this.kemasanPlanName,
    this.satuanName,
    this.ttd,
    this.fotoAt,
    this.ttdAt,
    required this.photoCount,
    this.totLiter = 1,
    this.photoUrls = const [],
    this.pickupType,
    this.urutan,
    this.startedAt,
    this.skippedAt,
    this.checkinAt,
    this.checkinDistanceM,
    this.checkoutAt,
    this.masterPhone,
    this.picOutletNama,
    this.picOutletPhone,
    this.picOutletPending = false,
    this.buktiLokasiCount = 0,
  });

  GeuSuratJalanDetail copyWithPhotoUrls(List<String> urls) => GeuSuratJalanDetail(
        id: id,
        suratJalanId: suratJalanId,
        pickupDetailId: pickupDetailId,
        supplierName: supplierName,
        supplierAlamat: supplierAlamat,
        supplierPhone: supplierPhone,
        qtyPlan: qtyPlan,
        qtyReal: qtyReal,
        status: status,
        keteranganCancel: keteranganCancel,
        gps: gps,
        foto: foto,
        supplierGps: supplierGps,
        woKode: woKode,
        picName: picName,
        kemasanPlanName: kemasanPlanName,
        satuanName: satuanName,
        ttd: ttd,
        fotoAt: fotoAt,
        ttdAt: ttdAt,
        photoCount: photoCount,
        totLiter: totLiter,
        photoUrls: urls,
        pickupType: pickupType,
        urutan: urutan,
        startedAt: startedAt,
        skippedAt: skippedAt,
        checkinAt: checkinAt,
        checkinDistanceM: checkinDistanceM,
        checkoutAt: checkoutAt,
        masterPhone: masterPhone,
        picOutletNama: picOutletNama,
        picOutletPhone: picOutletPhone,
        picOutletPending: picOutletPending,
        buktiLokasiCount: buktiLokasiCount,
      );

  factory GeuSuratJalanDetail.fromJson(Map<String, dynamic> json) {
    return GeuSuratJalanDetail(
      id: json['id'] ?? 0,
      suratJalanId: json['surat_jalan_id'],
      pickupDetailId: json['pickup_detail_id'],
      supplierName: json['supplier_name']?.toString(),
      supplierAlamat: json['supplier_alamat']?.toString(),
      supplierPhone: json['supplier_phone']?.toString() ??
          json['phone']?.toString() ??
          json['supplier_hp']?.toString() ??
          json['no_hp']?.toString() ??
          json['hp']?.toString(),
      qtyPlan: (json['qty_plan'] as num?)?.toDouble() ?? 0,
      qtyReal: (json['qty_real'] as num?)?.toDouble() ?? 0,
      status: json['status']?.toString() ?? 'progress',
      keteranganCancel: json['keterangan_cancel']?.toString(),
      gps: json['gps']?.toString(),
      foto: json['foto']?.toString(),
      supplierGps: json['supplier_gps']?.toString(),
      woKode: json['wo_kode']?.toString(),
      picName: json['pic_name']?.toString(),
      kemasanPlanName: json['kemasan_plan_name']?.toString(),
      satuanName: json['satuan_name']?.toString(),
      ttd: json['ttd']?.toString(),
      fotoAt: json['foto_at']?.toString(),
      ttdAt: json['ttd_at']?.toString(),
      photoCount: json['photo_count'] ?? 0,
      totLiter: (json['tot_liter'] as num?)?.toDouble() ?? 1,
      pickupType: json['pickup_type']?.toString(),
      urutan: (json['urutan'] as num?)?.toInt(),
      startedAt: json['started_at']?.toString(),
      skippedAt: json['skipped_at']?.toString(),
      checkinAt: json['checkin_at']?.toString(),
      checkinDistanceM: (json['checkin_distance_m'] as num?)?.toInt(),
      checkoutAt: json['checkout_at']?.toString(),
      masterPhone: json['master_phone']?.toString(),
      picOutletNama: json['pic_outlet_nama']?.toString(),
      picOutletPhone: json['pic_outlet_phone']?.toString(),
      picOutletPending: json['pic_outlet_pending'] == true,
      buktiLokasiCount: (json['bukti_lokasi_count'] as num?)?.toInt() ?? 0,
    );
  }

  SuratJalanDetail toLegacy() {
    return SuratJalanDetail(
      suratJalanDetailId: id.toString(),
      supplierName: supplierName ?? '-',
      supplierAlamat: supplierAlamat ?? '-',
      supplierPhone: supplierPhone ?? '',
      workOrderKode: woKode ?? '-',
      qtyOrder: qtyPlan.toString(),
      qtyReal: qtyReal.toString(),
      harga: '0',
      satuan: kemasanPlanName ?? satuanName ?? '-',
      status: status,
      supplierGps: supplierGps ?? '',
      suratJalanDetailGps: gps ?? '',
      // `foto`/`ttd` here are already full URLs (backend resolves them via
      // ResolveFilemanagerURL) — SuratJalanDetail.fotoUrl/ttdUrl only add a
      // domain when the value looks like a bare relative path, so a full
      // URL passes through untouched.
      foto: foto,
      ttd: ttd,
      fotoAt: fotoAt,
      ttdAt: ttdAt,
      totLiter: totLiter,
      photoUrls: photoUrls,
      pickupType: pickupType,
      urutan: urutan,
      startedAt: startedAt,
      skippedAt: skippedAt,
      checkinAt: checkinAt,
      checkinDistanceM: checkinDistanceM,
      checkoutAt: checkoutAt,
      masterPhone: masterPhone,
      picOutletNama: picOutletNama,
      picOutletPhone: picOutletPhone,
      picOutletPending: picOutletPending,
      buktiLokasiCount: buktiLokasiCount,
    );
  }
}

/// One stop of GET /api-tms/surat-jalan/rute (flattened pickup detail).
class GeuRutePoo {
  final int detailId;
  final int suratJalanId;
  final String sjKode;
  final String? pickupKode;
  final String pickupType;
  final String? woKode;
  final String? supplierName;
  final String? alamat;
  final bool hasGps;
  final String status;
  final int? urutan;
  final String? startedAt;
  final String? skippedAt;
  final String? checkinAt;
  final String? checkoutAt;
  final int? driverId;
  final String? driverName;
  final String? fleetPlat;

  GeuRutePoo({
    required this.detailId,
    required this.suratJalanId,
    required this.sjKode,
    this.pickupKode,
    required this.pickupType,
    this.woKode,
    this.supplierName,
    this.alamat,
    required this.hasGps,
    required this.status,
    this.urutan,
    this.startedAt,
    this.skippedAt,
    this.checkinAt,
    this.checkoutAt,
    this.driverId,
    this.driverName,
    this.fleetPlat,
  });

  factory GeuRutePoo.fromJson(Map<String, dynamic> json) {
    return GeuRutePoo(
      detailId: (json['detail_id'] as num?)?.toInt() ?? 0,
      suratJalanId: (json['surat_jalan_id'] as num?)?.toInt() ?? 0,
      sjKode: json['sj_kode']?.toString() ?? '',
      pickupKode: json['pickup_kode']?.toString(),
      pickupType: json['pickup_type']?.toString() ?? '',
      woKode: json['wo_kode']?.toString(),
      supplierName: json['supplier_name']?.toString(),
      alamat: json['alamat']?.toString(),
      hasGps: json['has_gps'] == true,
      status: json['status']?.toString() ?? '',
      urutan: (json['urutan'] as num?)?.toInt(),
      startedAt: json['started_at']?.toString(),
      skippedAt: json['skipped_at']?.toString(),
      checkinAt: json['checkin_at']?.toString(),
      checkoutAt: json['checkout_at']?.toString(),
      driverId: (json['driver_id'] as num?)?.toInt(),
      driverName: json['driver_name']?.toString(),
      fleetPlat: json['fleet_plat']?.toString(),
    );
  }

  bool get isActive => status != 'done' && status != 'cancel';
}

/// One gudang of GET /api-tms/surat-jalan/rute.
class GeuRuteGudang {
  final int gudangId;
  final String gudangName;
  final bool onTrip;
  final bool canStart;
  final bool canDrive;
  final List<GeuRutePoo> items;

  GeuRuteGudang({
    required this.gudangId,
    required this.gudangName,
    required this.onTrip,
    required this.canStart,
    required this.canDrive,
    required this.items,
  });

  factory GeuRuteGudang.fromJson(Map<String, dynamic> json) {
    return GeuRuteGudang(
      gudangId: (json['gudang_id'] as num?)?.toInt() ?? 0,
      gudangName: json['gudang_name']?.toString() ?? '',
      onTrip: json['on_trip'] == true,
      canStart: json['can_start'] == true,
      canDrive: json['can_drive'] == true,
      items: ((json['items'] as List?) ?? const [])
          .map((e) => GeuRutePoo.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  List<GeuRutePoo> get ordered => items
      .where((i) => i.pickupType == 'pickup' && i.urutan != null)
      .toList()
    ..sort((a, b) => a.urutan!.compareTo(b.urutan!));

  List<GeuRutePoo> get unordered => items
      .where((i) => i.pickupType == 'pickup' && i.urutan == null && i.hasGps && i.isActive)
      .toList();

  List<GeuRutePoo> get noGps =>
      items.where((i) => i.pickupType == 'pickup' && !i.hasGps && i.isActive).toList();

  bool get canCancelStart =>
      canDrive &&
      onTrip &&
      !ordered.any((i) =>
          i.startedAt != null && i.isActive && (i.checkinAt != null || i.status != 'progress'));
}

class GeuRuteResponse {
  final String tgl;
  final List<GeuRuteGudang> gudang;

  GeuRuteResponse({required this.tgl, required this.gudang});

  factory GeuRuteResponse.fromJson(Map<String, dynamic> json) {
    return GeuRuteResponse(
      tgl: json['tgl']?.toString() ?? '',
      gudang: ((json['gudang'] as List?) ?? const [])
          .map((e) => GeuRuteGudang.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

/// WA message + ETA for one stop, returned by rute start / skip / wa-estimasi.
class GeuWaEstimasi {
  final int detailId;
  final int? urutan;
  final String supplierName;
  final String phone;
  final String phoneSource;
  final int? osrmMinutes;
  final bool straightLine;
  final int stopMinutes;
  final String? etaJam;
  final String message;
  final String? waUrl;
  final String? note;

  GeuWaEstimasi({
    required this.detailId,
    this.urutan,
    required this.supplierName,
    required this.phone,
    required this.phoneSource,
    this.osrmMinutes,
    required this.straightLine,
    required this.stopMinutes,
    this.etaJam,
    required this.message,
    this.waUrl,
    this.note,
  });

  factory GeuWaEstimasi.fromJson(Map<String, dynamic> json) {
    return GeuWaEstimasi(
      detailId: (json['detail_id'] as num?)?.toInt() ?? 0,
      urutan: (json['urutan'] as num?)?.toInt(),
      supplierName: json['supplier_name']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      phoneSource: json['phone_source']?.toString() ?? '',
      osrmMinutes: (json['osrm_minutes'] as num?)?.toInt(),
      straightLine: json['straight_line'] == true,
      stopMinutes: (json['stop_minutes'] as num?)?.toInt() ?? 0,
      etaJam: json['eta_jam']?.toString(),
      message: json['message']?.toString() ?? '',
      waUrl: json['wa_url']?.toString(),
      note: json['note']?.toString(),
    );
  }
}

/// Location-check photos of one WO, already resolved to full URLs by the service.
class GeuWoPhotos {
  final String? checkinPhoto;
  final String? checkoutPhoto;

  GeuWoPhotos({this.checkinPhoto, this.checkoutPhoto});

  factory GeuWoPhotos.fromJson(Map<String, dynamic> json) {
    return GeuWoPhotos(
      checkinPhoto: json['checkin_photo']?.toString(),
      checkoutPhoto: json['checkout_photo']?.toString(),
    );
  }

  bool get hasAny => checkinPhoto != null || checkoutPhoto != null;
}

class GeuCheckinResult {
  final String checkinAt;
  final int? distanceM;
  final int maxDistanceM;

  GeuCheckinResult({required this.checkinAt, this.distanceM, required this.maxDistanceM});

  factory GeuCheckinResult.fromJson(Map<String, dynamic> json) {
    return GeuCheckinResult(
      checkinAt: json['checkin_at']?.toString() ?? '',
      distanceM: (json['distance_m'] as num?)?.toInt(),
      maxDistanceM: (json['max_distance_m'] as num?)?.toInt() ?? 0,
    );
  }
}

/// GET /api-tms/surat-jalan/detail/:detailId/photos (one row).
class GeuSuratJalanPhoto {
  final int id;
  final int suratJalanDetailId;
  final String? filename;
  final String filePath;
  final String? photoType;
  final String? description;
  final String? uploadAt;
  final String deleteStatus;

  GeuSuratJalanPhoto({
    required this.id,
    required this.suratJalanDetailId,
    this.filename,
    required this.filePath,
    this.photoType,
    this.description,
    this.uploadAt,
    required this.deleteStatus,
  });

  factory GeuSuratJalanPhoto.fromJson(Map<String, dynamic> json) {
    return GeuSuratJalanPhoto(
      id: json['id'] ?? 0,
      suratJalanDetailId: json['surat_jalan_detail_id'] ?? 0,
      filename: json['filename']?.toString(),
      filePath: json['file_path']?.toString() ?? '',
      photoType: json['photo_type']?.toString(),
      description: json['description']?.toString(),
      uploadAt: json['upload_at']?.toString(),
      deleteStatus: json['delete_status']?.toString() ?? 'none',
    );
  }
}

/// Builds a fully-hydrated legacy `SuratJalan` (header + real detail rows)
/// from a GET /api-tms/surat-jalan/:id response — used once the driver taps
/// a card, so the existing detail/navigation/process screens get the same
/// richness the old API used to embed directly in the list response.
SuratJalan buildLegacySuratJalan(
  GeuSuratJalanHeader header,
  List<GeuSuratJalanDetail> details,
) {
  final total = details.length;
  final done = details.where((d) => d.status == 'done').length;
  final percentage = total > 0 ? ((done / total) * 100).round() : 0;
  final totalQty = details.fold<double>(0, (sum, d) => sum + d.qtyPlan);
  final totalQtyReal = details.fold<double>(0, (sum, d) => sum + d.qtyReal);
  final supplierNames = details
      .map((d) => d.supplierName)
      .whereType<String>()
      .where((s) => s.isNotEmpty)
      .toSet()
      .join(', ');

  return SuratJalan(
    suratJalanId: header.id.toString(),
    kode: header.kode ?? '-',
    tanggal: header.tgl ?? '',
    tanggalFormatted: formatIndoDate(header.tgl),
    status: header.status,
    kodePickup: header.kodePickup,
    driverId: header.driverId?.toString(),
    driverName: '-',
    plat: '-',
    gudangName: '-',
    gudangGps: '',
    supplierNames: supplierNames.isEmpty ? '-' : supplierNames,
    totalSuppliers: total.toString(),
    totalQty: totalQty.toString(),
    totalQtyReal: totalQtyReal.toString(),
    totalLiter: totalQtyReal.toString(),
    totalHarga: '0',
    progress: Progress(
      totalItems: total.toString(),
      completedItems: done.toString(),
      pickupItems: details.where((d) => d.status == 'pickup').length.toString(),
      cancelledItems: details.where((d) => d.status == 'cancel').length.toString(),
      percentage: percentage,
      statusSummary: StatusSummary(
        done: done.toString(),
        pickup: details.where((d) => d.status == 'pickup').length.toString(),
        pending: details.where((d) => d.status == 'progress').length,
        cancelled: details.where((d) => d.status == 'cancel').length.toString(),
      ),
    ),
    createdAt: '',
    updatedAt: '',
    suratJalanDetail: details.map((d) => d.toLegacy()).toList(),
  );
}
