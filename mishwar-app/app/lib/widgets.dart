import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_map_maplibre/flutter_map_maplibre.dart' show MapLibreLayer;
import 'package:latlong2/latlong.dart';
import 'package:maplibre/maplibre.dart' show MapLibreNetwork, MapStyle;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'theme.dart';

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(text, style: const TextStyle(fontFamily: 'PlexArabic', fontSize: 15)),
    ),
  );

/// A button that runs an action once, shows progress, and shows the error if it fails.
class ActionButton extends StatefulWidget {
  const ActionButton({super.key, required this.label, required this.onPressed, this.kind = Kind.taxi, this.trailing});
  final String label;
  final String? trailing;
  final Future<void> Function()? onPressed;
  final Kind kind;
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

enum Kind { taxi, olive, outline, danger }

class _ActionButtonState extends State<ActionButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.text);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = _busy || widget.onPressed == null ? null : _run;
    final child = _busy
        ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
        : widget.trailing == null
        ? Text(widget.label)
        : Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: Text(widget.label)),
              Text(widget.trailing!),
            ],
          );
    return switch (widget.kind) {
      Kind.outline => OutlinedButton(onPressed: onPressed, child: child),
      Kind.danger => OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: C.danger),
        onPressed: onPressed,
        child: child,
      ),
      Kind.olive => FilledButton(onPressed: onPressed, child: child),
      Kind.taxi => FilledButton(
        style: FilledButton.styleFrom(backgroundColor: C.taxi, foregroundColor: C.ink),
        onPressed: onPressed,
        child: child,
      ),
    };
  }
}

/// White panel over the map, as in the prototype. Scrolls when the text is large.
class Sheet extends StatelessWidget {
  const Sheet({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .68),
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      boxShadow: [BoxShadow(color: Color(0x2215241C), blurRadius: 24, offset: Offset(0, -6))],
    ),
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: children,
        ),
      ),
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key, this.sub});
  final String text;
  final String? sub;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text(text, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.4)),
      ),
      if (sub != null) Text(sub!, style: const TextStyle(color: C.muted, fontSize: 15, height: 1.5)),
    ],
  );
}

/// Pickup (ring) and destination (yellow square) joined by a dotted line.
class RouteLines extends StatelessWidget {
  const RouteLines(this.from, this.to, {super.key, this.onFrom, this.onTo, this.active});
  final String from;
  final String to;
  final VoidCallback? onFrom;
  final VoidCallback? onTo;
  final int? active;

  Widget _row(String caption, String text, Widget dot, VoidCallback? tap, bool on) => InkWell(
    onTap: tap,
    borderRadius: BorderRadius.circular(12),
    child: Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: on ? C.stone : null, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          dot,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(caption, style: const TextStyle(fontSize: 12.5, color: C.muted, height: 1.3)),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _row('من', from, const PickupDot(), onFrom, active == 0),
      _row('إلى', to, const DropoffDot(), onTo, active == 1),
    ],
  );
}

class PickupDot extends StatelessWidget {
  const PickupDot({super.key, this.size = 16});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Colors.white,
      shape: BoxShape.circle,
      border: Border.all(color: C.olive, width: size * .28),
    ),
  );
}

class DropoffDot extends StatelessWidget {
  const DropoffDot({super.key, this.size = 16});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: C.taxi,
      borderRadius: BorderRadius.circular(size * .22),
      border: Border.all(color: C.ink, width: 2),
    ),
  );
}

/// A photo over the page, with zoom.
Future<void> showPhoto(BuildContext context, Uint8List bytes, String label) => showDialog<void>(
  context: context,
  builder: (context) => Dialog(
    insetPadding: const EdgeInsets.all(24),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        InteractiveViewer(maxScale: 6, child: Image.memory(bytes, semanticLabel: label)),
        PositionedDirectional(
          top: 10,
          end: 10,
          child: IconButton.filled(
            tooltip: 'إغلاق الصورة',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ),
      ],
    ),
  ),
);

class Person extends StatelessWidget {
  const Person(this.person, {super.key, this.detail, this.end, this.photo});
  final Json person;
  final String? detail;
  final Widget? end;
  final Uint8List? photo;
  @override
  Widget build(BuildContext context) {
    final photo = this.photo;
    final rating = person['avg_rating'];
    return Row(
      children: [
        if (photo == null)
          const CircleAvatar(
            radius: 26,
            backgroundColor: Color(0xFFC9D6C6),
            child: Icon(Icons.person, color: C.olive2, size: 30),
          )
        else
          Semantics(
            button: true,
            label: 'تكبير صورة ${person['full_name']}',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () => showPhoto(context, photo, 'صورة ${person['full_name']}'),
              child: CircleAvatar(radius: 32, backgroundImage: MemoryImage(photo)),
            ),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${person['full_name']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              Text.rich(
                TextSpan(
                  children: [
                    const WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(Icons.star_rounded, color: Color(0xFFC79A00), size: 17),
                    ),
                    TextSpan(text: rating == null ? ' جديد' : ' $rating'),
                    if (detail != null) TextSpan(text: '، $detail'),
                  ],
                ),
                style: const TextStyle(color: C.muted, fontSize: 14.5),
              ),
            ],
          ),
        ),
        ?end,
      ],
    );
  }
}

class Plate extends StatelessWidget {
  const Plate(this.number, {super.key});
  final String number;
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'رقم اللوحة $number',
    child: ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: C.ink, width: 2),
        ),
        child: Text(
          number,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
    ),
  );
}

class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: C.muted, fontSize: 15)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
          ),
        ),
      ],
    ),
  );
}

