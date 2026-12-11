import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../data/iot_models.dart';

/// Port of web `components/ui/IoTMap.js`: Esri imagery, one pin per device
/// with coordinates (accent / leaf by index parity) and a permanent label,
/// camera fitted to the pins (padding 50, max zoom 18).
class IoTMap extends StatelessWidget {
  const IoTMap({super.key, required this.devices});

  final List<Device> devices;

  static const _esriUrl = 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final located = [
      for (var i = 0; i < devices.length; i++)
        if (devices[i].hasLocation) (i, devices[i]),
    ];

    if (located.isEmpty) {
      return Container(
        height: 300,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.location_on_outlined, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(
              context.wt('iot.noDeviceLocation'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      );
    }

    final points = [for (final (_, d) in located) LatLng(d.latitude!, d.longitude!)];
    final fitKey = points.map((e) => '${e.latitude},${e.longitude}').join('|');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.location_on_outlined, color: p.leaf),
            const SizedBox(width: 8),
            Expanded(
              child: Text(context.wt('iot.satelliteMatrix'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 380,
            child: FlutterMap(
              key: ValueKey(fitKey),
              options: MapOptions(
                initialCenter: points.first,
                initialZoom: 2,
                initialCameraFit: CameraFit.coordinates(
                  coordinates: points,
                  padding: const EdgeInsets.all(50),
                  maxZoom: 18,
                ),
              ),
              children: [
                TileLayer(urlTemplate: _esriUrl, userAgentPackageName: 'ai.geonutria.app', maxZoom: 19),
                MarkerLayer(
                  markers: [
                    for (final (i, d) in located)
                      Marker(
                        point: LatLng(d.latitude!, d.longitude!),
                        width: 160,
                        height: 72,
                        alignment: Alignment.topCenter,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: dark ? const Color(0xE60F172A) : Colors.white.withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                              ),
                              child: Text(
                                d.name.isNotEmpty ? d.name : 'Sensor Node ${d.id}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                  color: dark ? Colors.white : const Color(0xFF1B263B),
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Icon(
                              Icons.location_on,
                              size: 34,
                              color: i.isEven ? p.accent : p.leaf,
                              shadows: const [Shadow(color: Colors.black45, blurRadius: 4)],
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
