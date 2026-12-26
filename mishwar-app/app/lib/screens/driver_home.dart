import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../places.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account.dart';
import 'driver_photos.dart';

/// Prototype screen 8 and the driver's side of the trip (UC-07, UC-09, UC-11, UC-14).
class DriverHome extends StatefulWidget {
  const DriverHome({super.key, required this.session});
  final Session session;
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> with WidgetsBindingObserver {
  late final StreamSubscription<Json> _sub;
  late final Timer _poll;
  Timer? _gps;
  bool _online = false;
  bool _offline = false;
  bool _loading = true;
  String? _loadError;
  String? _gpsProblem;
  bool _sending = false;
  bool _checking = false;
  LatLng? _here;
  Offer? _offer;
  Ride? _ride;
  Json? _today;

  /// Positions recorded without a connection, sent when it returns (FR-69).
  final _buffer = <Json>[];

  Api get _api => widget.session.api;
  String get _status => '${(widget.session.me?['driver'] as Json?)?['verification_status']}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = widget.session.events.listen((m) {
      final event = '${m['event']}';
      if (event == 'ready' || event.startsWith('offer.')) _checkOffer();
      final type = (m['data'] as Json?)?['type'];
      if (type == 'application_approved' || type == 'application_rejected') {
        widget.session.refreshMe().catchError((_) {});
      }
      if (type == 'account_warning' && _status == 'pending' && mounted) {
        toast(context, '${(m['data'] as Json)['body']}'); // for example, a clearer photo is needed
      }
    });
    _poll = Timer.periodic(const Duration(seconds: 3), (t) {
      if (_online && _ride == null && (!widget.session.live || t.tick % 4 == 0)) _checkOffer();
    });
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub.cancel();
    _poll.cancel();
    _gps?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _online) {
      _checkOffer();
      _sendLocation();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final rides = [for (final j in await _api.get('/rides') as List) Ride(j as Json)];
      // A completed ride stays open until the driver says whether the cash was received.
      _ride = rides
          .where((r) => r.status.withDriver || (r.status == RideStatus.completed && !r.paid && !r.flagged))
          .firstOrNull;
      if (_status == 'approved' && _ride == null) {
        // After a restart the screen shows "not connected", so make that true on the server too.
        await _api.post('/driver/availability', {'online': false});
      }
      if (_status == 'approved') _today = await _api.get('/driver/today') as Json;
    } on ApiError catch (e) {
      _loadError = e.text;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (_ride != null) _startGps();
  }

  Future<void> _setOnline(bool on) async {
    try {
      Json body = {'online': on};
      if (on) {
        final here = await myLocation();
        _here = here;
        body = {...body, 'lat': here.latitude, 'lng': here.longitude};
      }
      await _api.post('/driver/availability', body);
      if (!mounted) return;
      setState(() {
        _online = on;
        if (!on) _offer = null;
        _gpsProblem = null;
      });
      on ? _startGps() : _gps?.cancel();
      if (on) await _checkOffer();
    } on LocationProblem catch (e) {
      if (mounted) toast(context, e.text);
    }
  }

  void _startGps() {
    _gps?.cancel();
    _gps = Timer.periodic(const Duration(seconds: 5), (_) => _sendLocation()); // FR-66
    _sendLocation();
  }

  Future<void> _sendLocation() async {
    if (_sending) return;
    _sending = true;
    try {
      final p = await myLocation();
      _here = p;
      _gpsProblem = null;
      _buffer.add({'lat': p.latitude, 'lng': p.longitude, 'recorded_at': DateTime.now().toUtc().toIso8601String()});
      if (_buffer.length > 700) _buffer.removeAt(0); // about one hour
    } on LocationProblem catch (e) {
      _gpsProblem = e.text;
    }
    try {
      while (_buffer.isNotEmpty) {
        await _api.post('/driver/location', _buffer.first);
        _buffer.removeAt(0);
      }
      _offline = false;
    } on ApiError catch (e) {
      _offline = e.offline;
      if (!e.offline) _buffer.clear();
    }
    _sending = false;
    if (mounted) setState(() {});
  }

  Future<void> _checkOffer() async {
    if (!_online || _ride != null || _checking) return;
    _checking = true;
    try {
      final j = await _api.get('/driver/offer');
      _offline = false;
      if (mounted && _online && _ride == null) setState(() => _offer = j == null ? null : Offer(j as Json));
    } on ApiError catch (e) {
      if (mounted) setState(() => _offline = e.offline);
    }
    _checking = false;
  }

  Future<void> _answer(bool accept) async {
    final offer = _offer!;
    try {
      final j = await _api.post('/offers/${offer.id}/${accept ? 'accept' : 'reject'}');
      if (!mounted) return;
      setState(() {
        _offer = null;
        if (accept) _ride = Ride(j as Json);
      });
    } on ApiError catch (e) {
      if (e.code == 'OFFER_EXPIRED' && mounted) setState(() => _offer = null);
      rethrow;
    }
  }

  Future<void> _rideDone() async {
    setState(() {
      _ride = null;
      _online = true; // the backend keeps the driver online after a ride
    });
    try {
      final t = await _api.get('/driver/today') as Json;
      if (mounted) setState(() => _today = t);
    } on ApiError {
      // The totals are refreshed next time.
    }
    await _checkOffer();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _loadError != null) return SplashScreen(error: _loadError, retry: _load);
    final ride = _ride;
    if (ride != null) {
      return DriverRide(key: ValueKey(ride.id), session: widget.session, ride: ride, here: _here, onDone: _rideDone);
    }
    if (_status != 'approved') return _waiting();
    final offer = _offer;
    return Scaffold(
      drawer: AccountMenu(session: widget.session),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                offer == null
                    ? MishwarMap(key: ValueKey('idle${_here != null}'), center: _here, car: _here)
                    : MishwarMap(
                        key: ValueKey('offer${offer.id}'),
                        pickup: offer.pickup.point,
                        dropoff: offer.dropoff.point,
                        car: _here,
                      ),
                SafeArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_offline) const OfflineBar(),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Builder(
                              builder: (context) => Material(
                                color: Colors.white,
                                shape: const CircleBorder(),
                                elevation: 3,
                                child: IconButton(
                                  tooltip: 'القائمة',
                                  icon: const Icon(Icons.menu),
                                  onPressed: () => Scaffold.of(context).openDrawer(),
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                              decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(30)),
                              child: Row(
                                spacing: 8,
                                children: [
                                  Icon(Icons.circle, size: 11, color: _online ? const Color(0xFF6FE39A) : C.muted),
                                  Text(
                                    _online ? 'متصل، متاح للطلبات' : 'غير متصل',
                                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          offer == null ? _idle() : _offerSheet(offer),
        ],
      ),
    );
  }

  Widget _waiting() {
    final rejected = _status == 'rejected';
    final driver = widget.session.me?['driver'] as Json?;
    final missing = !rejected && (driver?['missing_photos'] as List? ?? const []).isNotEmpty;
    final (icon, title, text) = rejected
        ? (Icons.assignment_late_outlined, 'لم يُقبل طلبك', 'السبب: ${driver?['rejection_reason'] ?? 'غير مذكور'}')
        : missing
        ? (Icons.add_a_photo_outlined, 'أضف صورك لإكمال الطلب', 'لا يوافق المشرف على الطلب قبل وصول كل الصور.')
        : (
            Icons.hourglass_top_rounded,
            'طلبك قيد المراجعة',
            'يراجع المشرف بياناتك وسيارتك. يصلك إشعار هنا عند صدور القرار.',
          );
    return Scaffold(
      drawer: AccountMenu(session: widget.session),
      appBar: AppBar(title: const Text('طلب الانضمام')),
      body: LayoutBuilder(
        builder: (context, box) => SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - 44),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Icon(icon, size: 60, color: C.olive),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
                ),
                Text(
                  text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: C.muted, fontSize: 16, height: 1.6),
                ),
                if (!rejected) ...[
                  DriverPhotos(session: widget.session),
                  const Text(
                    'صورتك الشخصية ورقم هاتفك يراهما الراكب أثناء رحلته معك فقط، ورخصتك يراها المشرف وحده. إذا رُفض الطلب تُحذف الصور بعد 30 يوماً.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: C.muted, fontSize: 14.5, height: 1.6),
                  ),
                  if (!missing)
                    ActionButton(label: 'تحديث الحالة', kind: Kind.outline, onPressed: widget.session.refreshMe),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _idle() => Sheet(
    children: [
      Heading(
        _online ? 'بانتظار الطلبات' : 'أنت غير متصل',
        sub: _online ? 'تصلك الطلبات القريبة بالدور. أبقِ التطبيق مفتوحاً.' : 'اتصل حتى تبدأ باستقبال الطلبات',
      ),
      if (_gpsProblem != null) Text(_gpsProblem!, style: const TextStyle(color: C.danger, height: 1.5)),
      if (_today != null) ...[
        Fact('رحلات اليوم', '${_today!['completed_rides']}'),
        Fact('مجموع الأجرة اليوم', money(_today!['total_fares'])),
      ],
      ActionButton(
        label: _online ? 'إيقاف الاتصال' : 'اتصل الآن',
        kind: _online ? Kind.outline : Kind.taxi,
        onPressed: () => _setOnline(!_online),
      ),
    ],
  );

  Widget _offerSheet(Offer o) => Sheet(
    key: ValueKey(o.id),
    children: [
      Row(
        children: [
          Expanded(
            child: Heading(
              o.json['pickup_distance_km'] == null
                  ? 'طلب رحلة جديد'
                  : 'راكب على بعد ${km(o.json['pickup_distance_km'])}',
              sub: 'طلب جديد',
            ),
          ),
          Countdown(until: o.expiresAt, onEnd: () => Timer(const Duration(milliseconds: 600), _checkOffer)),
        ],
      ),
      Person({'full_name': o.json['passenger_name'], 'avg_rating': o.json['passenger_rating']}, detail: 'الدفع نقداً'),
      RouteLines(o.pickup.label, o.dropoff.label),
      Fact('مسافة الرحلة', km(o.json['distance_km'])),
      Fact('السعر الثابت', money(o.json['locked_fare'])),
      Row(
        spacing: 10,
        children: [
          Expanded(
            child: SizedBox(
              height: 56,
              child: ActionButton(label: 'رفض', kind: Kind.danger, onPressed: () => _answer(false)),
            ),
          ),
          Expanded(
            flex: 2,
            child: ActionButton(label: 'قبول الطلب', onPressed: () => _answer(true)),
          ),
        ],
      ),
    ],
  );
}

class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.until, required this.onEnd});
  final DateTime until;
  final VoidCallback onEnd;
  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late final Timer _t = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
  late int _left = _calc();

  int _calc() => (widget.until.difference(DateTime.now()).inMilliseconds / 1000).ceil().clamp(0, 99);

  void _tick() {
    final n = _calc();
    if (n == _left) return;
    setState(() => _left = n);
    if (n == 0) {
      _t.cancel();
      widget.onEnd();
    }
  }

  @override
  void initState() {
    super.initState();
    _t.isActive;
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'باقي $_left ثانية للرد',
    child: ExcludeSemantics(
      child: SizedBox.square(
        dimension: 58,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: (_left / 20).clamp(0, 1),
              strokeWidth: 6,
              color: _left <= 5 ? C.danger : C.taxi,
              backgroundColor: C.stone,
            ),
            Center(
              child: Text('$_left', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
            ),
          ],
        ),
      ),
    ),
  );
}

