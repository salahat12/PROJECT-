import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../server.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets.dart';

class Logo extends StatelessWidget {
  const Logo({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(30, 6, 30, 14),
    decoration: BoxDecoration(
      color: C.taxi,
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [BoxShadow(color: Color(0xFF7A6410), offset: Offset(0, 6))],
    ),
    child: const Text(
      'مشوار',
      style: TextStyle(fontFamily: 'ReemKufi', fontSize: 46, fontWeight: FontWeight.w700, color: C.ink, height: 1.35),
    ),
  );
}

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key, this.error, required this.retry, this.api});
  final String? error;
  final Api? api;
  final VoidCallback retry;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.olive,
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 28,
          children: [
            const Logo(),
            if (error == null)
              const CircularProgressIndicator(color: C.taxi)
            else ...[
              Text(
                error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 16),
              ),
              ActionButton(label: 'حاول مرة أخرى', onPressed: () async => retry()),
              if (testBuild && api != null) ServerButton(api!, color: Colors.white, onChanged: retry),
            ],
          ],
        ),
      ),
    ),
  );
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});
  final Session session;
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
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
    if (!_form.currentState!.validate()) return;
    await widget.session.login(_phone.text, _password.text);
  }

  void _open(Widget page) => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: C.olive,
    body: CustomScrollView(
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Column(
            children: [
              const Expanded(
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 44),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      spacing: 26,
                      children: [
                        Logo(),
                        Text('مشاويرك في رام الله والبيرة', style: TextStyle(color: Colors.white, fontSize: 17)),
                      ],
                    ),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                ),
                child: SafeArea(
                  top: false,
                  child: Form(
                    key: _form,
                    child: AutofillGroup(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 14,
                        children: [
                          const Heading('أهلاً بك', sub: 'سجّل الدخول برقم هاتفك'),
                          if (widget.session.notice != null)
                            Text(widget.session.notice!, style: const TextStyle(color: C.danger, fontSize: 15)),
                          PhoneField(_phone),
                          PasswordField(_password, onDone: _login),
                          ActionButton(label: 'تسجيل الدخول', onPressed: _login),
                          const Text(
                            'جديد على مشوار؟',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: C.muted),
                          ),
                          Row(
                            spacing: 10,
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _open(RegisterScreen(session: widget.session, driver: false)),
                                  child: const Text('حساب راكب'),
                                ),
                              ),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _open(RegisterScreen(session: widget.session, driver: true)),
                                  child: const Text('التقديم كسائق'),
                                ),
                              ),
                            ],
                          ),
                          if (testBuild) ServerButton(widget.session.api),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

String? required(String? v) => (v ?? '').trim().isEmpty ? 'هذا الحقل مطلوب' : null;

class PhoneField extends StatelessWidget {
  const PhoneField(this.controller, {super.key});
  final TextEditingController controller;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    keyboardType: TextInputType.phone,
    textDirection: TextDirection.ltr,
    autofillHints: const [AutofillHints.telephoneNumber],
    textInputAction: TextInputAction.next,
    decoration: const InputDecoration(
      labelText: 'رقم الهاتف',
      hintText: '059 123 4567',
      hintTextDirection: TextDirection.ltr,
    ),
    validator: (v) {
      final digits = (v ?? '').replaceAll(RegExp(r'[\s\-()]'), '');
      return RegExp(r'^(\+970|\+972|00970|00972|0)5[69]\d{7}$').hasMatch(digits) ? null : 'اكتب رقماً مثل 0591234567';
    },
  );
}

