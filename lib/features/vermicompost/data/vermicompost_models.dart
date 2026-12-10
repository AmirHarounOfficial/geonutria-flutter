import 'package:equatable/equatable.dart';

double? _d(dynamic v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

/// JS `String(n)` for numbers shown on the bed card (12 for 12.0).
String vcNum(num? v) {
  if (v == null) return '';
  if (v == v.truncateToDouble() && v.abs() < 1e15) return v.toInt().toString();
  return v.toString();
}

/// A bed from `GET /vermicompost/batches`.
class VermiBed extends Equatable {
  const VermiBed({
    required this.id,
    required this.name,
    this.bedAreaM2,
    this.wormKg,
    this.feedKgPerWeek,
    this.startDate,
    this.notes,
    this.status = 'active',
    this.lastMoisturePct,
    this.lastTempC,
    this.harvestedKg,
  });

  factory VermiBed.fromJson(Map<String, dynamic> j) => VermiBed(
        id: (j['id'] as num?)?.toInt() ?? 0,
        name: '${j['name'] ?? ''}',
        bedAreaM2: _d(j['bed_area_m2']),
        wormKg: _d(j['worm_kg']),
        feedKgPerWeek: _d(j['feed_kg_per_week']),
        startDate: j['start_date'] == null ? null : '${j['start_date']}',
        notes: j['notes'] == null ? null : '${j['notes']}',
        status: '${j['status'] ?? 'active'}',
        lastMoisturePct: _d(j['last_moisture_pct']),
        lastTempC: _d(j['last_temp_c']),
        harvestedKg: _d(j['harvested_kg']),
      );

  final int id;
  final String name;
  final double? bedAreaM2;
  final double? wormKg;
  final double? feedKgPerWeek;
  final String? startDate;
  final String? notes;
  final String status;
  final double? lastMoisturePct;
  final double? lastTempC;
  final double? harvestedKg;

  /// Web `bedHealth`: unknown / good / warn.
  String get health {
    if (lastMoisturePct == null && lastTempC == null) return 'unknown';
    final okM = lastMoisturePct == null || (lastMoisturePct! >= 60 && lastMoisturePct! <= 85);
    final okT = lastTempC == null || (lastTempC! >= 15 && lastTempC! <= 30);
    return okM && okT ? 'good' : 'warn';
  }

  /// `round(worm_kg × 0.5 × 7, 1 dp)` kg/week; null when no worms.
  double? get suggestedWeekly => (wormKg ?? 0) != 0 ? (wormKg! * 0.5 * 7 * 10).round() / 10 : null;

  /// `worm_kg / bed_area_m2`, 1 dp.
  double? get density =>
      ((wormKg ?? 0) != 0 && (bedAreaM2 ?? 0) != 0) ? ((wormKg! / bedAreaM2!) * 10).round() / 10 : null;

  @override
  List<Object?> get props =>
      [id, name, bedAreaM2, wormKg, feedKgPerWeek, startDate, notes, status, lastMoisturePct, lastTempC, harvestedKg];
}

/// A log entry from `GET /vermicompost/batches/{id}/logs`.
class VermiLog extends Equatable {
  const VermiLog({required this.id, required this.logType, this.amountKg, this.moisturePct, this.tempC, this.note, this.createdAt});

  factory VermiLog.fromJson(Map<String, dynamic> j) => VermiLog(
        id: (j['id'] as num?)?.toInt() ?? 0,
        logType: '${j['log_type'] ?? ''}',
        amountKg: _d(j['amount_kg']),
        moisturePct: _d(j['moisture_pct']),
        tempC: _d(j['temp_c']),
        note: (j['note'] == null || '${j['note']}'.isEmpty) ? null : '${j['note']}',
        createdAt: j['created_at'] == null ? null : '${j['created_at']}',
      );

  final int id;
  final String logType;
  final double? amountKg;
  final double? moisturePct;
  final double? tempC;
  final String? note;
  final String? createdAt;

  @override
  List<Object?> get props => [id, logType, amountKg, moisturePct, tempC, note, createdAt];
}

/// Bed form values, all strings like the web `EMPTY` object.
class BedForm {
  const BedForm({
    this.id,
    this.name = '',
    this.bedArea = '',
    this.wormKg = '',
    this.feed = '',
    this.startDate = '',
    this.notes = '',
    this.status = 'active',
  });

  factory BedForm.fromBed(VermiBed b) {
    final start = b.startDate ?? '';
    return BedForm(
      id: b.id,
      name: b.name,
      bedArea: b.bedAreaM2 == null ? '' : vcNum(b.bedAreaM2),
      wormKg: b.wormKg == null ? '' : vcNum(b.wormKg),
      feed: b.feedKgPerWeek == null ? '' : vcNum(b.feedKgPerWeek),
      startDate: start.length > 10 ? start.substring(0, 10) : start,
      notes: b.notes ?? '',
      status: b.status,
    );
  }

  final int? id;
  final String name;
  final String bedArea;
  final String wormKg;
  final String feed;
  final String startDate;
  final String notes;
  final String status;
}
