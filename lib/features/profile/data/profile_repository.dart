import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/utils/image_guards.dart';
import 'profile_models.dart';

/// Image types the web file inputs accept (`image/png,image/jpeg,image/webp,image/gif`).
const acceptedImageMimes = {'image/png', 'image/jpeg', 'image/webp', 'image/gif'};

/// A picked image ready for a multipart upload.
class UploadImage {
  const UploadImage(this.bytes, this.filename, this.mime);
  final Uint8List bytes;
  final String filename;
  final String mime;

  /// Null when the bytes are not one of [acceptedImageMimes].
  static UploadImage? of(Uint8List bytes, String filename) {
    final mime = sniffImageMime(bytes, fallback: '');
    if (!acceptedImageMimes.contains(mime)) return null;
    return UploadImage(bytes, filename, mime);
  }

  MultipartFile toMultipart() {
    final parts = mime.split('/');
    return MultipartFile.fromBytes(
      bytes,
      filename: filename,
      contentType: DioMediaType(parts[0], parts[1]),
    );
  }
}

/// API calls of the web `ProfileView.js` (auth comes from the bearer token).
class ProfileRepository {
  ProfileRepository(this._api);

  final ApiClient _api;

  List<Map<String, dynamic>> _maps(dynamic data) => data is List
      ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
      : const [];

  // ── Profile ──────────────────────────────────────────────────────────────

  Future<UserProfile> getProfile() async {
    final data = await _api.get('/profile/');
    return UserProfile.fromJson(
      data is Map ? Map<String, dynamic>.from(data) : const {},
    );
  }

  /// `GET /profile/team` — errors become `[]`.
  Future<List<TeamMember>> getTeam() async {
    try {
      return _maps(await _api.get('/profile/team')).map(TeamMember.fromJson).toList();
    } catch (_) {
      return const [];
    }
  }

  /// `GET /context/me` → `default_farm_id`.
  Future<int?> getDefaultFarmId() async {
    final data = await _api.get('/context/me');
    final v = data is Map ? data['default_farm_id'] : null;
    return v is num ? v.toInt() : int.tryParse('${v ?? ''}');
  }

  /// `PUT /profile/update` → `res.profile` (or null).
  Future<UserProfile?> updateProfile(Map<String, dynamic> body) async {
    final res = await _api.put('/profile/update', body: body);
    final p = res is Map ? res['profile'] : null;
    return p is Map ? UserProfile.fromJson(Map<String, dynamic>.from(p)) : null;
  }

  /// `POST /profile/password` → the fresh `token`, if any.
  Future<String?> changePassword(Map<String, dynamic> body) async {
    final res = await _api.post('/profile/password', body: body);
    final token = res is Map ? res['token'] : null;
    return token is String && token.isNotEmpty ? token : null;
  }

  /// `POST /profile/picture` (field `file`) → `picture || picture_url`.
  Future<String?> uploadPicture(UploadImage image) async {
    final res = await _api.upload(
      '/profile/picture',
      files: {'file': image.toMultipart()},
    );
    if (res is! Map) return null;
    final p = res['picture'] ?? res['picture_url'];
    return p?.toString();
  }

  Future<void> deletePicture() => _api.delete('/profile/picture');

  Future<void> addTeamMember(String memberEmail, int? sharedCredits) =>
      _api.post('/profile/team/add', body: {
        'member_email': memberEmail,
        'shared_credits': sharedCredits,
      });

  Future<void> removeTeamMember(int memberId) =>
      _api.delete('/profile/team/remove/$memberId');

  // ── Assets ───────────────────────────────────────────────────────────────

  Future<List<Farm>> getFarms() async =>
      _maps(await _api.get('/assets/farms')).map(Farm.fromJson).toList();

  Future<List<Crop>> getCrops(int farmId) async => _maps(
    await _api.get('/assets/crops', query: {'farm_id': farmId}),
  ).map(Crop.fromJson).toList();

  Future<List<TreeItem>> getTrees(int cropId) async => _maps(
    await _api.get('/assets/trees', query: {'crop_id': cropId}),
  ).map(TreeItem.fromJson).toList();

  Future<List<AssetMedia>> getMedia(String entityType, int entityId) async => _maps(
    await _api.get('/assets/media', query: {
      'entity_type': entityType,
      'entity_id': entityId,
    }),
  ).map(AssetMedia.fromJson).toList();

  Future<void> createFarm(Map<String, dynamic> body) =>
      _api.post('/assets/farms', body: body);

  Future<void> createCrop(Map<String, dynamic> body) =>
      _api.post('/assets/crops', body: body);

  Future<void> createTree(Map<String, dynamic> body) =>
      _api.post('/assets/trees', body: body);

  /// `DELETE /assets/{farms|crops|trees}/{id}`.
  Future<void> deleteEntity(String type, int id) =>
      _api.delete('/assets/${type.toLowerCase()}s/$id');

  /// `POST /assets/upload-media` with `entity_type`, `entity_id` and repeated `files`.
  Future<void> uploadMedia(String entityType, int entityId, List<UploadImage> files) =>
      _api.uploadMany(
        '/assets/upload-media',
        files: [for (final f in files) MapEntry('files', f.toMultipart())],
        fields: {'entity_type': entityType, 'entity_id': entityId},
      );

  /// `PUT /context/farm/{id} {context}` → `res.context`.
  Future<Map<String, dynamic>> saveFarmContext(
    int farmId,
    Map<String, dynamic> context,
  ) async {
    final res = await _api.put('/context/farm/$farmId', body: {'context': context});
    final c = res is Map ? res['context'] : null;
    return c is Map ? Map<String, dynamic>.from(c) : Map<String, dynamic>.from(context);
  }

  /// `PUT /context/prefs {default_farm_id}`.
  Future<void> setDefaultFarm(int farmId) =>
      _api.put('/context/prefs', body: {'default_farm_id': farmId});
}
