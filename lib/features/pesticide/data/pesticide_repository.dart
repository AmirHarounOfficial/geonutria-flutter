import '../../../core/network/api_client.dart';
import '../../../core/network/sse.dart';
import 'pesticide_models.dart';

/// The `/v1/pesticide-*` endpoints used by the web `PesticideRecommenderView`.
/// Streams go through [ApiClient.streamSse] (web `readSSE`).
class PesticideRepository {
  PesticideRepository(this._api);

  final ApiClient _api;

  Future<PesticideMaterials> materials() async =>
      PesticideMaterials.fromJson(await _api.get('/v1/pesticide-materials'));

  /// "AI Pick Type + Material": `{user_case, context, lang}`.
  Stream<SseEvent> suggest(Map<String, dynamic> body) => _api.streamSse('/v1/pesticide-suggest', body: body);

  /// "Start Consultation".
  Stream<SseEvent> recommend(Map<String, dynamic> body) => _api.streamSse('/v1/pesticide-recommend', body: body);

  /// Follow-up turn: `{conversation_history, lang}`.
  Stream<SseEvent> followup(Map<String, dynamic> body) => _api.streamSse('/v1/pesticide-followup', body: body);
}
