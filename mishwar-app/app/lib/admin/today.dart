import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';

/// The board's columns, in the order a ride moves through them.
enum Stage {
  searching('تبحث عن سائق', Color(0xFFDDE8F0), Color(0xFF3F6D8E), 'لا طلبات تنتظر سائقاً'),
  coming('السائق في الطريق', Color(0xFFFBEEB8), Color(0xFF8A6A00), 'لا سائق في طريقه لراكب'),
  riding('رحلة جارية', Color(0xFFF8DFD1), Color(0xFFA8481F), 'لا رحلات على الطريق'),
  done('انتهت', Color(0xFFCFE7D7), Color(0xFF1F7A45), 'لم تنته رحلات بعد');

  const Stage(this.label, this.tint, this.ink, this.none);
  final String label;
  final Color tint;
  final Color ink;
  final String none;

  /// Null for rides that ended without a trip (cancelled, no driver found).
  static Stage? of(RideStatus s) => switch (s) {
    RideStatus.requested || RideStatus.searching => searching,
    RideStatus.accepted || RideStatus.arrived => coming,
    RideStatus.inProgress => riding,
    RideStatus.completed => done,
    _ => null,
  };
}

String tripsWord(int n) => switch (n) {
  0 => 'لا رحلات',
  1 => 'رحلة واحدة',
  2 => 'رحلتان',
  <= 10 => '$n رحلات',
  _ => '$n رحلة',
};

/// Adds fares as whole agorot, so no money is rounded.
String sumFares(Iterable<Ride> rides) {
  var total = 0;
  for (final r in rides) {
    final p = '${r.json['locked_fare']}'.split('.');
    total += int.parse(p[0]) * 100 + (p.length > 1 ? int.parse(p[1].padRight(2, '0').substring(0, 2)) : 0);
  }
  return money('${total ~/ 100}.${(total % 100).toString().padLeft(2, '0')}');
}

/// When the ride stopped, or [now] while it is still open.
DateTime endOf(Ride r, DateTime now) {
  if (!r.status.closed) return now;
  final history = r.json['history'] as List? ?? const [];
  return r.completedAt ??
      (history.isEmpty ? r.requestedAt : DateTime.parse('${(history.last as Json)['changed_at']}').toLocal());
}

class DriverDay {
  DriverDay(this.driver, this.rides);
  final Json driver;
  final List<Ride> rides;
  int get id => driver['user_id'] as int;
  String get name => '${driver['full_name']}';
  List<Ride> at(Stage s) => [
    for (final r in rides)
      if (Stage.of(r.status) == s) r,
  ];
}

/// Drivers who had a ride that day, busiest first.
List<DriverDay> byDriver(List<Ride> rides) {
  final found = <int, DriverDay>{};
  for (final r in rides) {
    final d = r.driver;
    if (d != null) found.putIfAbsent(d['user_id'] as int, () => DriverDay(d, [])).rides.add(r);
  }
  return found.values.toList()..sort((a, b) => b.rides.length - a.rides.length);
}

const _tones = [Color(0xFF2C6650), Color(0xFF3F6D8E), Color(0xFFA8481F), Color(0xFF8A6A00), Color(0xFF6B4E71)];

class Initial extends StatelessWidget {
  const Initial(this.id, this.name, {super.key, this.size = 30});
  final int id;
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _tones[id % _tones.length],
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Text(
        name.isEmpty ? '' : name.substring(0, 1),
        style: TextStyle(color: Colors.white, fontSize: size * .42, fontWeight: FontWeight.w700, height: 1.1),
      ),
    ),
  );
}

const _lift = [
  BoxShadow(color: Color(0x1415241C), blurRadius: 2, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x1415241C), blurRadius: 16, offset: Offset(0, 6)),
];

class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.padding = const EdgeInsets.all(18), this.color = Colors.white});
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20), boxShadow: _lift),
    child: child,
  );
}

enum _View {
  board('اللوحة'),
  time('الخط الزمني'),
  drivers('السائقون');

  const _View(this.label);
  final String label;
}

