import '../../../core/network/api_client.dart';
import '../../../core/validation/validation_rules.dart';
import 'vermicompost_models.dart';

/// `/vermicompost/batches` CRUD and logs, exactly as the web view calls them.
class VermicompostRepository {
  VermicompostRepository(this._api);

  final ApiClient _api;

  /// Web `num()`: '' -> null, else the number.
  static double? toNum(String v) => v.trim().isEmpty ? null : parseNum(v);

  Future<List<VermiBed>> beds() async {
    final data = await _api.get('/vermicompost/batches');
    if (data is! List) return const [];
    return data.whereType<Map>().map((e) => VermiBed.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> saveBed(BedForm f) async {
    final body = {
      'name': f.name.trim(),
      'bed_area_m2': toNum(f.bedArea),
      'worm_kg': toNum(f.wormKg),
      'feed_kg_per_week': toNum(f.feed),
      'start_date': f.startDate.isEmpty ? null : f.startDate,
      'notes': f.notes.isEmpty ? null : f.notes,
      'status': f.status.isEmpty ? 'active' : f.status,
    };
    if (f.id != null) {
      await _api.put('/vermicompost/batches/${f.id}', body: body);
    } else {
      await _api.post('/vermicompost/batches', body: body);
    }
  }

  Future<void> deleteBed(int id) => _api.delete('/vermicompost/batches/$id');

  Future<List<VermiLog>> logs(int bedId) async {
    final data = await _api.get('/vermicompost/batches/$bedId/logs');
    if (data is! List) return const [];
    return data.whereType<Map>().map((e) => VermiLog.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  Future<void> addLog(int bedId, {
    required String logType,
    required String amount,
    required String moisture,
    required String temp,
    required String note,
  }) =>
      _api.post('/vermicompost/batches/$bedId/logs', body: {
        'log_type': logType,
        'amount_kg': toNum(amount),
        'moisture_pct': toNum(moisture),
        'temp_c': toNum(temp),
        'note': note.isEmpty ? null : note,
      });
}
