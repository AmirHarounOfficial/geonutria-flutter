import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../../core/config/app_themes.dart';
import '../../../../core/localization/web_t.dart';
import '../../../../core/validation/validation_rules.dart';
import '../../bloc/water_cubit.dart';
import '../../data/water_models.dart';

/// "Select Location for Weather Data" modal: Google hybrid tiles, tap to set
/// the point, "Locate me", Lat/Lng inputs and "Confirm & Fetch Weather".
Future<void> showGpsMapDialog(BuildContext context) {
  final cubit = context.read<WaterCubit>();
  return showDialog<void>(
    context: context,
    builder: (_) => BlocProvider.value(value: cubit, child: const _GpsMapDialog()),
  );
}

/// Simple OK dialog standing in for the web `alert()`.
Future<void> showWaterAlert(BuildContext context, String message) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: Text(MaterialLocalizations.of(ctx).okButtonLabel))],
      ),
    );

class _GpsMapDialog extends StatefulWidget {
  const _GpsMapDialog();

  @override
  State<_GpsMapDialog> createState() => _GpsMapDialogState();
}

class _GpsMapDialogState extends State<_GpsMapDialog> {
  final _map = MapController();
  late final TextEditingController _lat;
  late final TextEditingController _lng;

  @override
  void initState() {
    super.initState();
    final s = context.read<WaterCubit>().state;
    _lat = TextEditingController(text: s.lat == null ? '' : jsNum(s.lat));
    _lng = TextEditingController(text: s.lng == null ? '' : jsNum(s.lng));
  }

  @override
  void dispose() {
    _lat.dispose();
    _lng.dispose();
    _map.dispose();
    super.dispose();
  }

  void _setPoint(double lat, double lng, {bool move = false}) {
    context.read<WaterCubit>().setCoords(lat, lng);
    _lat.text = jsNum(lat);
    _lng.text = jsNum(lng);
    if (move) _map.move(LatLng(lat, lng), _map.camera.zoom);
  }

  Future<void> _locate() async {
    final failed = context.l('Failed to get location.', 'فشل في الحصول على الموقع.');
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        throw Exception('denied');
      }
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      double r6(double v) => double.parse(v.toStringAsFixed(6));
      _setPoint(r6(pos.latitude), r6(pos.longitude), move: true);
    } catch (_) {
      if (mounted) await showWaterAlert(context, failed);
    }
  }

  Future<void> _confirm() async {
    final ok = await context.read<WaterCubit>().fetchWeather();
    if (ok && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final state = context.watch<WaterCubit>().state;
    final hasPoint = state.lat != null && state.lng != null;
    final center = LatLng(state.lat ?? 30.0444, state.lng ?? 31.2357);

    InputDecoration deco(String label) => InputDecoration(labelText: label, isDense: true, border: const OutlineInputBorder());

    return Dialog(
      insetPadding: const EdgeInsets.all(12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 12),
            child: Row(children: [
              Icon(Icons.place_outlined, color: p.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l('Select Location for Weather Data', 'تحديد الموقع لجلب بيانات الطقس'),
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: p.accent),
                ),
              ),
              IconButton(onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ]),
          ),
          Flexible(
            child: SizedBox(
              height: 340,
              child: Stack(children: [
                FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: center,
                    initialZoom: 13,
                    onTap: (_, point) => _setPoint(point.latitude, point.longitude),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate: 'https://{s}.google.com/vt/lyrs=s,h&x={x}&y={y}&z={z}',
                      subdomains: const ['mt0', 'mt1', 'mt2', 'mt3'],
                      userAgentPackageName: 'ai.geonutria.app',
                      maxZoom: 20,
                    ),
                    if (hasPoint)
                      MarkerLayer(markers: [
                        Marker(
                          point: LatLng(state.lat!, state.lng!),
                          width: 40,
                          height: 40,
                          alignment: Alignment.topCenter,
                          child: Icon(Icons.location_on, color: scheme.error, size: 40),
                        ),
                      ]),
                  ],
                ),
                PositionedDirectional(
                  top: 12,
                  end: 12,
                  child: Tooltip(
                    message: context.l('Locate me', 'تحديد موقعي'),
                    child: Material(
                      color: scheme.surface.withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(12),
                      child: IconButton(onPressed: _locate, icon: Icon(Icons.navigation_outlined, color: p.accent)),
                    ),
                  ),
                ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: _lat,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: deco(context.l('Latitude', 'خط العرض (Latitude)')),
                    onChanged: (v) => context.read<WaterCubit>().setCoords(parseNum(v), state.lng),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _lng,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: deco(context.l('Longitude', 'خط الطول (Longitude)')),
                    onChanged: (v) => context.read<WaterCubit>().setCoords(state.lat, parseNum(v)),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: p.accent, padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: state.weatherLoading ? null : _confirm,
                  icon: state.weatherLoading
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.cloud_outlined),
                  label: Text(context.l('Confirm & Fetch Weather', 'تأكيد وجلب الطقس'),
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}