/// The dashboard's first page: one day's rides as a board, a timeline and per driver.
class TodayPage extends StatefulWidget {
  const TodayPage({
    super.key,
    required this.api,
    required this.name,
    required this.counts,
    required this.openRide,
    required this.openUser,
    required this.openDrivers,
  });
  final Api api;
  final String name;
  final Json? counts;
  final void Function(int) openRide;
  final void Function(int) openUser;
  final VoidCallback openDrivers;
  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  static const _limit = 200;
  _View _view = _View.board;
  bool _yesterday = false;
  bool _fan = false;
  bool _tilt = false;
  List<Ride>? _rides;
  String? _error;
  int _request = 0;
  final _cards = <int, GlobalKey<_HopState>>{};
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
    final now = DateTime.now();
    final d = _yesterday ? DateTime(now.year, now.month, now.day - 1) : now;
    try {
      final day = d.toIso8601String().substring(0, 10);
      final answers = await Future.wait([
        widget.api.get('/admin/rides?day=$day&limit=$_limit'),
        // A ride asked for before midnight can still be on the road today.
        if (!_yesterday) widget.api.get('/admin/rides?active=true&limit=$_limit'),
      ]);
      if (!mounted || mine != _request) return;
      final rides = {
        for (final list in answers)
          for (final j in list as List) (j as Json)['ride_id'] as int: Ride(j),
      };
      _error = null;
      _show(rides.values.toList()..sort((a, b) => b.requestedAt.compareTo(a.requestedAt)));
    } on ApiError catch (e) {
      if (!mounted || mine != _request) return;
      setState(() => _error = e.text);
    }
  }

  /// Cards that moved to another column hop from where they were to where they are now.
  void _show(List<Ride> next) {
    final was = {for (final r in _rides ?? const <Ride>[]) r.id: Stage.of(r.status)};
    final from = <int, Offset>{};
    for (final r in next) {
      if (was[r.id] == null || was[r.id] == Stage.of(r.status)) continue;
      final at = _cards[r.id]?.currentState?.place;
      if (at != null) from[r.id] = at;
    }
    setState(() => _rides = next);
    if (from.isEmpty || MediaQuery.disableAnimationsOf(context)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      from.forEach((id, at) => _cards[id]?.currentState?.hopFrom(at));
    });
  }

  void _pickDay(bool yesterday) {
    setState(() {
      _yesterday = yesterday;
      _rides = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 900;
      final rides = _rides;
      return SingleChildScrollView(
        padding: EdgeInsets.all(wide ? 24 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            _header(wide),
            _tabs(),
            if (rides == null)
              Padding(
                padding: const EdgeInsets.all(60),
                child: Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!)),
              )
            else ...[
              if (rides.length >= _limit)
                const Text('اليوم فيه رحلات أكثر، والمعروض هنا آخر 200.', style: TextStyle(color: C.muted)),
              switch (_view) {
                _View.board => _board(rides, wide, box.maxWidth),
                _View.time => _Timeline(
                  key: ValueKey(_yesterday),
                  rides: rides,
                  yesterday: _yesterday,
                  tilt: _tilt,
                  open: widget.openRide,
                ),
                _View.drivers => _drivers(rides, wide),
              },
            ],
          ],
        ),
      );
    },
  );

  Widget _header(bool wide) {
    final c = widget.counts;
    final live = c?['active_rides'] as int? ?? 0;
    final people = byDriver(_rides ?? const []);
    return Wrap(
      spacing: 14,
      runSpacing: 14,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'حركة الرحلات',
              style: TextStyle(fontFamily: 'ReemKufi', fontSize: 32, fontWeight: FontWeight.w700, height: 1.3),
            ),
            Text(
              'أهلاً ${widget.name}. ${live == 0 ? 'لا رحلات على الطريق الآن.' : '${tripsWord(live)} على الطريق الآن.'}',
              style: const TextStyle(color: C.muted),
            ),
          ],
        ),
        if (c != null)
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _fact('سائقون متصلون', '${c['online_drivers']}'),
              _fact('انتهت اليوم', '${c['completed_today']}'),
              if (wide && people.isNotEmpty)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final d in people.take(6))
                      Align(
                        widthFactor: .78,
                        child: Tooltip(message: d.name, child: Initial(d.id, d.name, size: 40)),
                      ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Widget _fact(String label, String value) => _Tile(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: C.muted, fontSize: 13.5)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17, height: 1.3)),
      ],
    ),
  );

  Widget _tabs() => DecoratedBox(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: C.line)),
    ),
    child: Wrap(
      spacing: 12,
      runSpacing: 8,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final v in _View.values)
              Semantics(
                selected: v == _view,
                child: InkWell(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(10)),
                  onTap: () => setState(() => _view = v),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(width: 4, color: v == _view ? C.taxi : Colors.transparent)),
                    ),
                    child: Text(
                      v.label,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: v == _view ? C.ink : C.muted),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (_view == _View.time)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Switch(value: _tilt, activeTrackColor: C.olive, onChanged: (v) => setState(() => _tilt = v)),
                    const Text('عرض مجسّم'),
                  ],
                ),
              SegmentedButton(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('اليوم')),
                  ButtonSegment(value: true, label: Text('أمس')),
                ],
                selected: {_yesterday},
                onSelectionChanged: (s) => _pickDay(s.first),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  // ---- board ----

  Widget _board(List<Ride> rides, bool wide, double width) {
    final columns = [for (final s in Stage.values) _column(s, rides)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _band(rides, wide),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [for (final c in columns) Expanded(child: c)],
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [for (final c in columns) SizedBox(width: math.min(300, width * .82), child: c)],
            ),
          ),
      ],
    );
  }

  Widget _band(List<Ride> rides, bool wide) {
    final done = rides.where((r) => r.status == RideStatus.completed).length;
    final cancelled = rides.where((r) => r.status == RideStatus.cancelled).length;
    final none = rides.where((r) => r.status == RideStatus.noDriver).length;
    final live = rides.where((r) => !r.status.closed).length;
    final waiting = widget.counts?['pending_drivers'] as int? ?? 0;
    final unpaid = rides.where((r) => r.flagged && !r.paid).firstOrNull;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        Text(
          rides.isEmpty
              ? (_yesterday ? 'لم تُطلب رحلات أمس' : 'لم تُطلب رحلات اليوم بعد')
              : '${tripsWord(rides.length)} ${_yesterday ? 'أمس' : 'اليوم'}',
          style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip('$done انتهت'),
            if (cancelled > 0) _chip('$cancelled ملغاة'),
            if (none > 0) _chip('$none بلا سائق'),
            if (done > 0) _chip('مجموع الأجرة ${sumFares(rides.where((r) => r.status == RideStatus.completed))}'),
            if (unpaid != null) _action('رحلة ${unpaid.id} لم تُدفع', () => widget.openRide(unpaid.id)),
            if (waiting > 0)
              _action(waiting == 1 ? 'طلب سائق بانتظارك' : 'طلبات سائقين بانتظارك: $waiting', widget.openDrivers),
          ],
        ),
      ],
    );
    final gauge = _Gauge(done: done, total: rides.length);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(colors: [Color(0xFFD3E6DA), Color(0xFFF3EECB), Color(0xFFE2EAD9)]),
      ),
      child: wide
          ? Row(
              spacing: 20,
              children: [
                _Roundabout(cars: live),
                Expanded(child: text),
                SizedBox(width: 280, child: gauge),
              ],
            )
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [text, gauge]),
    );
  }

  Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
    decoration: BoxDecoration(color: const Color(0xB8FFFFFF), borderRadius: BorderRadius.circular(99)),
    child: Text(text, style: const TextStyle(fontSize: 14.5)),
  );

  Widget _action(String text, VoidCallback go) => TextButton(
    style: TextButton.styleFrom(
      backgroundColor: C.ink,
      foregroundColor: Colors.white,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 14),
    ),
    onPressed: go,
    child: Text(text, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
  );

  Widget _column(Stage s, List<Ride> all) {
    final rides = [
      for (final r in all)
        if (Stage.of(r.status) == s) r,
    ];
    final last = s == Stage.done;
    final pile = last && !_fan && rides.length > 1;
    return Container(
      constraints: const BoxConstraints(minHeight: 250),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: s.tint, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          SizedBox(
            height: 40,
            child: Row(
              spacing: 8,
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: s.ink, width: 4),
                  ),
                ),
                Expanded(
                  child: Row(
                    spacing: 8,
                    children: [
                      Flexible(
                        child: Text(
                          s.label,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                        child: Text('${rides.length}'),
                      ),
                    ],
                  ),
                ),
                if (last && rides.length > 1)
                  TextButton(
                    style: TextButton.styleFrom(backgroundColor: Colors.white, foregroundColor: C.ink),
                    onPressed: () => setState(() => _fan = !_fan),
                    child: Text(_fan ? 'اجمعها' : 'افردها'),
                  ),
              ],
            ),
          ),
          if (rides.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36),
              child: Text(
                s.none,
                textAlign: TextAlign.center,
                style: TextStyle(color: s.ink, fontSize: 15),
              ),
            )
          else if (pile)
            _Pile(count: rides.length, child: _card(rides.first, s))
          else
            for (final r in rides) _card(r, s),
          if (last) _Hours(rides: all, yesterday: _yesterday),
        ],
      ),
    );
  }

  Widget _card(Ride r, Stage s) => _Hop(
    key: _cards.putIfAbsent(r.id, () => GlobalKey()),
    child: _RideCard(ride: r, stage: s, open: () => widget.openRide(r.id)),
  );

  // ---- drivers ----

  Widget _drivers(List<Ride> rides, bool wide) {
    final people = byDriver(rides);
    if (people.isEmpty) {
      return const _Tile(
        padding: EdgeInsets.all(40),
        child: Text(
          'لا سائق عنده رحلات في هذا اليوم.',
          textAlign: TextAlign.center,
          style: TextStyle(color: C.muted, fontSize: 16),
        ),
      );
    }
    final done = rides.where((r) => r.status == RideStatus.completed).toList();
    final spent = done.fold(
      0,
      (a, r) => a + endOf(r, r.requestedAt).difference(r.startedAt ?? r.requestedAt).inMinutes,
    );
    final tiles = [
      _number('سائقون عملوا', '${people.length}', lead: true),
      _number('رحلات انتهت', '${done.length}'),
      _number('مجموع الأجرة', sumFares(done)),
      _number('متوسط مدة الرحلة', done.isEmpty ? '—' : '${(spent / done.length).ceil()} د'),
    ];
    final busiest = people.first.rides.length;
    final work = _Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          const Text('شغل السائقين', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          Wrap(spacing: 16, children: [for (final s in Stage.values.skip(1)) _Key(s.label, s.ink)]),
          const SizedBox(height: 6),
          for (final d in people) ...[
            const Divider(),
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => widget.openUser(d.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
                child: Row(
                  spacing: 12,
                  children: [
                    Initial(d.id, d.name, size: 38),
                    SizedBox(
                      width: wide ? 150 : 96,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(sumFares(d.at(Stage.done)), style: const TextStyle(color: C.muted, fontSize: 13.5)),
                        ],
                      ),
                    ),
                    Expanded(
                      child: _Bar(day: d, most: busiest),
                    ),
                    Text('${d.rides.length}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
    final orbit = _Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          const Text('مدار السائقين', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const Text('الأقرب إلى المركز عنده رحلات أكثر', style: TextStyle(color: C.muted, fontSize: 14)),
          _Orbit(people: people.take(8).toList(), total: done.length),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (wide)
          Row(spacing: 14, children: [for (final t in tiles) Expanded(child: t)])
        else
          for (var i = 0; i < 4; i += 2)
            Row(
              spacing: 12,
              children: [
                Expanded(child: tiles[i]),
                Expanded(child: tiles[i + 1]),
              ],
            ),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              Expanded(flex: 5, child: work),
              Expanded(flex: 3, child: orbit),
            ],
          )
        else ...[
          work,
          orbit,
        ],
      ],
    );
  }

  Widget _number(String label, String value, {bool lead = false}) => _Tile(
    color: lead ? C.olive : Colors.white,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: lead ? const Color(0xFFDCEBE2) : C.muted, fontSize: 14.5)),
        FittedBox(
          child: Text(
            value,
            style: TextStyle(fontSize: 28, height: 1.4, fontWeight: FontWeight.w700, color: lead ? C.taxi : C.ink),
          ),
        ),
      ],
    ),
  );
}

