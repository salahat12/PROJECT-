import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'dashboard.dart';

enum _Filter {
  active('الجارية', 'active=true'),
  all('الكل', ''),
  completed('المنتهية', 'status=completed'),
  cancelled('الملغاة', 'status=cancelled'),
  none('بلا سائق', 'status=no_driver_found'),
  unpaid('غير مدفوعة', 'unpaid=true');

  const _Filter(this.label, this.query);
  final String label;
  final String query;
}

const _offerWords = {
  'pending': 'بانتظار الرد',
  'accepted': 'قبل',
  'rejected': 'رفض',
  'timeout': 'لم يرد',
  'withdrawn': 'سُحب العرض',
};

Color _statusColor(RideStatus s) => switch (s) {
  RideStatus.cancelled || RideStatus.noDriver => C.muted,
  RideStatus.completed => C.olive,
  _ => const Color(0xFF8A5A00),
};

/// UC-16: the list and the open ride refresh every 5 seconds (FR-88 allows 10).
class TripsPage extends StatefulWidget {
  const TripsPage({super.key, required this.api, required this.counts, required this.openUser, this.selected});
  final Api api;
  final Json? counts;
  final int? selected;
  final void Function(int) openUser;
  @override
  State<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends State<TripsPage> {
  late _Filter _filter = widget.selected == null ? _Filter.active : _Filter.all;
  DateTime? _day;
  List<Ride>? _rides;
  String? _error;
  late int? _open = widget.selected;
  int _request = 0;
  late final Timer _tick = Timer.periodic(const Duration(seconds: 5), (_) => _load());

  @override
  void initState() {
    super.initState();
    _tick.isActive;
    _load();
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = ++_request;
    final d = _day;
    final day = d == null ? '' : '&day=${d.toIso8601String().substring(0, 10)}';
    try {
      final list = await widget.api.get('/admin/rides?${_filter.query}$day') as List;
      if (!mounted || mine != _request) return; // an older answer must not replace a newer filter
      _rides = [for (final j in list) Ride(j as Json)];
      _error = null;
    } on ApiError catch (e) {
      if (!mounted || mine != _request) return;
      _error = e.text;
    }
    setState(() {});
  }

  void _change(void Function() f) {
    setState(() {
      f();
      _rides = null;
    });
    _load();
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime(2026, 12),
      lastDate: DateTime.now(),
      initialDate: _day ?? DateTime.now(),
    );
    if (d != null) _change(() => _day = d);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.counts;
    return ListAndDetail(
      title: 'الرحلات',
      empty: 'اختر رحلة لعرض مسارها وتفاصيلها',
      back: () => setState(() => _open = null),
      tools: [
        if (c != null)
          Text(
            'سائقون متصلون: ${c['online_drivers']}، رحلات جارية: ${c['active_rides']}، انتهت اليوم: ${c['completed_today']}',
            style: const TextStyle(color: C.muted, fontSize: 14.5),
          ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in _Filter.values)
              ChoiceChip(
                label: Text(
                  f == _Filter.unpaid && (c?['unpaid_rides'] as int? ?? 0) > 0
                      ? '${f.label} (${c!['unpaid_rides']})'
                      : f.label,
                ),
                selected: _filter == f,
                showCheckmark: false,
                selectedColor: C.taxi,
                onSelected: (_) => _change(() => _filter = f),
              ),
            InputChip(
              avatar: const Icon(Icons.calendar_today_outlined, size: 17),
              label: Text(_day == null ? 'كل الأيام' : day(_day!)),
              onPressed: _pickDay,
              onDeleted: _day == null ? null : () => _change(() => _day = null),
              deleteButtonTooltipMessage: 'كل الأيام',
            ),
          ],
        ),
      ],
      list: _list(),
      detail: _open == null
          ? null
          : TripDetail(key: ValueKey(_open), api: widget.api, id: _open!, openUser: widget.openUser),
    );
  }

  Widget _list() {
    final rides = _rides;
    if (rides == null) {
      return Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!));
    }
    if (rides.isEmpty) {
      return const Center(
        child: Text('لا توجد رحلات بهذا الاختيار.', style: TextStyle(color: C.muted)),
      );
    }
    return ListView.separated(
      itemCount: rides.length,
      separatorBuilder: (_, _) => const Divider(),
      itemBuilder: (context, i) {
        final r = rides[i];
        return ListTile(
          selected: r.id == _open,
          selectedTileColor: C.stone,
          selectedColor: C.ink,
          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
          title: Row(
            children: [
              Expanded(child: Text('${r.passenger['full_name']}', overflow: TextOverflow.ellipsis)),
              Text(
                r.flagged && !r.paid ? 'لم يدفع' : r.status.label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: r.flagged && !r.paid ? C.danger : _statusColor(r.status),
                ),
              ),
            ],
          ),
          subtitle: Text(
            '${r.driver?['full_name'] ?? 'بدون سائق'}، ${r.fare}\nرحلة ${r.id}، ${day(r.requestedAt)} ${clock(r.requestedAt)}',
          ),
          onTap: () => setState(() => _open = r.id),
        );
      },
    );
  }
}

