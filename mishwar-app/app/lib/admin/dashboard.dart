import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../screens/account.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets.dart';
import 'people.dart';
import 'prices.dart';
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
  Section _section = Section.trips;
  int? _user;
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
      Section.trips => TripsPage(api: api, counts: _counts, openUser: _openUser),
      Section.drivers => DriversPage(api: api, changed: _count),
      Section.users => UsersPage(key: ValueKey(_user), api: api, selected: _user),
      Section.prices => PricesPage(api: api),
      Section.log => LogPage(api: api, openUser: _openUser),
    };
    final nav = _Nav(section: _section, counts: _counts, go: _go, session: widget.session);
    return Scaffold(
      appBar: wide ? null : AppBar(title: Text(_section.label)),
      drawer: wide ? null : Drawer(backgroundColor: C.olive, child: nav),
      body: Row(
        children: [
          if (wide) SizedBox(width: 236, child: nav),
          Expanded(
            child: Column(
              children: [
                if (_offline) const SizedBox(width: double.infinity, child: OfflineBar()),
                Expanded(child: body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Nav extends StatelessWidget {
  const _Nav({required this.section, required this.counts, required this.go, required this.session});
  final Section section;
  final Json? counts;
  final void Function(Section) go;
  final Session session;

  @override
  Widget build(BuildContext context) => Material(
    color: C.olive,
    child: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(22, 22, 22, 26),
            child: Text(
              'مشوار',
              style: TextStyle(fontFamily: 'ReemKufi', fontSize: 34, color: C.taxi, fontWeight: FontWeight.w700),
            ),
          ),
          for (final s in Section.values) _item(context, s),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Text('${session.me?['full_name'] ?? ''}', style: const TextStyle(color: Color(0xFFD4E2D9))),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                alignment: AlignmentDirectional.centerStart,
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: session.logout,
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل الخروج'),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _item(BuildContext context, Section s) {
    final on = s == section;
    final waiting = s == Section.drivers ? (counts?['pending_drivers'] as int? ?? 0) : 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: ListTile(
        selected: on,
        selectedTileColor: C.taxi,
        selectedColor: C.ink,
        iconColor: Colors.white,
        textColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Icon(s.icon),
        title: Text(s.label, style: TextStyle(fontSize: 15.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
        trailing: waiting == 0
            ? null
            : Semantics(
                label: '$waiting بانتظار القرار',
                child: ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: on ? C.ink : C.taxi,
                    child: Text(
                      '$waiting',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: on ? Colors.white : C.ink),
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
      final left = Column(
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