class _Key extends StatelessWidget {
  const _Key(this.label, this.color);
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 6,
    children: [
      Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
      ),
      Text(label, style: const TextStyle(fontSize: 14)),
    ],
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.day, required this.most});
  final DriverDay day;
  final int most;
  @override
  Widget build(BuildContext context) {
    final parts = [
      for (final s in [Stage.done, Stage.riding, Stage.coming])
        if (day.at(s).isNotEmpty) (s.ink, day.at(s).length),
    ];
    final rest = most - parts.fold<int>(0, (a, p) => a + p.$2);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: 18,
        child: Row(
          spacing: 3,
          children: [
            for (final p in parts)
              Expanded(
                flex: p.$2,
                child: ColoredBox(color: p.$1, child: const SizedBox.expand()),
              ),
            if (rest > 0)
              Expanded(
                flex: rest,
                child: const ColoredBox(color: C.stone, child: SizedBox.expand()),
              ),
          ],
        ),
      ),
    );
  }
}

class _RideCard extends StatelessWidget {
  const _RideCard({required this.ride, required this.stage, required this.open});
  final Ride ride;
  final Stage stage;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final r = ride, d = r.driver;
    final unpaid = r.flagged && !r.paid;
    final ago = DateTime.now().difference(r.requestedAt).inMinutes;
    Widget tag(String text, Color bg, Color fg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Text(
        text,
        style: TextStyle(color: fg, fontSize: 13.5, fontWeight: FontWeight.w600),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: _lift),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 9,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    tag(r.fare, stage.tint, stage.ink),
                    if (r.status == RideStatus.arrived) tag('وصل للراكب', stage.tint, stage.ink),
                    if (unpaid) tag('لم تُدفع', const Color(0xFFFBD9D5), const Color(0xFFA3241B)),
                    if (stage == Stage.done && !unpaid && !r.paid) tag('بانتظار الدفع', C.stone, C.muted),
                  ],
                ),
                Text('${r.passenger['full_name']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                _place(r.pickup.label, C.olive, true),
                _place(r.dropoff.label, C.taxi, false),
                _steps(),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.status.closed
                            ? '${clock(r.requestedAt)} إلى ${clock(endOf(r, r.requestedAt))}'
                            : ago < 1
                            ? 'الآن'
                            : ago < 60
                            ? 'منذ ${minutes(ago)}'
                            : 'منذ ${clock(r.requestedAt)}',
                        style: const TextStyle(color: C.muted, fontSize: 14),
                      ),
                    ),
                    if (d != null)
                      Tooltip(
                        message: 'السائق ${d['full_name']}',
                        child: Initial(d['user_id'] as int, '${d['full_name']}'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _place(String text, Color color, bool round) => Row(
    spacing: 8,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(round ? 9 : 2)),
      ),
      Expanded(
        child: Text(text, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5)),
      ),
    ],
  );

  /// Asked for, accepted, at the passenger, on the road, finished.
  Widget _steps() {
    final on = switch (ride.status) {
      RideStatus.accepted => 2,
      RideStatus.arrived => 3,
      RideStatus.inProgress => 4,
      RideStatus.completed => 5,
      _ => 1,
    };
    return Row(
      spacing: 4,
      children: [
        for (var i = 1; i <= 5; i++)
          Expanded(
            child: Container(
              height: 5,
              decoration: BoxDecoration(color: i <= on ? stage.ink : C.stone, borderRadius: BorderRadius.circular(9)),
            ),
          ),
      ],
    );
  }
}

