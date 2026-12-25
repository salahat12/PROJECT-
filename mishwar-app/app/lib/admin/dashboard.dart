import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../screens/account.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'people.dart';
import 'prices.dart';
import 'today.dart';
import 'trips.dart';

class AdminLogin extends StatefulWidget {
  const AdminLogin({super.key, required this.session});
  final Session session;
  @override
  State<AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<AdminLogin> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_form.currentState!.validate()) await widget.session.login(_phone.text, _password.text);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.olive,
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            spacing: 32,
            children: [
              const Logo(),
              Container(
                padding: const EdgeInsets.all(26),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26)),
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      const Heading('لوحة المشرف', sub: 'سجّل الدخول بحساب المشرف'),
                      if (widget.session.notice != null)
                        Text(widget.session.notice!, style: const TextStyle(color: C.danger)),
                      PhoneField(_phone),
                      PasswordField(_password),
                      ActionButton(label: 'تسجيل الدخول', onPressed: _login),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum Section {
  today('اليوم', Icons.dashboard_outlined),
  trips('الرحلات', Icons.route_outlined),
  drivers('طلبات السائقين', Icons.assignment_ind_outlined),
  users('الحسابات', Icons.people_outline),
  prices('الأسعار', Icons.sell_outlined),
  log('سجل الإجراءات', Icons.history);

  const Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

class Dashboard extends StatefulWidget {
  const Dashboard({super.key, required this.session});
  final Session session;
  @override
  State<Dashboard> createState() => _DashboardState();
}

class _DashboardState extends State<Dashboard> {
  Section _section = Section.today;
  int? _user;
  int? _ride;
  Json? _counts;
  bool _offline = false;
  late final Timer _tick = Timer.periodic(const Duration(seconds: 8), (_) => _count());

  @override
  void initState() {
    super.initState();
    _tick.isActive;
    _count();
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  Future<void> _count() async {
    try {
      _counts = await widget.session.api.get('/admin/overview') as Json;
      _offline = false;
    } on ApiError catch (e) {
      _offline = e.offline;
    }
    if (mounted) setState(() {});
  }

  void _go(Section s) => setState(() {
    _section = s;
    _user = null;
    _ride = null;
  });

  void _openRide(int id) => setState(() {
    _section = Section.trips;
    _ride = id;
  });

  void _openUser(int id) => setState(() {
    _section = Section.users;
    _user = id;
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final api = widget.session.api;
    final body = switch (_section) {
      Section.today => TodayPage(
        api: api,
        name: '${widget.session.me?['full_name'] ?? ''}'.split(' ').first,
        counts: _counts,
        openRide: _openRide,
        openUser: _openUser,
        openDrivers: () => _go(Section.drivers),
      ),
      Section.trips => TripsPage(key: ValueKey(_ride), api: api, counts: _counts, selected: _ride, openUser: _openUser),
      Section.drivers => DriversPage(api: api, changed: _count),
      Section.users => UsersPage(key: ValueKey(_user), api: api, selected: _user),
      Section.prices => PricesPage(api: api),
      Section.log => LogPage(api: api, openUser: _openUser),
    };
    final nav = _Nav(section: _section, counts: _counts, go: _go, session: widget.session);
    final page = Column(
      children: [
        if (_offline) const SizedBox(width: double.infinity, child: OfflineBar()),
        Expanded(child: body),
      ],
    );
    if (!wide) {
      return Scaffold(
        backgroundColor: _page,
        appBar: AppBar(title: Text(_section.label), backgroundColor: _page),
        drawer: Drawer(
          child: DecoratedBox(decoration: _soft, child: nav),
        ),
        body: page,
      );
    }
    return Scaffold(
      body: DecoratedBox(
        decoration: _soft,
        child: Row(
          children: [
            SizedBox(width: 244, child: nav),
            Expanded(
              child: Container(
                margin: const EdgeInsetsDirectional.fromSTEB(0, 10, 10, 10),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: _page,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: const [BoxShadow(color: Color(0x2615241C), blurRadius: 34, offset: Offset(0, 10))],
                ),
                child: Material(color: Colors.transparent, child: page),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

const _page = Color(0xFFF7F8F5);
const _soft = BoxDecoration(
  gradient: LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFFF6E9AE), Color(0xFFD5E6D9), Color(0xFFCFDFE9)],
  ),
);

class _Nav extends StatelessWidget {
  const _Nav({required this.section, required this.counts, required this.go, required this.session});
  final Section section;
  final Json? counts;
  final void Function(Section) go;
  final Session session;

  @override
  Widget build(BuildContext context) {
    final c = counts;
    final waiting = c?['pending_drivers'] as int? ?? 0;
    return Material(
      color: Colors.transparent,
      child: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 18, 22, 16),
                    child: Text(
                      'مشوار',
                      style: TextStyle(
                        fontFamily: 'ReemKufi',
                        fontSize: 34,
                        color: C.olive,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  for (final s in Section.values) _item(context, s, waiting),
                  if (c != null) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(26, 18, 22, 6),
                      child: Text(
                        'الآن',
                        style: TextStyle(color: Color(0xFF46544B), fontWeight: FontWeight.w600),
                      ),
                    ),
                    _now('على الطريق', c['active_rides'], const Color(0xFFA8481F)),
                    _now('سائقون متصلون', c['online_drivers'], const Color(0xFF1F7A45)),
                    _now('غير مدفوعة', c['unpaid_rides'], C.danger),
                  ],
                  const Spacer(),
                  const SizedBox(height: 14),
                  if (c != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Transform.rotate(
                        angle: -.015,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF6CF),
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: const [
                              BoxShadow(color: Color(0x1F15241C), blurRadius: 14, offset: Offset(0, 5)),
                            ],
                          ),
                          child: Text(
                            waiting == 0
                                ? 'لا طلبات سائقين بانتظارك'
                                : waiting == 1
                                ? 'طلب سائق واحد بانتظار قرارك'
                                : 'بانتظار قرارك $waiting من طلبات السائقين',
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, height: 1.5),
                          ),
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 14, 22, 12),
                    child: Row(
                      children: [
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(start: 4),
                            child: Text(
                              '${session.me?['full_name'] ?? ''}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        IconButton(onPressed: session.logout, tooltip: 'تسجيل الخروج', icon: const Icon(Icons.logout)),
                      ],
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

  Widget _now(String label, Object? n, Color color) => Padding(
    padding: const EdgeInsets.fromLTRB(26, 4, 26, 4),
    child: Row(
      spacing: 9,
      children: [
        CircleAvatar(radius: 5, backgroundColor: color),
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14.5))),
        Text('${n ?? 0}', style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );

  Widget _item(BuildContext context, Section s, int pending) {
    final on = s == section;
    final waiting = s == Section.drivers ? pending : 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
      child: ListTile(
        dense: true,
        minTileHeight: 46,
        selected: on,
        selectedTileColor: Colors.white,
        selectedColor: C.ink,
        iconColor: C.ink,
        textColor: C.ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        leading: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: on ? C.taxi : null, borderRadius: BorderRadius.circular(8)),
          child: Icon(s.icon, size: 20),
        ),
        title: Text(s.label, style: TextStyle(fontSize: 15.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
        trailing: waiting == 0
            ? null
            : Semantics(
                label: '$waiting بانتظار القرار',
                child: ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: C.ink,
                    child: Text(
                      '$waiting',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ),
                ),
              ),
        onTap: () {
          Scaffold.maybeOf(context)?.closeDrawer();
          go(s);
        },
      ),
    );
  }
}

/// List on one side and details on the other; on a narrow screen the details replace the list.
class ListAndDetail extends StatelessWidget {
  const ListAndDetail({
    super.key,
    required this.title,
    required this.list,
    required this.detail,
    required this.empty,
    required this.back,
    this.tools = const [],
  });
  final String title;
  final List<Widget> tools;
  final Widget list;
  final Widget? detail;
  final String empty;
  final VoidCallback back;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final side = box.maxWidth >= 820;
      final left = Material(
        color: Colors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [Heading(title), ...tools],
              ),
            ),
            const Divider(),
            Expanded(child: list),
          ],
        ),
      );
      if (!side) {
        if (detail == null) return left;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(onPressed: back, icon: const Icon(Icons.arrow_back), label: const Text('رجوع إلى القائمة')),
            Expanded(child: detail!),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(width: 400, child: left),
          const VerticalDivider(width: 1, color: C.line),
          Expanded(
            child: ColoredBox(
              color: const Color(0xFFF7F8F5),
              child:
                  detail ??
                  Center(
                    child: Text(empty, style: const TextStyle(color: C.muted, fontSize: 16)),
                  ),
            ),
          ),
        ],
      );
    },
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: C.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (title != null)
          Text(
            title!,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: C.olive),
          ),
        ...children,
      ],
    ),
  );
}

/// Asks for a written reason. Returns null when the admin goes back.
Future<String?> askReason(BuildContext context, String title, String button) {
  final text = TextEditingController();
  final form = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: Form(
          key: form,
          child: TextFormField(
            controller: text,
            autofocus: true,
            minLines: 3,
            maxLines: 5,
            maxLength: 1000,
            decoration: const InputDecoration(labelText: 'السبب (يصل إلى المستخدم)', alignLabelWithHint: true),
            validator: (v) => (v ?? '').trim().length < 3 ? 'اكتب السبب' : null,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع')),
        TextButton(
          onPressed: () => form.currentState!.validate() ? Navigator.pop(context, text.text.trim()) : null,
          child: Text(button, style: const TextStyle(color: C.danger)),
        ),
      ],
    ),
  );
}