class DriverRide extends StatefulWidget {
  const DriverRide({super.key, required this.session, required this.ride, required this.here, required this.onDone});
  final Session session;
  final Ride ride;
  final LatLng? here;
  final Future<void> Function() onDone;
  @override
  State<DriverRide> createState() => _DriverRideState();
}

class _DriverRideState extends State<DriverRide> {
  late final RideWatcher _w = RideWatcher(widget.session, widget.ride)..addListener(_changed);
  late final Timer _clock = Timer.periodic(const Duration(seconds: 5), (_) => mounted ? setState(() {}) : null);
  bool _left = false;

  @override
  void initState() {
    super.initState();
    _clock.isActive;
  }

  void _changed() {
    if (!mounted || _left) return;
    final r = _w.ride;
    if (r.status == RideStatus.cancelled) {
      _left = true;
      toast(context, r.json['cancelled_by'] == 'passenger' ? 'ألغى الراكب الرحلة.' : 'أُلغيت الرحلة.');
      widget.onDone();
      return;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _clock.cancel();
    _w
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  Future<void> _step(String path, LatLng target, double metres, String question) async {
    final here = widget.here;
    if (here != null && const Distance().as(LengthUnit.Meter, here, target) > metres) {
      if (!await _ask(question)) return;
    }
    _w.use(await widget.session.api.post('/rides/${_w.ride.id}/$path'));
  }

  Future<bool> _ask(String question) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(question, style: const TextStyle(fontSize: 16.5, height: 1.6)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('نعم، متأكد')),
          ],
        ),
      ) ??
      false;

  Future<void> _drop({required bool noShow}) async {
    final ok = await _ask(
      noShow ? 'تسجيل أن الراكب لم يحضر، وإنهاء الرحلة؟' : 'الاعتذار عن الرحلة؟ نبحث للراكب عن سائق آخر.',
    );
    if (!ok) return;
    await widget.session.api.post('/rides/${_w.ride.id}/cancel', {'no_show': noShow});
    _left = true;
    await widget.onDone();
  }

  Future<void> _pay(bool received) async {
    if (!received && !await _ask('تسجيل أن الراكب لم يدفع؟ يراجع المشرف الرحلة.')) return;
    await widget.session.api.post('/rides/${_w.ride.id}/payment/${received ? 'confirm' : 'flag'}');
    _left = true;
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RateScreen(session: widget.session, ride: _w.ride),
      ),
    );
    await widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final r = _w.ride;
    if (r.status == RideStatus.completed) return _cash(r);
    final toPickup = r.status == RideStatus.accepted;
    final target = toPickup ? r.pickup : r.dropoff;
    final route = _w.route;
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                MishwarMap(
                  pickup: r.pickup.point,
                  dropoff: r.dropoff.point,
                  car: widget.here,
                  route: parseRoute(route?['geometry']),
                ),
                if (_w.offline) const SafeArea(child: OfflineBar()),
              ],
            ),
          ),
          Sheet(
            children: [
              Heading(
                switch (r.status) {
                  RideStatus.accepted => 'توجّه إلى الراكب',
                  RideStatus.arrived => 'بانتظار الراكب',
                  _ => 'توجّه إلى الوجهة',
                },
                sub: route == null || r.status == RideStatus.arrived
                    ? target.label
                    : '${target.label}، ${km(route['distance_km'])}، ${minutes(route['duration_min'])}',
              ),
              Person(r.passenger),
              Fact('السعر الثابت، نقداً', r.fare),
              if (r.status != RideStatus.arrived)
                ActionButton(
                  label: 'فتح الملاحة في تطبيق الخرائط',
                  kind: Kind.outline,
                  onPressed: () async {
                    final p = target.point;
                    final ok = await launchUrl(
                      Uri.parse('geo:${p.latitude},${p.longitude}?q=${p.latitude},${p.longitude}'),
                    ).catchError((_) => false);
                    if (!ok && context.mounted) toast(context, 'لم نجد تطبيق خرائط على هذا الجهاز.');
                  },
                ),
              switch (r.status) {
                RideStatus.accepted => ActionButton(
                  label: 'وصلت إلى الراكب',
                  onPressed: () => _step('arrived', r.pickup.point, 200, 'أنت بعيد عن نقطة الانطلاق. هل وصلت فعلاً؟'),
                ),
                RideStatus.arrived => ActionButton(
                  label: 'بدء الرحلة',
                  onPressed: () async => _w.use(await widget.session.api.post('/rides/${r.id}/start')),
                ),
                RideStatus.inProgress => ActionButton(
                  label: 'إنهاء الرحلة',
                  onPressed: () =>
                      _step('complete', r.dropoff.point, 300, 'أنت بعيد عن الوجهة. هل انتهت الرحلة فعلاً؟'),
                ),
                _ => const Center(child: CircularProgressIndicator()),
              },
              if (r.status == RideStatus.accepted)
                ActionButton(label: 'الاعتذار عن الرحلة', kind: Kind.danger, onPressed: () => _drop(noShow: false)),
              if (r.status == RideStatus.arrived && r.arrivedAt != null) _noShow(r),
            ],
          ),
        ],
      ),
    );
  }

  Widget _noShow(Ride r) {
    final left = const Duration(minutes: 5) - DateTime.now().difference(r.arrivedAt!);
    return ActionButton(
      label: left.isNegative ? 'الراكب لم يحضر' : 'الراكب لم يحضر (بعد ${minutes(left.inSeconds / 60)})',
      kind: Kind.danger,
      onPressed: left.isNegative ? () => _drop(noShow: true) : null,
    );
  }

  Widget _cash(Ride r) => Scaffold(
    backgroundColor: C.stone,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 18,
          children: [
            const Text(
              'اطلب من الراكب نقداً',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, color: C.muted),
            ),
            Text(
              r.fare,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 50, fontWeight: FontWeight.w700, color: C.olive),
            ),
            ActionButton(label: 'استلمت المبلغ', onPressed: () => _pay(true)),
            ActionButton(label: 'الراكب لم يدفع', kind: Kind.danger, onPressed: () => _pay(false)),
          ],
        ),
      ),
    ),
  );
}