/// Moves its child from an earlier place on the screen to its new one with a hop.
class _Hop extends StatefulWidget {
  const _Hop({super.key, required this.child});
  final Widget child;
  @override
  State<_Hop> createState() => _HopState();
}

class _HopState extends State<_Hop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);
  Offset _from = Offset.zero;

  Offset? get place => (context.findRenderObject() as RenderBox?)?.localToGlobal(Offset.zero);

  void hopFrom(Offset old) {
    final now = place;
    if (now == null) return;
    _from = old - now;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      final t = _c.value;
      if (t == 1) return child!;
      final move = Curves.easeInOut.transform(((t - .12) / .76).clamp(0, 1));
      final air = math.sin(move * math.pi);
      final squash = t < .12 ? t / .12 : (t > .88 ? (1 - t) / .12 : 0.0);
      return Transform.translate(
        offset: _from * (1 - move) + Offset(0, -78 * air),
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: Matrix4.identity()
            ..rotateZ(-.07 * air * _from.dx.sign)
            ..scaleByDouble(1.0 + .08 * squash - .04 * air, 1 - .1 * squash + .05 * air, 1, 1),
          child: child,
        ),
      );
    },
  );
}

class _Pile extends StatelessWidget {
  const _Pile({required this.count, required this.child});
  final int count;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        for (final i in [if (count > 2) 2, 1])
          Positioned(
            left: 9.0 * i,
            right: 9.0 * i,
            bottom: -9.0 * i,
            height: 50,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: i == 1 ? const Color(0xFFF6FAF7) : const Color(0xFFE9F3EC),
                borderRadius: BorderRadius.circular(16),
                boxShadow: _lift,
              ),
            ),
          ),
        child,
      ],
    ),
  );
}

