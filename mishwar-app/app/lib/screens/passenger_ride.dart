import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api.dart';
import '../models.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account.dart';

/// Prototype screens 4, 5 and 6: searching, driver on the way, trip completed.
class PassengerRide extends StatefulWidget {
  const PassengerRide({super.key, required this.session, required this.ride, required this.onDone});
  final Session session;
  final Ride ride;
  final VoidCallback onDone;
  @override
  State<PassengerRide> createState() => _PassengerRideState();
}

class _PassengerRideState extends State<PassengerRide> {
  late final RideWatcher _w = RideWatcher(widget.session, widget.ride)..addListener(_changed);
  late RideStatus _last = widget.ride.status;

  /// FR-52: the driver's face, read once for each driver of this ride.
  Uint8List? _face;
  int? _faceOf;

  @override
  void initState() {
    super.initState();
    _loadFace();
  }

  Future<void> _loadFace() async {
    final r = _w.ride;
    final id = r.status.withDriver ? r.driver!['user_id'] as int : null;
    if (id == _faceOf) return;
    _faceOf = id;
    _face = null;
    if (id == null) return;
    try {
      final bytes = await widget.session.api.getBytes('/rides/${r.id}/driver/photo');
      if (mounted && _faceOf == id) setState(() => _face = bytes);
    } on ApiError catch (e) {
      if (e.offline && _faceOf == id) _faceOf = null; // tried again with the next ride update
    }
  }

  void _changed() {
    _loadFace();
    final now = _w.ride.status;
    if (_last == RideStatus.accepted && now.searchingNow) {
      toast(context, 'اعتذر السائق. نبحث لك عن سائق آخر بنفس السعر.');
    }
    _last = now;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _w
      ..removeListener(_changed)
      ..dispose();
    super.dispose();
  }

