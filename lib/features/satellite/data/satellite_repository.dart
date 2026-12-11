import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/image_guards.dart';

/// `POST /satellite-analysis` and `POST /count-palm-trees` (web SatelliteView).
class SatelliteRepository {
  SatelliteRepository(this._api);

  final ApiClient _api;

  /// One analysis attempt; returns the raw JSON (`status`, `rgb`, `indices`, `meta`).
  Future<Map<String, dynamic>> analyze(Map<String, dynamic> body) async {
    final data = await _api.post('/satellite-analysis', body: body);
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }

  /// Multipart `file` + `user_id`; returns the raw JSON (`status`, `palm_count`, `annotated_image`).
  Future<Map<String, dynamic>> countPalms(Uint8List bytes, String name) async {
    final mime = sniffImageMime(bytes).split('/');
    final data = await _api.upload(
      '/count-palm-trees',
      files: {
        'file': MultipartFile.fromBytes(bytes, filename: name.isEmpty ? 'aerial.jpg' : name,
            contentType: DioMediaType(mime.first, mime.last)),
      },
      fields: {'user_id': ?_api.userId},
    );
    return data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};
  }
}