class TripDetail extends StatefulWidget {
  const TripDetail({super.key, required this.api, required this.id, required this.openUser});
  final Api api;
  final int id;
  final void Function(int) openUser;
  @override
  State<TripDetail> createState() => _TripDetailState();
}

class _TripDetailState extends State<TripDetail> {
  Ride? _ride;
  List<dynamic> _offers = const [];
  LatLng? _car;
  List<LatLng> _route = const [];
  RideStatus? _routeFor;
  String? _error;
  bool _busy = false;
  late final Timer _tick = Timer.periodic(const Duration(seconds: 5), (_) {
    if (!(_ride?.status.closed ?? false) || (_ride!.status == RideStatus.completed && !_ride!.paid)) _load();
  });

  @override
  void initState() {
    super.initState();
    _tick.isActive;
    _load();
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    final api = widget.api;
    try {
      final r = Ride(await api.get('/rides/${widget.id}') as Json);
      _offers = await api.get('/admin/rides/${widget.id}/offers') as List;
      _car = null;
      if (r.status.withDriver) {
        try {
          _car = Place.fromJson(await api.get('/rides/${r.id}/location') as Json).point;
          if (_routeFor != r.status) {
            _route = parseRoute((await api.get('/rides/${r.id}/route') as Json)['geometry']);
            _routeFor = r.status;
          }
        } on ApiError {
          // The ride's details are still worth showing without the map route.
        }
      } else {
        _route = const [];
      }
      _ride = r;
      _error = null;
    } on ApiError catch (e) {
      _error = e.text;
    }
    _busy = false;
    if (mounted) setState(() {});
  }

  Widget _person(String role, Json p, [String? extra]) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: const CircleAvatar(
      backgroundColor: Color(0xFFC9D6C6),
      child: Icon(Icons.person, color: C.olive2),
    ),
    title: Text('${p['full_name']}'),
    subtitle: Text([role, ?extra].join('، ')),
    trailing: TextButton(onPressed: () => widget.openUser(p['user_id'] as int), child: const Text('فتح الحساب')),
  );

  @override
  Widget build(BuildContext context) {
    final r = _ride;
    if (r == null) return Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!));
    final d = r.driver;
    final history = r.json['history'] as List;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Heading('رحلة ${r.id}', sub: r.status.label),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: 340,
              child: MishwarMap(pickup: r.pickup.point, dropoff: r.dropoff.point, car: _car, route: _route),
            ),
          ),
          Panel(
            children: [
              RouteLines(r.pickup.label, r.dropoff.label),
              const Divider(),
              Fact('السعر الثابت', r.fare),
              Fact('المسافة', r.distance),
              if (r.payment != null)
                Fact(
                  'الدفع',
                  r.paid ? 'مدفوعة نقداً' : (r.flagged ? 'السائق سجّل أن الراكب لم يدفع' : 'بانتظار تأكيد السائق'),
                ),
              if (r.json['commission_amount'] != null) Fact('العمولة', money(r.json['commission_amount'])),
              if (r.json['cancel_reason'] != null) Fact('سبب الإلغاء', '${r.json['cancel_reason']}'),
            ],
          ),
          Panel(
            title: 'الراكب والسائق',
            children: [
              _person('الراكب', r.passenger),
              if (d != null) _person('السائق', d, '${d['make_model']}، لوحة ${ltr(d['plate_number'])}'),
            ],
          ),
          Panel(
            title: 'سجل الحالات',
            children: [
              for (final h in history)
                Fact(
                  RideStatus.parse('${h['to_status']}').label,
                  clock(DateTime.parse('${h['changed_at']}').toLocal()),
                ),
            ],
          ),
          if (_offers.isNotEmpty)
            Panel(
              title: 'العروض على السائقين بالترتيب',
              children: [
                for (final o in _offers)
                  Fact('${o['offer_order']}. ${o['driver_name']}', _offerWords['${o['response']}'] ?? ''),
              ],
            ),
        ],
      ),
    );
  }
}