class OfflineBar extends StatelessWidget {
  const OfflineBar({super.key});
  @override
  Widget build(BuildContext context) => Container(
    color: C.danger,
    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
    child: const Text(
      'انقطع الاتصال. نحاول من جديد…',
      textAlign: TextAlign.center,
      style: TextStyle(color: Colors.white, fontSize: 14.5),
    ),
  );
}

/// Loads data for a screen, with a retry when it fails.
class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  late Future<T> _future = widget.load();
  void _reload() => setState(() {
    _future = widget.load();
  });
  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, s) {
      if (s.hasError && s.connectionState == ConnectionState.done) {
        final e = s.error;
        return Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [
                Text(e is ApiError ? e.text : 'حدث خطأ غير متوقع.', textAlign: TextAlign.center),
                OutlinedButton(onPressed: _reload, child: const Text('حاول مرة أخرى')),
              ],
            ),
          ),
        );
      }
      if (!s.hasData) return const Center(child: CircularProgressIndicator());
      return widget.builder(context, s.data as T, _reload);
    },
  );
}

const ramallah = LatLng(31.9038, 35.2034);

/// The map is drawn from OpenFreeMap vector tiles (OpenStreetMap data, no key) with the style in
/// assets/map/mishwar.json, made by tool/map_style.py. OpenFreeMap gives no uptime guarantee, so a build can
/// switch to any image tile server with --dart-define=TILE_URL=https://.../{z}/{x}/{y}.png.
const _tiles = String.fromEnvironment('TILE_URL');

String? _style;

/// Called once, before the first map. The map server asks every app to name itself. The style is read here
/// because the map package fails when a map is closed while it is still reading the style from the assets.
Future<void> prepareMaps() async {
  MapLibreNetwork.userAgent = 'Mishwar/1.0 (ps.mishwar.mishwar; graduation project)';
  _style = await rootBundle.loadString('assets/map/mishwar.json');
}

class MishwarMap extends StatefulWidget {
  const MishwarMap({
    super.key,
    this.controller,
    this.center,
    this.pickup,
    this.dropoff,
    this.car,
    this.route = const [],
    this.bottomInset = 0,
    this.onMoved,
    this.dotted = false,
  });
  final MapController? controller;
  final LatLng? center;
  final LatLng? pickup;
  final LatLng? dropoff;
  final LatLng? car;
  final List<LatLng> route;
  final double bottomInset;
  final bool dotted;
  final void Function(LatLng center, bool byHand)? onMoved;
  @override
  State<MishwarMap> createState() => _MishwarMapState();
}

class _MishwarMapState extends State<MishwarMap> {
  late final MapController _map = widget.controller ?? MapController();
  bool _ready = false;

  void _fit() {
    if (!_ready || widget.onMoved != null) return;
    final points = [?widget.pickup, ?widget.dropoff, ?widget.car, ...widget.route];
    if (points.toSet().length < 2) return;
    _map.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        maxZoom: 17,
        padding: EdgeInsets.fromLTRB(48, 90, 48, 48 + widget.bottomInset),
      ),
    );
  }

  @override
  void didUpdateWidget(MishwarMap old) {
    super.didUpdateWidget(old);
    if (old.route.length != widget.route.length ||
        old.pickup != widget.pickup ||
        old.dropoff != widget.dropoff ||
        (old.car == null) != (widget.car == null)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _fit() : null);
    }
  }

  Marker _marker(LatLng p, Widget child, [double size = 26]) =>
      Marker(point: p, width: size, height: size, child: child);

  @override
  Widget build(BuildContext context) => FlutterMap(
    mapController: _map,
    options: MapOptions(
      initialCenter: widget.center ?? widget.pickup ?? ramallah,
      initialZoom: 15,
      minZoom: 11,
      maxZoom: 19,
      backgroundColor: C.stone,
      interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      onMapReady: () {
        _ready = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _fit() : null);
      },
      onPositionChanged: widget.onMoved == null ? null : (c, byHand) => widget.onMoved!(c.center, byHand),
    ),
    children: [
      if (_tiles == '')
        MapLibreLayer(
          style: _style == null ? const MapStyle.asset('assets/map/mishwar.json') : MapStyle.json(_style!),
          loadColor: C.stone,
          textLanguage: const Locale('ar'),
        )
      else
        TileLayer(urlTemplate: _tiles, userAgentPackageName: 'ps.mishwar.mishwar'),
      if (widget.route.isNotEmpty)
        PolylineLayer(
          polylines: [
            Polyline(
              points: widget.route,
              color: C.olive,
              strokeWidth: 5.5,
              borderColor: Colors.white,
              borderStrokeWidth: 2,
              pattern: widget.dotted ? const StrokePattern.dotted(spacingFactor: 1.8) : const StrokePattern.solid(),
            ),
          ],
        ),
      MarkerLayer(
        markers: [
          if (widget.pickup != null) _marker(widget.pickup!, const PickupDot(size: 24)),
          if (widget.dropoff != null) _marker(widget.dropoff!, const DropoffDot(size: 24)),
          if (widget.car != null)
            _marker(
              widget.car!,
              const DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x4415241C), blurRadius: 8)],
                ),
                child: Icon(Icons.local_taxi, color: C.ink, size: 24),
              ),
              42,
            ),
        ],
      ),
      Align(
        alignment: AlignmentDirectional.topStart,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: DecoratedBox(
              decoration: const BoxDecoration(color: Color(0xCCFFFFFF)),
              child: const Text(
                _tiles == '' ? ' OpenFreeMap © OpenMapTiles © OpenStreetMap ' : ' © OpenStreetMap contributors ',
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 10.5, color: C.muted),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