class PasswordField extends StatefulWidget {
  const PasswordField(
    this.controller, {
    super.key,
    this.isNew = false,
    this.label = 'كلمة المرور',
    this.same,
    this.onDone,
  });
  final TextEditingController controller;
  final TextEditingController? same;
  final bool isNew;
  final String label;
  final VoidCallback? onDone;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _hidden = true;
  @override
  Widget build(BuildContext context) => TextFormField(
    controller: widget.controller,
    obscureText: _hidden,
    textDirection: TextDirection.ltr,
    autofillHints: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
    onFieldSubmitted: (_) => widget.onDone?.call(),
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.isNew && widget.same == null ? '8 خانات على الأقل، أحرف إنجليزية وأرقام' : null,
      suffixIcon: IconButton(
        tooltip: _hidden ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
        icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
        onPressed: () => setState(() => _hidden = !_hidden),
      ),
    ),
    validator: (v) {
      final t = v ?? '';
      if (widget.same != null) return t == widget.same!.text ? null : 'كلمتا المرور غير متطابقتين';
      if (!widget.isNew) return required(v);
      return t.length >= 8 && t.contains(RegExp('[A-Za-z]')) && t.contains(RegExp(r'\d'))
          ? null
          : '8 خانات على الأقل، أحرف إنجليزية وأرقام';
    },
  );
}

/// Passenger account (UC-01) or driver application (UC-02).
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key, required this.session, required this.driver});
  final Session session;
  final bool driver;
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _c = {
    for (final k in ['name', 'phone', 'pass', 'pass2', 'nid', 'lic', 'plate', 'model', 'color', 'expiry'])
      k: TextEditingController(),
  };
  DateTime? _expiry;
  int _type = 1;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String _t(String k) => _c[k]!.text.trim();

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    await widget.session.register(widget.driver ? 'driver' : 'passenger', {
      'full_name': _t('name'),
      'phone': _t('phone'),
      'password': _c['pass']!.text,
      'password_confirm': _c['pass2']!.text,
      if (widget.driver) ...{
        'national_id': _t('nid'),
        'license_number': _t('lic'),
        'license_expiry': _expiry!.toIso8601String().substring(0, 10),
        'vehicle_type_id': _type,
        'plate_number': _t('plate'),
        'make_model': _t('model'),
        if (_t('color').isNotEmpty) 'color': _t('color'),
      },
    });
  }

  Widget _field(String key, String label, {TextInputType? type, String? Function(String?)? check, bool ltr = false}) =>
      TextFormField(
        controller: _c[key],
        keyboardType: type,
        textDirection: ltr ? TextDirection.ltr : null,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(labelText: label),
        validator: check ?? required,
      );

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: DateTime(now.year + 15),
      initialDate: _expiry ?? DateTime(now.year + 1, now.month, now.day),
    );
    if (d == null) return;
    setState(() {
      _expiry = d;
      _c['expiry']!.text = day(d);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.driver ? 'التقديم كسائق' : 'حساب راكب')),
    body: SafeArea(
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (widget.driver)
                const Text(
                  'بعد هذه البيانات تضيف صورتك وصورة رخصتك، ثم يراجع المشرف الطلب. لا يمكنك استقبال الرحلات قبل الموافقة.',
                  style: TextStyle(color: C.muted, fontSize: 15, height: 1.6),
                ),
              _field('name', 'الاسم الكامل', check: (v) => (v ?? '').trim().length < 2 ? 'اكتب اسمك الكامل' : null),
              PhoneField(_c['phone']!),
              PasswordField(_c['pass']!, isNew: true),
              PasswordField(_c['pass2']!, isNew: true, label: 'تأكيد كلمة المرور', same: _c['pass']),
              if (widget.driver) ...[
                const Heading('الهوية والرخصة'),
                _field(
                  'nid',
                  'رقم الهوية',
                  type: TextInputType.number,
                  ltr: true,
                  check: (v) => RegExp(r'^\d{9}$').hasMatch((v ?? '').trim()) ? null : 'رقم الهوية 9 أرقام',
                ),
                _field(
                  'lic',
                  'رقم رخصة القيادة',
                  ltr: true,
                  check: (v) => (v ?? '').trim().length < 3 ? 'اكتب رقم الرخصة' : null,
                ),
                TextFormField(
                  controller: _c['expiry'],
                  readOnly: true,
                  onTap: _pickDate,
                  validator: required,
                  decoration: const InputDecoration(
                    labelText: 'تاريخ انتهاء الرخصة',
                    suffixIcon: Icon(Icons.calendar_today_outlined),
                  ),
                ),
                const Heading('السيارة'),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment(value: 1, label: Text('سيارة 4 ركاب')),
                    ButtonSegment(value: 2, label: Text('سيارة مريحة')),
                  ],
                  selected: {_type},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _type = s.first),
                ),
                _field(
                  'model',
                  'النوع والموديل',
                  check: (v) => (v ?? '').trim().length < 2 ? 'مثال: سكودا أوكتافيا' : null,
                ),
                _field(
                  'plate',
                  'رقم اللوحة',
                  ltr: true,
                  check: (v) => (v ?? '').trim().length < 3 ? 'اكتب رقم اللوحة' : null,
                ),
                _field('color', 'اللون (اختياري)', check: (_) => null),
              ],
              ActionButton(label: widget.driver ? 'إرسال الطلب' : 'إنشاء الحساب', onPressed: _submit),
            ],
          ),
        ),
      ),
    ),
  );
}

