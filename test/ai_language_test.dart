import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:geonutria_mobile/core/network/api_client.dart';
import 'package:geonutria_mobile/core/network/sse.dart';
import 'package:geonutria_mobile/core/storage/secure_session.dart';
import 'package:geonutria_mobile/features/crop_advisor/crop_advisor_cubit.dart';
import 'package:geonutria_mobile/features/yield_predict/yield_cubit.dart';

class RecordingApi extends ApiClient {
  RecordingApi() : super(SecureSession());
  final requests = <String, Map>{};

  @override
  int? get userId => 7;

  @override
  Stream<SseEvent> streamSse(String path, {Object? body, Map<String, dynamic>? query}) {
    requests[path] = body as Map;
    return Stream.value(const SseEvent.content('Clay'));
  }

  @override
  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query}) async {
    requests['$path (structured)'] = body as Map;
    return {'soil_type': 'Clay', 'confidence': 91};
  }
}

void main() {
  for (final lang in ['en', 'ar']) {
    test('Soil, crop and yield AI requests explicitly preserve $lang', () async {
      final api = RecordingApi();
      final cubit = CropAdvisorCubit(api);
      await cubit.classifySoil(Uint8List.fromList([1, 2]), lang: lang);
      expect(cubit.state.soilType, 'Clay');
      await cubit.recommend(
        inputs: const {'N': 10, 'P': 20, 'K': 30, 'temp': 25, 'hum': 50, 'ph': 7},
        context: const {'waterQuantity': 25.0},
        lang: lang,
      );
      expect(api.requests['/classify-soil']!['lang'], lang);
      expect(api.requests['/classify-soil']!['stream'], true);
      expect(api.requests['/classify-soil (structured)']!['stream'], false);
      final rec = api.requests['/recommend-crops']!;
      expect(rec['lang'], lang);
      expect(rec['user_id'], 7);
      expect(rec['rainfall'], 25);
      expect(rec['soil_type'], 'Clay');
      expect(rec['context'], {'waterQuantity': 25.0});
      await cubit.close();

      final yieldCubit = YieldCubit(api);
      await yieldCubit.predict(
        inputs: const {'N': 10, 'P': 20, 'K': 30, 'Temperature': 25.6, 'Humidity': 50, 'pH': 6.5},
        context: const {},
        lang: lang,
      );
      final y = api.requests['/predict-yield']!;
      expect(y['lang'], lang);
      expect(y['Crop'], 'rice');
      expect(y['Rainfall'], 1200);
      expect(y['Temperature'], 25);
      await yieldCubit.close();
    });
  }
}