  /// FR-116: the phone's own dialler; the passenger presses call there.
  Future<void> _call(String phone) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri(scheme: 'tel', path: phone));
    } on PlatformException {
      // Shown below: a tablet may have no dialler.
    }
    if (!ok && mounted) toast(context, 'لم نتمكن من فتح الاتصال. رقم السائق ${ltr(phone)}');
  }

  Future<void> _cancel() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء الطلب؟'),
        content: const Text('لا توجد رسوم على الإلغاء.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('لا، أبقِ الطلب')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('نعم، ألغِ الطلب', style: TextStyle(color: C.danger)),
          ),
        ],
      ),
    );
    if (sure ?? false) _w.use(await widget.session.api.post('/rides/${_w.ride.id}/cancel', <String, dynamic>{}));
  }

  @override
  Widget build(BuildContext context) {
    final r = _w.ride;
    if (r.status == RideStatus.completed) return _completed(r);
    if (r.status.closed) return _ended(r);
    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                MishwarMap(
                  pickup: r.pickup.point,
                  dropoff: r.dropoff.point,
                  car: _w.driverAt?.point,
                  route: parseRoute(_w.route?['geometry']),
                  dotted: r.status == RideStatus.accepted,
                ),
                if (_w.offline) const SafeArea(child: OfflineBar()),
                if (r.status.withDriver && !_w.offline)
                  SafeArea(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Container(
                        margin: const EdgeInsets.all(18),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        decoration: BoxDecoration(color: C.ink, borderRadius: BorderRadius.circular(30)),
                        child: Text(
                          _headline(r),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15.5),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Sheet(children: r.status.withDriver ? _withDriver(r) : _searching(r)),
        ],
      ),
    );
  }

  String _headline(Ride r) => switch (r.status) {
    RideStatus.accepted when _w.route != null => 'السائق يصل خلال ${minutes(_w.route!['duration_min'])}',
    RideStatus.accepted => 'السائق في الطريق إليك',
    RideStatus.arrived => 'السائق بانتظارك',
    _ => 'رحلتك جارية',
  };

  List<Widget> _searching(Ride r) => [
    const Row(
      children: [
        SizedBox.square(dimension: 40, child: CircularProgressIndicator(strokeWidth: 5, backgroundColor: C.stone)),
        SizedBox(width: 16),
        Expanded(child: Heading('نبحث لك عن سائق', sub: 'نعرض طلبك على السائقين القريبين بالدور، واحداً بعد الآخر')),
      ],
    ),
    RouteLines(r.pickup.label, r.dropoff.label),
    Fact('السعر الثابت، نقداً', r.fare),
    ActionButton(label: 'إلغاء الطلب', kind: Kind.danger, onPressed: _cancel),
    const Text(
      'إذا لم يقبل أي سائق، نخبرك بذلك ويمكنك الطلب مرة أخرى.',
      textAlign: TextAlign.center,
      style: TextStyle(color: C.muted, fontSize: 14),
    ),
  ];

  List<Widget> _withDriver(Ride r) {
    final d = r.driver!;
    return [
      _Steps(r.status),
      Person(d, photo: _face, detail: [d['make_model'], ?d['color']].join('، '), end: Plate('${d['plate_number']}')),
      if (d['phone'] != null)
        ActionButton(label: 'اتصل بالسائق', kind: Kind.outline, onPressed: () => _call('${d['phone']}')),
      RouteLines(r.pickup.label, r.dropoff.label),
      Fact('السعر الثابت، نقداً', r.fare),
      if (r.status != RideStatus.inProgress) ActionButton(label: 'إلغاء الرحلة', kind: Kind.danger, onPressed: _cancel),
    ];
  }

  Widget _ended(Ride r) {
    final none = r.status == RideStatus.noDriver;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 18,
            children: [
              Icon(none ? Icons.no_transfer_outlined : Icons.cancel_outlined, size: 72, color: C.muted),
              Text(
                none ? 'لم نجد سائقاً متاحاً' : 'أُلغيت الرحلة',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
              ),
              Text(
                none
                    ? 'لا يوجد سائق قريب متاح الآن. حاول مرة أخرى بعد قليل.'
                    : (r.json['cancelled_by'] == 'driver'
                          ? 'سجّل السائق أنك لم تحضر إلى نقطة الانطلاق.'
                          : 'لم تُحسب عليك أي رسوم.'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: C.muted, fontSize: 16, height: 1.6),
              ),
              ActionButton(label: 'طلب رحلة جديدة', onPressed: () async => widget.onDone()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _completed(Ride r) => Scaffold(
    backgroundColor: C.stone,
    body: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            const SizedBox(height: 8),
            const Center(
              child: CircleAvatar(
                radius: 34,
                backgroundColor: C.olive,
                child: Icon(Icons.check, size: 38, color: Colors.white),
              ),
            ),
            const Text(
              'وصلت إلى وجهتك',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
            ),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    r.paid ? 'دفعت للسائق نقداً' : 'ادفع للسائق نقداً',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: C.muted, fontSize: 15.5),
                  ),
                  Text(
                    r.fare,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w700, color: C.olive, height: 1.4),
                  ),
                  Text(
                    r.paid ? 'أكّد السائق استلام المبلغ' : 'نفس السعر الثابت عند الطلب',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: C.olive, fontWeight: FontWeight.w500),
                  ),
                  const Padding(padding: EdgeInsets.symmetric(vertical: 14), child: Divider()),
                  RouteLines(r.pickup.label, r.dropoff.label),
                  const SizedBox(height: 8),
                  Fact('المسافة', r.distance),
                  if (r.startedAt != null && r.completedAt != null)
                    Fact('الوقت', 'من ${clock(r.startedAt!)} إلى ${clock(r.completedAt!)}'),
                  Fact('السائق', '${r.driver?['full_name'] ?? ''}'),
                ],
              ),
            ),
            ActionButton(
              label: 'قيّم رحلتك',
              onPressed: () async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => RateScreen(session: widget.session, ride: r),
                  ),
                );
                widget.onDone();
              },
            ),
            TextButton(onPressed: widget.onDone, child: const Text('العودة إلى الخريطة')),
          ],
        ),
      ),
    ),
  );
}

class _Steps extends StatelessWidget {
  const _Steps(this.status);
  final RideStatus status;
  @override
  Widget build(BuildContext context) {
    final at = const [RideStatus.accepted, RideStatus.arrived, RideStatus.inProgress].indexOf(status);
    return Semantics(
      label: status.label,
      child: ExcludeSemantics(
        child: Row(
          spacing: 8,
          children: [
            for (final (i, t) in const ['في الطريق', 'وصل', 'بدأت الرحلة'].indexed)
              Expanded(
                child: Column(
                  spacing: 6,
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= at ? C.olive : C.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    Text(
                      t,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: i <= at ? C.olive : C.muted,
                        fontWeight: i == at ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