/// Rides asked for in each of the last eight hours (or the whole of yesterday in three-hour blocks).
class _Hours extends StatelessWidget {
  const _Hours({required this.rides, required this.yesterday});
  final List<Ride> rides;
  final bool yesterday;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final width = yesterday ? 3 : 1;
    final first = yesterday
        ? DateTime(now.year, now.month, now.day - 1)
        : DateTime(now.year, now.month, now.day, now.hour).subtract(const Duration(hours: 7));
    final n = List<int>.filled(8, 0);
    for (final r in rides) {
      final at = r.requestedAt.difference(first);
      if (at.isNegative) continue;
      final i = at.inHours ~/ width;
      if (i < 8) n[i]++;
    }
    final most = n.fold<int>(1, math.max);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: const Color(0x99FFFFFF), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(
            yesterday ? 'طلبات أمس' : 'طلبات آخر 8 ساعات: ${n.fold(0, (a, b) => a + b)}',
            style: const TextStyle(fontSize: 14.5),
          ),
          SizedBox(
            height: 66,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 5,
              children: [
                for (var i = 0; i < 8; i++)
                  Expanded(
                    child: Tooltip(
                      message: '${clock(first.add(Duration(hours: i * width)))}: ${n[i]}',
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 500),
                        curve: Curves.easeOutCubic,
                        height: 4 + 62 * n[i] / most,
                        decoration: BoxDecoration(
                          color: i == 7 && !yesterday ? Stage.done.ink : const Color(0xFF8FC2A4),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(clock(first), style: const TextStyle(color: C.muted, fontSize: 13)),
              Text(yesterday ? '24:00' : 'الآن', style: const TextStyle(color: C.muted, fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Gauge extends StatelessWidget {
  const _Gauge({required this.done, required this.total});
  final int done;
  final int total;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
    decoration: BoxDecoration(color: C.olive, borderRadius: BorderRadius.circular(18)),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: Color(0xFFDCEBE2), fontSize: 14.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          const Text('رحلات وصلت لنهايتها'),
          Center(
            child: TweenAnimationBuilder(
              tween: Tween<double>(begin: 0, end: total == 0 ? 0.0 : done / total),
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => CustomPaint(
                size: const Size(160, 88),
                painter: _ArcPainter(v),
                child: SizedBox(
                  width: 160,
                  height: 88,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Text(
                      total == 0 ? '—' : '${(v * 100).round()}%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Text('$done من $total'),
        ],
      ),
    ),
  );
}

class _ArcPainter extends CustomPainter {
  _ArcPainter(this.value);
  final double value;
  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromLTWH(8, 8, size.width - 16, size.width - 16);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(box, math.pi, math.pi, false, pen..color = const Color(0x2EFFFFFF));
    if (value > 0) canvas.drawArc(box, 0, -math.pi * value, false, pen..color = C.taxi);
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.value != value;
}

/// A small ring road with one taxi for every open ride. It stands still when nobody is riding.
class _Roundabout extends StatefulWidget {
  const _Roundabout({required this.cars});
  final int cars;
  @override
  State<_Roundabout> createState() => _RoundaboutState();
}

class _RoundaboutState extends State<_Roundabout> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 14));

  void _sync() {
    final go = widget.cars > 0 && !MediaQuery.disableAnimationsOf(context);
    if (go && !_c.isAnimating) _c.repeat();
    if (!go) _c.stop();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Roundabout old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(size: const Size(150, 140), painter: _RoadPainter(_c, math.min(widget.cars, 8))),
  );
}

class _RoadPainter extends CustomPainter {
  _RoadPainter(this.turn, this.cars) : super(repaint: turn);
  final Animation<double> turn;
  final int cars;
  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.center(Offset.zero);
    canvas.drawCircle(mid, 40, Paint()..color = C.olive2);
    canvas.drawCircle(mid, 25, Paint()..color = const Color(0xFF7FB596));
    final road = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 25
      ..color = C.ink;
    canvas.drawCircle(mid, 54, road);
    final dash = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0xFFDADFD6);
    for (var i = 0; i < 18; i++) {
      canvas.drawArc(Rect.fromCircle(center: mid, radius: 54), i * math.pi / 9, .17, false, dash);
    }
    for (var i = 0; i < cars; i++) {
      final a = (turn.value + i / cars) * 2 * math.pi;
      canvas.save();
      canvas.translate(mid.dx + 54 * math.cos(a), mid.dy + 54 * math.sin(a));
      canvas.rotate(a + math.pi / 2);
      final body = Rect.fromCenter(center: Offset.zero, width: 24, height: 14);
      canvas.drawRRect(RRect.fromRectAndRadius(body, const Radius.circular(5)), Paint()..color = C.taxi);
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-5, -5, 10, 10), const Radius.circular(3)),
        Paint()..color = C.ink,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_RoadPainter old) => old.cars != cars;
}

/// Each ride as a bar from its request to its end, one row per ride, grouped by driver.
class _Timeline extends StatefulWidget {
  const _Timeline({super.key, required this.rides, required this.yesterday, required this.tilt, required this.open});
  final List<Ride> rides;
  final bool yesterday;
  final bool tilt;
  final void Function(int) open;
  @override
  State<_Timeline> createState() => _TimelineState();
}

class _TimelineState extends State<_Timeline> with SingleTickerProviderStateMixin {
  static const _row = 44.0;

  /// 1 is tilted back, 0 is flat.
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900), value: 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.value == 1 && !widget.tilt) _set();
  }

  @override
  void didUpdateWidget(_Timeline old) {
    super.didUpdateWidget(old);
    if (old.tilt != widget.tilt) _set();
  }

  void _set() {
    final to = widget.tilt ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = to;
    } else {
      _c.animateTo(to, curve: Curves.easeInOutCubic);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.rides.isEmpty) {
      return const _Tile(
        padding: EdgeInsets.all(40),
        child: Text(
          'لا رحلات في هذا اليوم.',
          textAlign: TextAlign.center,
          style: TextStyle(color: C.muted, fontSize: 16),
        ),
      );
    }
    final now = DateTime.now();
    final starts = [for (final r in widget.rides) r.requestedAt]..sort();
    final ends = [for (final r in widget.rides) endOf(r, now)]..sort();
    final a = starts.first;
    final first = DateTime(a.year, a.month, a.day, a.hour);
    final last = widget.yesterday || ends.last.isAfter(now) ? ends.last : now;
    final hours = math.max(2, (last.difference(first).inMinutes / 60).ceil() + (widget.yesterday ? 0 : 1));
    final groups = [
      for (final d in byDriver(widget.rides)) (d.name, d.rides),
      (
        'بدون سائق',
        [
          for (final r in widget.rides)
            if (r.driver == null) r,
        ],
      ),
    ].where((g) => g.$2.isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        AnimatedBuilder(
          animation: _c,
          builder: (context, child) => Transform(
            alignment: Alignment.topCenter,
            transform: Matrix4.identity()
              ..translateByDouble(0, 56 * _c.value, 0, 1)
              ..setEntry(3, 2, .0008 * _c.value)
              ..rotateX(-.72 * _c.value)
              ..rotateZ(.1 * _c.value)
              ..scaleByDouble(1 - .13 * _c.value, 1 - .13 * _c.value, 1, 1),
            child: child,
          ),
          child: _Tile(
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: LayoutBuilder(
                builder: (context, box) {
                  final names = box.maxWidth < 600 ? 112.0 : 190.0;
                  final lane = box.maxWidth - names;
                  final step = (hours * 62 / lane).ceil();
                  double x(DateTime t) => (t.difference(first).inSeconds / 3600 / hours * lane).clamp(0, lane);
                  return Stack(
                    children: [
                      Column(
                        children: [
                          SizedBox(
                            height: _row,
                            child: Stack(
                              children: [
                                for (var h = 0; h < hours; h += step)
                                  PositionedDirectional(
                                    start: names + h / hours * lane + 4,
                                    top: 12,
                                    child: Text(
                                      clock(first.add(Duration(hours: h))),
                                      style: const TextStyle(color: C.muted, fontSize: 14),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          for (final (name, rides) in groups) ...[
                            Container(
                              height: 36,
                              color: const Color(0xFFF4F6F1),
                              alignment: AlignmentDirectional.centerStart,
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              child: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            ),
                            for (final r in rides.reversed) _line(r, x, names, lane, now),
                          ],
                        ],
                      ),
                      for (var h = 0; h < hours; h += step)
                        PositionedDirectional(
                          start: names + h / hours * lane,
                          top: 0,
                          bottom: 0,
                          child: const IgnorePointer(child: VerticalDivider(width: 1, color: C.line)),
                        ),
                      if (!widget.yesterday)
                        PositionedDirectional(
                          start: names + x(now) - 1,
                          top: 34,
                          bottom: 0,
                          child: const IgnorePointer(
                            child: SizedBox(width: 2, child: ColoredBox(color: C.ink)),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [for (final s in Stage.values) _Key(s.label, s.ink), const _Key('لم تكتمل', C.muted)],
        ),
      ],
    );
  }

  Widget _line(Ride r, double Function(DateTime) x, double names, double lane, DateTime now) {
    final s = Stage.of(r.status);
    final from = x(r.requestedAt), width = math.max(14.0, x(endOf(r, now)) - from);
    final label = '${r.passenger['full_name']}';
    return SizedBox(
      height: _row,
      child: Stack(
        children: [
          Positioned.fill(
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => widget.open(r.id),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Container(
                    width: names,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Text(label, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: names + math.min(from, lane - width),
            top: 8,
            width: width,
            height: 28,
            child: IgnorePointer(
              child: Container(
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: s?.tint ?? C.line,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: (s?.ink ?? C.muted).withValues(alpha: .55), width: 1.5),
                ),
                child: width < 74
                    ? null
                    : Text(r.fare, maxLines: 1, style: TextStyle(fontSize: 13, color: s?.ink ?? C.muted)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Orbit extends StatefulWidget {
  const _Orbit({required this.people, required this.total});
  final List<DriverDay> people;
  final int total;
  @override
  State<_Orbit> createState() => _OrbitState();
}

class _OrbitState extends State<_Orbit> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!MediaQuery.disableAnimationsOf(context)) _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => _c.stop(),
    onExit: (_) => MediaQuery.disableAnimationsOf(context) ? null : _c.repeat(),
    child: SizedBox(
      height: 250,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, box) {
          final rings = [
            for (final k in [.44, .7, .94]) Size(box.maxWidth / 2 * k - 24 * k, 112 * k),
          ];
          return Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(child: CustomPaint(painter: _RingPainter(rings))),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${widget.total}',
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.1),
                  ),
                  const Text('انتهت', style: TextStyle(color: C.muted, fontSize: 13.5)),
                ],
              ),
              for (final (i, d) in widget.people.indexed)
                AnimatedBuilder(
                  animation: _c,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Initial(d.id, d.name, size: 42),
                      Text(
                        '${d.name.split(' ').first} ${d.rides.length}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  builder: (context, child) {
                    final a = (_c.value + i / widget.people.length) * 2 * math.pi;
                    final ring = rings[i < 2 ? 0 : (i < 5 ? 1 : 2)];
                    return Transform.translate(
                      offset: Offset(math.cos(a) * ring.width, math.sin(a) * ring.height),
                      child: child,
                    );
                  },
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.rings);
  final List<Size> rings;
  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.center(Offset.zero);
    Rect at(Size s) => Rect.fromCenter(center: mid, width: s.width * 2, height: s.height * 2);
    canvas.drawOval(at(rings.last), Paint()..color = const Color(0xFFF1F4E6));
    canvas.drawOval(at(rings.first), Paint()..color = const Color(0xFFFBF3CF));
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0xFFB9C4BB);
    for (final r in rings) {
      canvas.drawOval(at(r), pen);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.rings.last != rings.last;
}