class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key, required this.session});
  final Session session;

  void _open(BuildContext context, Widget page) {
    Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final me = session.me;
    if (me == null) return const SizedBox.shrink();
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Person(me, detail: '${me['rating_count']} تقييم'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('رحلاتي'),
              onTap: () => _open(context, HistoryScreen(session: session)),
            ),
            ListTile(
              leading: const Icon(Icons.notifications_outlined),
              title: const Text('الإشعارات'),
              onTap: () => _open(context, NotificationsScreen(session: session)),
            ),
            ListTile(
              leading: const Icon(Icons.star_outline_rounded),
              title: const Text('التقييمات التي وصلتني'),
              onTap: () => _open(context, ReviewsScreen(session: session)),
            ),
            const Spacer(),
            ListTile(
              leading: const Icon(Icons.logout, color: C.danger),
              title: const Text('تسجيل الخروج', style: TextStyle(color: C.danger)),
              onTap: session.logout,
            ),
          ],
        ),
      ),
    );
  }
}

Widget _empty(String text) => Center(
  child: Padding(
    padding: const EdgeInsets.all(32),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(color: C.muted, fontSize: 16, height: 1.6),
    ),
  ),
);

/// UC-13.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.session});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('رحلاتي')),
    body: Loader<List<Ride>>(
      load: () async => [for (final j in await session.api.get('/rides') as List) Ride(j as Json)],
      builder: (context, rides, reload) => rides.isEmpty
          ? _empty('لا توجد رحلات بعد. ستظهر رحلاتك هنا بعد أول مشوار.')
          : ListView.separated(
              itemCount: rides.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, i) {
                final r = rides[i];
                final canRate =
                    r.completedAt != null && DateTime.now().difference(r.completedAt!) < const Duration(hours: 24);
                return Padding(
                  padding: const EdgeInsets.fromLTRB(12, 14, 20, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${day(r.requestedAt)}، ${clock(r.requestedAt)}',
                              style: const TextStyle(color: C.muted, fontSize: 14),
                            ),
                            Text(r.fare, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5)),
                          ],
                        ),
                      ),
                      RouteLines(r.pickup.label, r.dropoff.label),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                r.status == RideStatus.completed
                                    ? (r.paid ? 'انتهت، مدفوعة' : 'انتهت، الدفع غير مؤكد')
                                    : r.status.label,
                                style: TextStyle(color: r.status == RideStatus.completed ? C.olive : C.muted),
                              ),
                            ),
                            if (canRate)
                              TextButton(
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => RateScreen(session: session, ride: r),
                                  ),
                                ),
                                child: const Text('قيّم الرحلة'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    ),
  );
}

/// UC-12.
class RateScreen extends StatefulWidget {
  const RateScreen({super.key, required this.session, required this.ride});
  final Session session;
  final Ride ride;
  @override
  State<RateScreen> createState() => _RateScreenState();
}

