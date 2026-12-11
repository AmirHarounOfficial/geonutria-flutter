import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config/app_themes.dart';
import '../../core/localization/web_t.dart';
import '../../core/network/api_client.dart';
import '../../core/widgets/data_uri_image.dart';
import '../ai_models/ai_helpers.dart';
import 'data/satellite_models.dart';
import 'satellite_ai_insight.dart';
import 'satellite_cubit.dart';

/// Web `views/SatelliteView.js`.
class SatelliteScreen extends StatelessWidget {
  const SatelliteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (ctx) => SatelliteCubit(ctx.read<ApiClient>()),
      child: const _SatelliteView(),
    );
  }
}

class _SatelliteView extends StatefulWidget {
  const _SatelliteView();
  @override
  State<_SatelliteView> createState() => _SatelliteViewState();
}

class _SatelliteViewState extends State<_SatelliteView> {
  static const _esri = 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}';

  final _map = MapController();
  final _resultsKey = GlobalKey();
  String _mode = 'indices'; // indices | count
  bool _isDrawing = false;
  double _lat = 30.0444;
  double _lon = 31.2357;
  double _radius = 1.0;
  int _compareValue = 3;
  String _compareUnit = 'months';
  DateTime _endDate = DateTime.now();
  final List<List<double>> _polygon = [];
  String _locationMsg = '';
  late final _latCtl = TextEditingController(text: '$_lat');
  late final _lonCtl = TextEditingController(text: '$_lon');
  late final _compareCtl = TextEditingController(text: '$_compareValue');

  @override
  void dispose() {
    _latCtl.dispose();
    _lonCtl.dispose();
    _compareCtl.dispose();
    super.dispose();
  }

  String _t(String key, String fallback) => wtOr(context, 'satellite.$key', fallback);

  double _round4(double v) => double.parse(v.toStringAsFixed(4));

  void _setPoint(double lat, double lon) {
    setState(() {
      _lat = lat;
      _lon = lon;
      _latCtl.text = '$lat';
      _lonCtl.text = '$lon';
      _polygon.clear();
    });
  }

  void _onMapTap(LatLng p) {
    if (_isDrawing) {
      if (_polygon.length < 5) {
        setState(() => _polygon.add([p.latitude, p.longitude]));
      } else {
        showWebAlert(context, context.l('Maximum 5 points allowed for this demo.', 'أقصى عدد نقاط للحدود 5 نقاط.'));
      }
    } else {
      _setPoint(_round4(p.latitude), _round4(p.longitude));
    }
  }

  Future<void> _myLocation() async {
    setState(() => _locationMsg = '');
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _locationMsg = _t('locationUnavailable', 'Could not determine your location. Try again or select manually.'));
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) setState(() => _locationMsg = _t('locationDenied', 'Location access was denied. Please enable it in browser settings.'));
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)),
      );
      if (!mounted) return;
      final lat = _round4(pos.latitude);
      final lon = _round4(pos.longitude);
      _setPoint(lat, lon);
      _map.move(LatLng(lat, lon), 14);
    } on TimeoutException {
      if (mounted) setState(() => _locationMsg = _t('locationTimeout', 'Location request timed out. Please try again.'));
    } on PermissionDeniedException {
      if (mounted) setState(() => _locationMsg = _t('locationDenied', 'Location access was denied. Please enable it in browser settings.'));
    } on LocationServiceDisabledException {
      if (mounted) setState(() => _locationMsg = _t('locationUnavailable', 'Could not determine your location. Try again or select manually.'));
    } on MissingPluginException {
      if (mounted) setState(() => _locationMsg = _t('locationUnsupported', 'Geolocation is not supported by your browser.'));
    } catch (_) {
      if (mounted) setState(() => _locationMsg = _t('locationTimeout', 'Location request timed out. Please try again.'));
    }
  }

  void _toggleDraw() {
    setState(() {
      if (!_isDrawing) _polygon.clear();
      _isDrawing = !_isDrawing;
    });
  }

  Future<void> _run() async {
    if (_isDrawing) {
      final msg = SatelliteCubit.validatePolygon(_polygon, isAr: context.isArabic);
      if (msg != null) {
        await showWebAlert(context, msg);
        return;
      }
    }
    final cubit = context.read<SatelliteCubit>();
    await cubit.analyze(
      {
        'lat': _lat,
        'lon': _lon,
        'radius_km': _radius,
        'compare_value': _compareValue,
        'compare_unit': _compareUnit,
        'polygon_coords': [for (final p in _polygon) [p[0], p[1]]],
      },
      _endDate,
      lang: context.isArabic ? 'ar' : 'en',
    );
    if (!mounted || cubit.state.result == null) return;
    Future.delayed(const Duration(milliseconds: 150), () {
      final ctx = _resultsKey.currentContext;
      if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 400));
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _endDate,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _endDate = d);
  }

  Future<void> _addAerial() async {
    final files = await ImagePicker().pickMultiImage();
    if (files.isEmpty || !mounted) return;
    final items = <AerialItem>[];
    for (final f in files) {
      items.add(AerialItem(bytes: await f.readAsBytes(), name: f.name));
    }
    if (mounted) context.read<SatelliteCubit>().addAerial(items);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<SatelliteCubit, SatelliteState>(
      listenWhen: (a, b) => a.alertSeq != b.alertSeq && b.alert != null,
      listener: (ctx, st) => showWebAlert(ctx, st.alert!),
      builder: (context, st) {
        final h = MediaQuery.of(context).size.height;
        return Stack(
          children: [
            ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                SizedBox(height: (h * 0.52).clamp(320, 600), child: _mapArea(context)),
                Padding(padding: const EdgeInsets.all(12), child: _panel(context, st)),
              ],
            ),
            if (st.loading) Positioned.fill(child: _loadingVeil(context)),
          ],
        );
      },
    );
  }

  Widget _mapArea(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final points = [for (final c in _polygon) LatLng(c[0], c[1])];
    return Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: const LatLng(29.5, 34.5),
            initialZoom: 6,
            onTap: (_, pt) => _onMapTap(pt),
          ),
          children: [
            TileLayer(urlTemplate: _esri, userAgentPackageName: 'ai.geonutria.app', maxZoom: 19),
            if (points.isNotEmpty)
              PolygonLayer(polygons: [
                Polygon(points: points, color: p.leaf.withValues(alpha: 0.4), borderColor: p.leaf, borderStrokeWidth: 4),
              ]),
            if (points.isNotEmpty)
              MarkerLayer(markers: [
                for (final pt in points)
                  Marker(
                    point: pt,
                    width: 12,
                    height: 12,
                    child: DecoratedBox(decoration: BoxDecoration(color: p.leaf, shape: BoxShape.circle)),
                  ),
              ]),
            if (points.isEmpty)
              MarkerLayer(markers: [
                Marker(
                  point: LatLng(_lat, _lon),
                  width: 40,
                  height: 40,
                  alignment: Alignment.topCenter,
                  child: const Icon(Icons.location_on, color: Color(0xFF2563EB), size: 40),
                ),
              ]),
          ],
        ),
        const Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: 112,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x80000000), Color(0x33000000), Color(0x00000000)],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 12,
          left: 12,
          right: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.public, color: p.leaf, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _t('title', 'Satellite Intelligence'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _modeButton(context, 'indices', _t('modeIndices', 'Soil & Crop Indices')),
                    _modeButton(context, 'count', _t('modeCount', 'Aerial Palm Counting')),
                  ],
                ),
              ),
              if (_mode == 'indices') ...[
                const SizedBox(height: 10),
                FilledButton(
                  onPressed: _toggleDraw,
                  style: FilledButton.styleFrom(
                    backgroundColor: _isDrawing ? p.leaf : scheme.surface.withValues(alpha: 0.9),
                    foregroundColor: _isDrawing ? Colors.white : scheme.onSurface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(
                    _isDrawing ? _t('finishDrawing', 'Finish drawing') : _t('drawPolygon', 'Draw farm boundary'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _modeButton(BuildContext context, String mode, String label) {
    final active = _mode == mode;
    final scheme = Theme.of(context).colorScheme;
    return Flexible(
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => setState(() => _mode = mode),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF1B263B) : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: active ? Colors.white : scheme.onSurfaceVariant,
              )),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, SatelliteState st) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: scheme.surfaceContainerHighest,
                child: Icon(Icons.satellite_alt, color: p.accent, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_t('paramsTitle', 'Analysis parameters'),
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                    Text(_t('paramsSub', 'Choose the area and the dates'),
                        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                  ],
                ),
              ),
            ]),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(16),
            child: _mode == 'indices' ? _indices(context, st) : _count(context, st),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
        child: Text(text.toUpperCase(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 0.8)),
      );

  Widget _indices(BuildContext context, SatelliteState st) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final dateStr =
        '${_endDate.year}-${_endDate.month.toString().padLeft(2, '0')}-${_endDate.day.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(children: [
            Expanded(
              child: Text(_t('targetArea', 'Target area').toUpperCase(),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: scheme.onSurfaceVariant)),
            ),
            TextButton.icon(
              onPressed: _myLocation,
              style: TextButton.styleFrom(foregroundColor: p.accent),
              icon: const Icon(Icons.place_outlined, size: 16),
              label: Text(_t('getLocation', 'My Location'), style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ]),
        ),
        if (_locationMsg.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              border: Border.all(color: const Color(0xFFFDE68A)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              const Icon(Icons.place_outlined, size: 14, color: Color(0xFFB45309)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_locationMsg,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Color(0xFFB45309))),
              ),
            ]),
          ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _label(_t('lat', 'Latitude')),
              TextField(
                controller: _latCtl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                onChanged: (v) => setState(() => _lat = double.tryParse(v) ?? 0),
              ),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _label(_t('lon', 'Longitude')),
              TextField(
                controller: _lonCtl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                onChanged: (v) => setState(() => _lon = double.tryParse(v) ?? 0),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(_t('timeline', 'Timeline settings').toUpperCase(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
              const Divider(),
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _label(_t('compareTitle', 'Compare Past')),
                    TextField(
                      controller: _compareCtl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      onChanged: (v) {
                        final n = int.tryParse(v);
                        if (n != null && n >= 1) _compareValue = n;
                      },
                    ),
                  ]),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _label(_t('timeUnit', 'Unit')),
                    DropdownButtonFormField<String>(
                      initialValue: _compareUnit,
                      isExpanded: true,
                      items: [
                        DropdownMenuItem(value: 'weeks', child: Text(_t('unitWeeks', 'Weeks'))),
                        DropdownMenuItem(value: 'months', child: Text(_t('unitMonths', 'Months'))),
                        DropdownMenuItem(value: 'years', child: Text(_t('unitYears', 'Years'))),
                      ],
                      onChanged: (v) => setState(() => _compareUnit = v ?? 'months'),
                    ),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              _label(_t('targetDate', 'Target Date (Searches past 3 months)')),
              OutlinedButton.icon(
                onPressed: _pickDate,
                icon: const Icon(Icons.calendar_today, size: 16),
                label: Align(alignment: AlignmentDirectional.centerStart, child: Text(dateStr)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(
            child: Text(_t('radius', 'Scan Radius').toUpperCase(),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: p.leaf.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(4)),
            child: Text('${_radius.toStringAsFixed(1)} ${_t('km', 'km')}',
                style: TextStyle(color: p.leaf, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
        ]),
        Slider(
          min: 1,
          max: 5,
          divisions: 40,
          value: _radius,
          activeColor: p.leaf,
          onChanged: _polygon.isNotEmpty ? null : (v) => setState(() => _radius = double.parse(v.toStringAsFixed(1))),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: st.loading ? null : _run,
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: st.loading
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.satellite_alt),
          label: Text(st.loading ? _t('loading', 'Processing...') : _t('run', 'Map & Predict Yield'),
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        if (st.result != null && !st.loading) _results(context, st.result!),
      ],
    );
  }

  Widget _results(BuildContext context, SatelliteResult r) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    String insight(String k) => WebT.has('satellite.$k') ? context.wt('satellite.$k') : k.replaceFirst('_', ' ');
    Widget badge(String text, Color bg, Color fg) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
          child: Text(text.toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: fg)),
        );
    Widget card(String title, IconData icon, Color iconColor, List<Widget> children) => Container(
          margin: const EdgeInsets.only(top: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icon, size: 18, color: iconColor),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold))),
            ]),
            const SizedBox(height: 12),
            ...children,
          ]),
        );
    final latest = _t('latestScan', 'Latest Scan');
    final historical = _t('historicalScan', 'Historical Baseline');
    String? avg(double? v) => (v == null || v == 0) ? '-' : v.toStringAsFixed(2);

    return Column(
      key: _resultsKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Padding(padding: EdgeInsets.only(top: 24), child: Divider()),
        if (r.areaKm2 != null && r.areaKm2 != 0)
          Container(
            margin: const EdgeInsets.only(top: 8, bottom: 16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: p.leaf.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.leaf.withValues(alpha: 0.2)),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_t('measuredArea', 'Measured area').toUpperCase(),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: p.leaf, letterSpacing: 1.2)),
                  const SizedBox(height: 4),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: r.areaKm2!.toStringAsFixed(2), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                    TextSpan(text: ' km²', style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
                  ])),
                ]),
              ),
              Icon(Icons.public, size: 44, color: p.leaf.withValues(alpha: 0.5)),
            ]),
          ),
        SatelliteAIInsight(results: r),
        if (r.hasRgb)
          card(_t('visual', 'Visual (RGB)'), Icons.public, p.leaf, [
            badge(latest, p.leaf.withValues(alpha: 0.1), p.leaf),
            const SizedBox(height: 6),
            _SatImage(src: r.rgbCurrentUrl, date: r.dateCurrent),
            if (r.rgbPastUrl != null) ...[
              const SizedBox(height: 16),
              badge(historical, p.accent.withValues(alpha: 0.1), p.accent),
              const SizedBox(height: 6),
              _SatImage(src: r.rgbPastUrl, date: r.datePast),
            ],
          ]),
        for (final idx in r.indices)
          card(
            '${idx.key.toUpperCase()}${WebT.has('satellite.${idx.key}') ? ' - ${context.wt('satellite.${idx.key}')}' : ''}',
            Icons.monitor_heart_outlined,
            p.accent,
            [
              Row(children: [
                badge(latest, p.leaf.withValues(alpha: 0.1), p.leaf),
                const Spacer(),
                if (idx.currentInsight.isNotEmpty && idx.currentInsight != 'no_data')
                  Flexible(child: badge(insight(idx.currentInsight), const Color(0xFF1B263B), Colors.white)),
              ]),
              const SizedBox(height: 6),
              _SatImage(src: idx.currentUrl, date: r.dateCurrent, avg: avg(idx.currentVal)),
              if (idx.pastUrl != null) ...[
                const SizedBox(height: 16),
                Row(children: [
                  badge(historical, p.accent.withValues(alpha: 0.1), p.accent),
                  const Spacer(),
                  if (idx.pastInsight.isNotEmpty && idx.pastInsight != 'no_data')
                    Flexible(child: badge(insight(idx.pastInsight), const Color(0xFF1B263B), Colors.white)),
                ]),
                const SizedBox(height: 6),
                _SatImage(src: idx.pastUrl, date: r.datePast, avg: avg(idx.pastVal)),
              ],
            ],
          ),
      ],
    );
  }

  Widget _count(BuildContext context, SatelliteState st) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final cubit = context.read<SatelliteCubit>();
    final pending = st.aerial.any((i) => i.status == 'pending');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: _addAerial,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            constraints: const BoxConstraints(minHeight: 200),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: p.leaf.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: p.leaf.withValues(alpha: 0.5), width: 2),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircleAvatar(radius: 30, backgroundColor: scheme.surface, child: Icon(Icons.upload, size: 28, color: p.leaf)),
                const SizedBox(height: 12),
                Text(_t('uploadAerial', 'Upload Aerial Photos'), style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text(_t('dropHint', 'Images added here are queued for counting.'),
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: pending ? cubit.runCount : null,
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: Text(_t('run', 'Run Object Detection'), style: const TextStyle(fontWeight: FontWeight.bold)),
        ),
        if (st.aerial.isNotEmpty)
          TextButton(onPressed: cubit.clearAerial, child: const Text('Clear Gallery')),
        if (st.aerial.isNotEmpty) const Divider(height: 32),
        for (final item in st.aerial)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  color: scheme.surface,
                  child: item.status == 'success'
                      ? Row(children: [
                          Icon(Icons.public, size: 16, color: p.leaf),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_t('palmsDetected', 'Palms Detected'),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          ),
                          Text('${item.count}', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: p.leaf)),
                        ])
                      : Text(
                          item.status == 'error' ? _t('analysisFailed', 'Analysis failed') : _t('waitingScan', 'Waiting / scanning'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: item.status == 'error' ? Colors.red : Colors.grey,
                            fontStyle: item.status == 'error' ? FontStyle.normal : FontStyle.italic,
                          ),
                        ),
                ),
                Container(
                  constraints: const BoxConstraints(minHeight: 160),
                  padding: const EdgeInsets.all(12),
                  color: p.leaf.withValues(alpha: 0.05),
                  alignment: Alignment.center,
                  child: item.annotatedImage != null
                      ? GestureDetector(
                          onTap: () => _openImage(context, item.annotatedImage!),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(height: 180, width: double.infinity, child: _anyImage(item.annotatedImage!, BoxFit.cover)),
                          ),
                        )
                      : item.status == 'error'
                          ? Text(_t('errorProcessing', 'Error while processing'),
                              style: const TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold))
                          : Opacity(
                              opacity: 0.5,
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                item.status == 'processing'
                                    ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                                    : const Icon(Icons.public, size: 24),
                                const SizedBox(height: 8),
                                Text(_t('processingImage', 'Processing image').toUpperCase(),
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1)),
                              ]),
                            ),
                ),
                Container(
                  padding: const EdgeInsets.all(12),
                  color: scheme.surface,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _label(_t('originalUpload', 'Original upload')),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Opacity(
                        opacity: 0.6,
                        child: Image.memory(Uint8List.fromList(item.bytes), height: 120, fit: BoxFit.cover),
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _loadingVeil(BuildContext context) {
    final p = context.palette;
    return Container(
      color: const Color(0xFF1B263B).withValues(alpha: 0.6),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.satellite_alt, size: 56, color: p.accent, shadows: [Shadow(color: p.accent, blurRadius: 20)]),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              _t('loading', 'Gathering Satellite Data...').toUpperCase(),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, letterSpacing: 2, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

Widget _anyImage(String src, BoxFit fit) => src.startsWith('data:')
    ? DataUriImage(dataUri: src, fit: fit)
    : Image.network(SatelliteResult.media(src), fit: fit, errorBuilder: (_, _, _) => const Icon(Icons.broken_image));

void _openImage(BuildContext context, String src) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: Stack(children: [
        InteractiveViewer(maxScale: 6, child: Center(child: _anyImage(src, BoxFit.contain))),
        PositionedDirectional(
          top: 4,
          end: 4,
          child: IconButton.filledTonal(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
        ),
      ]),
    ),
  );
}

/// Web `components/ui/SatelliteImage.js`.
class _SatImage extends StatelessWidget {
  const _SatImage({required this.src, this.date, this.avg});
  final String? src;
  final String? date;
  final String? avg;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final scheme = Theme.of(context).colorScheme;
    final url = src;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        height: 256,
        color: scheme.surfaceContainerHighest,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url != null)
              GestureDetector(
                onTap: () => _openImage(context, url),
                child: Image.network(
                  SatelliteResult.media(url),
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.none,
                  errorBuilder: (_, _, _) => const Icon(Icons.broken_image),
                ),
              ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: IgnorePointer(
                child: Row(children: [
                  if (date != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.calendar_today, size: 10),
                        const SizedBox(width: 4),
                        Text(date!, style: const TextStyle(fontSize: 11)),
                      ]),
                    ),
                  const Spacer(),
                  if (avg != null)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(color: p.leaf, borderRadius: BorderRadius.circular(4)),
                        child: Text('${wtOr(context, 'satellite.avg', 'Avg')}: $avg',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: Colors.white, fontFamily: 'monospace')),
                      ),
                    ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
