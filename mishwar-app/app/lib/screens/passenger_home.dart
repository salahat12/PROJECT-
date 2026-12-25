import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../places.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account.dart';
import 'passenger_ride.dart';

/// Prototype screens 2 and 3: choose the points, see the fixed fares, request the ride (UC-05).
class PassengerHome extends StatefulWidget {
  const PassengerHome({super.key, required this.session});
  final Session session;
  @override
  State<PassengerHome> createState() => _PassengerHomeState();
}

class _PassengerHomeState extends State<PassengerHome> {
  final _map = MapController();
  final _points = <Place?>[null, null];
  int _active = 0;
  LatLng _center = ramallah;
  Json? _quote;
  int? _type;
  Ride? _ride;
  bool _loading = true;
  String? _loadError;
  bool _locating = false;

  Api get _api => widget.session.api;

  @override
  void initState() {
    super.initState();
    _findActiveRide();
  }

  /// After a restart, go straight back to the ride in progress.
  Future<void> _findActiveRide() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final rides = [for (final j in await _api.get('/rides') as List) Ride(j as Json)];
      _ride = rides.where((r) => !r.status.closed).firstOrNull;
    } on ApiError catch (e) {
      _loadError = e.text;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (_ride == null && _loadError == null) unawaited(_locate(quiet: true));
  }

  Future<void> _locate({bool quiet = false}) async {
    setState(() => _locating = true);
    try {
      final here = await myLocation();
      if (!mounted) return;
      _center = here;
      _map.move(here, 16.5);
    } on LocationProblem catch (e) {
      if (mounted && !quiet) toast(context, e.text);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _choose(int i) {
    setState(() => _active = i);
    final p = _points[i];
    if (p != null) _map.move(p.point, 16.5);
  }

  Future<void> _confirmPin() async {
    final i = _active;
    final at = _center;
    final place = Place(at, await nameOf(at) ?? 'نقطة على الخريطة');
    if (!mounted) return;
    setState(() {
      _points[i] = place;
      if (i == 0 && _points[1] == null) _active = 1;
    });
    if (_points.every((p) => p != null)) await _getQuote();
  }

  Future<void> _search() async {
    final place = await Navigator.push(context, MaterialPageRoute<Place>(builder: (_) => const SearchScreen()));
    if (place == null || !mounted) return;
    setState(() {
      _points[_active] = place;
      _center = place.point;
      if (_active == 0 && _points[1] == null) _active = 1;
    });
    _map.move(place.point, 16.5);
    if (_points.every((p) => p != null)) {
      try {
        await _getQuote();
      } on ApiError catch (e) {
        if (mounted) toast(context, e.text);
      }
    }
  }

  Future<void> _getQuote() async {
    final q =
        await _api.post('/fares/quote', {'pickup': _points[0]!.toJson(), 'dropoff': _points[1]!.toJson()}) as Json;
    if (!mounted) return;
    setState(() {
      _quote = q;
      _type = (q['quotes'] as List).first['vehicle_type_id'] as int;
    });
  }

  Json get _selected => (_quote!['quotes'] as List).cast<Json>().firstWhere((q) => q['vehicle_type_id'] == _type);

  Future<void> _request([String? newFare]) async {
    try {
      final j = await _api.post('/rides', {
        'pickup': _points[0]!.toJson(),
        'dropoff': _points[1]!.toJson(),
        'vehicle_type_id': _type,
        'quoted_fare': newFare ?? _selected['fare'],
      });
      if (mounted) setState(() => _ride = Ride(j as Json));
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'ACTIVE_RIDE_EXISTS') return _findActiveRide();
      if (e.code != 'FARE_CHANGED') rethrow;
      // FR-38: no driver is contacted until the passenger accepts the new fare. Sending the fare
      // they saw (not a blanket "accept") means a second change is shown to them again.
      final fare = '${e.details!['new_fare']}';
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تغيّر السعر'),
          content: Text('السعر الجديد لهذه الرحلة ${money(fare)}. لن نتواصل مع أي سائق قبل موافقتك.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('أوافق على السعر')),
          ],
        ),
      );
      if (!mounted) return;
      if (ok ?? false) return _request(fare);
      await _getQuote();
    }
  }

  void _reset() => setState(() {
    _ride = null;
    _quote = null;
    _points[0] = _points[1] = null;
    _active = 0;
    unawaited(widget.session.refreshMe().catchError((_) {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate(quiet: true));
  });

  @override
  Widget build(BuildContext context) {
    final ride = _ride;
    if (ride != null) return PassengerRide(key: ValueKey(ride.id), session: widget.session, ride: ride, onDone: _reset);
    if (_loading || _loadError != null) return SplashScreen(error: _loadError, retry: _findActiveRide);
    return PopScope(
      canPop: _quote == null,
      onPopInvokedWithResult: (popped, _) => popped ? null : setState(() => _quote = null),
      child: _quote == null ? _choosing() : _fares(),
    );
  }

  Widget _round(IconData icon, String label, VoidCallback? onTap) => Material(
    color: Colors.white,
    shape: const CircleBorder(),
    elevation: 3,
    child: IconButton(
      tooltip: label,
      icon: Icon(icon),
      onPressed: onTap,
      constraints: const BoxConstraints.tightFor(width: 48, height: 48),
    ),
  );

  Widget _choosing() => Scaffold(
    drawer: AccountMenu(session: widget.session),
    body: Column(
      children: [
        Expanded(
          child: Stack(
            children: [
              MishwarMap(
                key: const ValueKey('choose'),
                controller: _map,
                pickup: _active == 0 ? null : _points[0]?.point,
                dropoff: _active == 1 ? null : _points[1]?.point,
                onMoved: (c, _) => _center = c,
              ),
              // The pin stays in the middle and the map moves under it.
              IgnorePointer(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 44),
                    child: Icon(Icons.location_on, size: 50, color: _active == 0 ? C.olive : C.ink),
                  ),
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Builder(
                        builder: (context) => _round(Icons.menu, 'القائمة', () => Scaffold.of(context).openDrawer()),
                      ),
                      const Spacer(),
                      _round(_locating ? Icons.more_horiz : Icons.my_location, 'موقعي', _locating ? null : _locate),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Sheet(
          children: [
            Heading(_active == 0 ? 'من أين ننطلق؟' : 'إلى أين؟', sub: 'حرّك الخريطة حتى يصير الدبوس على المكان'),
            RouteLines(
              _points[0]?.label ?? 'حدّد نقطة الانطلاق',
              _points[1]?.label ?? 'حدّد الوجهة',
              active: _active,
              onFrom: () => _choose(0),
              onTo: () => _choose(1),
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  flex: 2,
                  child: ActionButton(
                    label: _active == 0 ? 'تأكيد الانطلاق' : 'عرض الأسعار',
                    kind: Kind.olive,
                    onPressed: _confirmPin,
                  ),
                ),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: OutlinedButton(onPressed: _search, child: const Text('بحث')),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  Widget _fares() {
    final q = _quote!;
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                MishwarMap(
                  key: const ValueKey('quote'),
                  pickup: _points[0]!.point,
                  dropoff: _points[1]!.point,
                  route: parseRoute(q['geometry']),
                ),
                SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: _round(Icons.arrow_back, 'رجوع لتعديل النقاط', () => setState(() => _quote = null)),
                  ),
                ),
              ],
            ),
          ),
          Sheet(
            children: [
              Heading('اختر السيارة', sub: '${km(q['distance_km'])} على الطريق، ${minutes(q['duration_min'])} تقريباً'),
              for (final v in (q['quotes'] as List).cast<Json>()) _vehicle(v),
              const Row(
                children: [
                  Icon(Icons.payments_outlined, color: C.olive),
                  SizedBox(width: 10),
                  Text('الدفع نقداً للسائق', style: TextStyle(fontSize: 15.5)),
                ],
              ),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: C.stone, borderRadius: BorderRadius.circular(14)),
                child: const Text(
                  'السعر ثابت من لحظة إرسال الطلب. إذا تغيّرت الأسعار قبل الإرسال، نعرض لك السعر الجديد لتوافق عليه.',
                  style: TextStyle(fontSize: 14, height: 1.6),
                ),
              ),
              ActionButton(
                label: 'اطلب ${vehicleName('${_selected['name']}')}',
                trailing: money(_selected['fare']),
                onPressed: _request,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _vehicle(Json v) {
    final on = v['vehicle_type_id'] == _type;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _type = v['vehicle_type_id'] as int),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: on ? C.olive : C.line, width: on ? 2.5 : 1.5),
          ),
          child: Row(
            children: [
              Icon(
                Icons.directions_car_filled,
                size: 34,
                color: v['vehicle_type_id'] == 1 ? const Color(0xFFC79A00) : C.olive2,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  vehicleName('${v['name']}'),
                  style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
                ),
              ),
              Text(money(v['fare']), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      ),
    );
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _text = TextEditingController();
  List<Place>? _results;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_text.text.trim().length < 2 || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _results = await searchPlaces(_text.text.trim());
    } on SearchFailed {
      _error = 'البحث غير متاح الآن. يمكنك تحديد المكان بالدبوس على الخريطة.';
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('ابحث عن مكان')),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: TextField(
            controller: _text,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _go(),
            decoration: InputDecoration(
              labelText: 'اسم المكان أو الشارع',
              suffixIcon: IconButton(tooltip: 'بحث', icon: const Icon(Icons.search), onPressed: _go),
            ),
          ),
        ),
        if (_busy) const LinearProgressIndicator(),
        Expanded(
          child: _error != null || (_results?.isEmpty ?? false)
              ? Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                    _error ?? 'لم نجد هذا المكان في رام الله والبيرة. جرّب اسماً آخر، أو حدّده بالدبوس على الخريطة.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: C.muted, height: 1.6, fontSize: 16),
                  ),
                )
              : ListView(
                  children: [
                    for (final p in _results ?? const <Place>[])
                      ListTile(
                        leading: const Icon(Icons.place_outlined),
                        title: Text(p.label),
                        onTap: () => Navigator.pop(context, p),
                      ),
                  ],
                ),
        ),
      ],
    ),
  );
}