class _RateScreenState extends State<RateScreen> {
  final _comment = TextEditingController();
  int _stars = 0;
  static const _words = ['اختر عدد النجوم', 'سيئة', 'مقبولة', 'جيدة', 'جيدة جداً', 'ممتازة'];

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final nav = Navigator.of(context);
    try {
      await widget.session.api.post('/rides/${widget.ride.id}/ratings', {'stars': _stars, 'comment': _comment.text});
    } on ApiError catch (e) {
      if (e.code != 'ALREADY_RATED' && e.code != 'RATING_CLOSED') rethrow;
      if (mounted) toast(context, e.text);
      nav.pop();
      return;
    }
    if (mounted) toast(context, 'شكراً، وصل تقييمك.');
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final other = widget.session.isDriver ? widget.ride.passenger : widget.ride.driver!;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('تخطي')),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              const Center(
                child: CircleAvatar(
                  radius: 48,
                  backgroundColor: Color(0xFFC9D6C6),
                  child: Icon(Icons.person, size: 56, color: C.olive2),
                ),
              ),
              Text(
                'كيف كانت رحلتك مع ${other['full_name']}؟',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700, height: 1.5),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 1; i <= 5; i++)
                    IconButton(
                      tooltip: '$i من 5',
                      iconSize: 44,
                      padding: const EdgeInsets.all(4),
                      isSelected: i <= _stars,
                      icon: Icon(Icons.star_rounded, color: i <= _stars ? C.taxi : C.line),
                      onPressed: () => setState(() => _stars = i),
                    ),
                ],
              ),
              Text(
                _words[_stars],
                textAlign: TextAlign.center,
                style: const TextStyle(color: C.olive, fontWeight: FontWeight.w700, fontSize: 17),
              ),
              TextField(
                controller: _comment,
                maxLength: 200,
                minLines: 4,
                maxLines: 6,
                decoration: const InputDecoration(labelText: 'أضف تعليقاً (اختياري)', alignLabelWithHint: true),
              ),
              ActionButton(label: 'إرسال التقييم', kind: Kind.olive, onPressed: _stars == 0 ? null : _send),
              const Text(
                'يمكنك التقييم لاحقاً من سجل الرحلات خلال 24 ساعة',
                textAlign: TextAlign.center,
                style: TextStyle(color: C.muted, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, required this.session});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('الإشعارات')),
    body: Loader<List<dynamic>>(
      load: () async {
        final list = await session.api.get('/notifications') as List;
        if (list.any((n) => n['is_read'] == false)) await session.api.post('/notifications/read-all');
        return list;
      },
      builder: (context, list, reload) => list.isEmpty
          ? _empty('لا توجد إشعارات.')
          : ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, i) {
                final n = list[i] as Json;
                final t = DateTime.parse('${n['created_at']}').toLocal();
                return ListTile(
                  title: Text(
                    '${n['title']}',
                    style: TextStyle(fontWeight: n['is_read'] == true ? FontWeight.w500 : FontWeight.w700),
                  ),
                  subtitle: Text('${n['body']}\n${day(t)}، ${clock(t)}'),
                );
              },
            ),
    ),
  );
}

class ReviewsScreen extends StatelessWidget {
  const ReviewsScreen({super.key, required this.session});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('التقييمات التي وصلتني')),
    body: Loader<List<dynamic>>(
      load: () async => await session.api.get('/me/ratings') as List,
      builder: (context, list, reload) => list.isEmpty
          ? _empty('لم يصلك أي تقييم بعد.')
          : ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, i) {
                final r = list[i] as Json;
                return ListTile(
                  title: Text('${r['stars']} من 5'),
                  subtitle: Text(
                    '${r['comment'] ?? 'بدون تعليق'}\n${day(DateTime.parse('${r['created_at']}').toLocal())}',
                  ),
                  leading: const Icon(Icons.star_rounded, color: C.taxi, size: 30),
                );
              },
            ),
    ),
  );
}
