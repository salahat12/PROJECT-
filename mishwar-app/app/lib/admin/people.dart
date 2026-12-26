import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import '../screens/driver_photos.dart' show photoKinds;
import 'dashboard.dart';
import 'photos.dart';

String when(dynamic v) {
  final t = DateTime.parse('$v').toLocal();
  return '${day(t)} ${clock(t)}';
}

/// UC-15.
class DriversPage extends StatefulWidget {
  const DriversPage({super.key, required this.api, required this.changed});
  final Api api;
  final VoidCallback changed;
  @override
  State<DriversPage> createState() => _DriversPageState();
}

class _DriversPageState extends State<DriversPage> {
  String _status = 'pending';
  List<Json>? _rows;
  String? _error;
  int? _open;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final mine = ++_request;
    try {
      final list = await widget.api.get('/admin/drivers?status=$_status') as List;
      if (mine != _request) return;
      _rows = list.cast<Json>();
      _error = null;
    } on ApiError catch (e) {
      if (mine != _request) return;
      _error = e.text;
    }
    if (mounted) setState(() {});
  }

  /// Sent as a warning, so it reaches the driver and stays in the action log (FR-90).
  Future<void> _askAgain(int id, String kind) async {
    await widget.api.post('/admin/users/$id/actions', {
      'action': 'warning',
      'reason': 'نحتاج صورة أوضح: ${photoKinds[kind]!.$1}. غيّرها من شاشة طلب الانضمام.',
    });
    if (mounted) toast(context, 'وصل السائق إشعار بطلب صورة أوضح.');
  }

  Future<void> _decide(int id, {String? reason}) async {
    try {
      await widget.api.post(
        '/admin/drivers/$id/${reason == null ? 'approve' : 'reject'}',
        reason == null ? null : {'reason': reason},
      );
      if (mounted) {
        toast(context, reason == null ? 'تمت الموافقة، ووصل السائق إشعار.' : 'رُفض الطلب، ووصل السائق السبب.');
      }
    } finally {
      _open = null;
      await _load();
      widget.changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final open = rows?.where((r) => r['user_id'] == _open).firstOrNull;
    return ListAndDetail(
      title: 'طلبات السائقين',
      empty: 'اختر طلباً لمراجعته',
      back: () => setState(() => _open = null),
      tools: [
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'pending', label: Text('بانتظار القرار')),
            ButtonSegment(value: 'approved', label: Text('مقبولة')),
            ButtonSegment(value: 'rejected', label: Text('مرفوضة')),
          ],
          selected: {_status},
          onSelectionChanged: (s) {
            setState(() {
              _status = s.first;
              _rows = null;
              _open = null;
            });
            _load();
          },
        ),
      ],
      list: rows == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
          : rows.isEmpty
          ? Center(
              child: Text(
                _status == 'pending' ? 'لا توجد طلبات بانتظار القرار.' : 'لا توجد طلبات هنا.',
                style: const TextStyle(color: C.muted),
              ),
            )
          : ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, i) => ListTile(
                selected: rows[i]['user_id'] == _open,
                selectedTileColor: C.stone,
                selectedColor: C.ink,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                title: Text('${rows[i]['full_name']}'),
                subtitle: Text(
                  '${rows[i]['vehicle']?['make_model'] ?? ''}'
                  '${_status == 'pending' && (rows[i]['missing_photos'] as List).isNotEmpty ? '، صور ناقصة' : ''}'
                  '\nقُدّم ${when(rows[i]['created_at'])}',
                ),
                onTap: () => setState(() => _open = rows[i]['user_id'] as int),
              ),
            ),
      detail: open == null ? null : _detail(open),
    );
  }

  Widget _detail(Json r) {
    final v = r['vehicle'] as Json?;
    final id = r['user_id'] as int;
    final missing = (r['missing_photos'] as List).isNotEmpty;
    return SingleChildScrollView(
      key: ValueKey(id),
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Heading('${r['full_name']}', sub: 'قُدّم ${when(r['created_at'])}'),
          Panel(
            title: 'الهوية والرخصة',
            children: [
              Fact('الهاتف', ltr(r['phone'])),
              Fact('رقم الهوية', '${r['national_id']}'),
              Fact('رقم الرخصة', ltr(r['license_number'])),
              Fact('انتهاء الرخصة', day(DateTime.parse('${r['license_expiry']}'))),
            ],
          ),
          PhotosPanel(
            api: widget.api,
            driverId: id,
            data: r,
            pending: _status == 'pending',
            askAgain: _status == 'pending' ? (kind) => _askAgain(id, kind) : null,
          ),
          if (v != null)
            Panel(
              title: 'السيارة',
              children: [
                Fact('الفئة', v['vehicle_type_id'] == 1 ? 'سيارة 4 ركاب' : 'سيارة مريحة 4 ركاب'),
                Fact('النوع والموديل', '${v['make_model']}'),
                Fact('رقم اللوحة', ltr(v['plate_number'])),
                if (v['color'] != null) Fact('اللون', '${v['color']}'),
              ],
            ),
          if (_status == 'pending') ...[
            if (missing)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: const Color(0xFFFFF6D6), borderRadius: BorderRadius.circular(14)),
                child: const Text(
                  'الموافقة تتاح بعد وصول كل الصور. يضيفها السائق من التطبيق.',
                  style: TextStyle(height: 1.6),
                ),
              ),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: ActionButton(label: 'الموافقة على السائق', onPressed: missing ? null : () => _decide(id)),
                ),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: ActionButton(
                      label: 'رفض الطلب',
                      kind: Kind.danger,
                      onPressed: () async {
                        final reason = await askReason(context, 'رفض طلب ${r['full_name']}', 'رفض الطلب');
                        if (reason != null) await _decide(id, reason: reason);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

const _accountWords = {'active': 'فعّال', 'suspended': 'موقوف مؤقتاً', 'blocked': 'محظور'};
const _verifyWords = {'pending': 'قيد المراجعة', 'approved': 'مقبول', 'rejected': 'مرفوض'};
const actionWords = {
  'warning': 'تنبيه',
  'suspension': 'إيقاف مؤقت',
  'block': 'حظر دائم',
  'lift': 'إعادة تفعيل',
  'driver_approved': 'قبول سائق',
  'driver_rejected': 'رفض سائق',
  'fare_settings': 'أسعار جديدة',
};

/// UC-17: search, open an account, and act on it.
class UsersPage extends StatefulWidget {
  const UsersPage({super.key, required this.api, this.selected});
  final Api api;
  final int? selected;
  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  final _q = TextEditingController();
  Timer? _wait;
  String? _role;
  List<Json>? _rows;
  String? _error;
  late int? _open = widget.selected;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _wait?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final mine = ++_request;
    try {
      final q = Uri.encodeQueryComponent(_q.text.trim());
      final list = await widget.api.get('/admin/users?q=$q${_role == null ? '' : '&role=$_role'}') as List;
      if (mine != _request) return;
      _rows = list.cast<Json>();
      _error = null;
    } on ApiError catch (e) {
      if (mine != _request) return;
      _error = e.text;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return ListAndDetail(
      title: 'الحسابات',
      empty: 'اختر حساباً لعرض تفاصيله',
      back: () => setState(() => _open = null),
      tools: [
        TextField(
          controller: _q,
          decoration: const InputDecoration(labelText: 'الاسم أو رقم الهاتف', prefixIcon: Icon(Icons.search)),
          onChanged: (_) {
            _wait?.cancel();
            _wait = Timer(const Duration(milliseconds: 350), _load);
          },
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final (value, label) in const [(null, 'الكل'), ('passenger', 'الركاب'), ('driver', 'السائقون')])
              ChoiceChip(
                label: Text(label),
                selected: _role == value,
                showCheckmark: false,
                selectedColor: C.taxi,
                onSelected: (_) {
                  setState(() => _role = value);
                  _load();
                },
              ),
          ],
        ),
      ],
      list: rows == null
          ? Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!))
          : rows.isEmpty
          ? const Center(
              child: Text('لم نجد حسابات مطابقة.', style: TextStyle(color: C.muted)),
            )
          : ListView.separated(
              itemCount: rows.length,
              separatorBuilder: (_, _) => const Divider(),
              itemBuilder: (context, i) {
                final u = rows[i];
                final ok = u['status'] == 'active';
                return ListTile(
                  selected: u['user_id'] == _open,
                  selectedTileColor: C.stone,
                  selectedColor: C.ink,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                  title: Text('${u['full_name']}'),
                  subtitle: Text('${u['role'] == 'driver' ? 'سائق' : 'راكب'}، ${ltr(u['phone'])}'),
                  trailing: ok
                      ? null
                      : Text(
                          _accountWords[u['status']]!,
                          style: const TextStyle(color: C.danger, fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                  onTap: () => setState(() => _open = u['user_id'] as int),
                );
              },
            ),
      detail: _open == null ? null : UserDetail(key: ValueKey(_open), api: widget.api, id: _open!, changed: _load),
    );
  }
}

class UserDetail extends StatelessWidget {
  const UserDetail({super.key, required this.api, required this.id, required this.changed});
  final Api api;
  final int id;
  final VoidCallback changed;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () async => await api.get('/admin/users/$id') as Json,
    builder: (context, u, reload) => _body(context, u, () {
      reload();
      changed();
    }),
  );

  Future<void> _act(BuildContext context, Json u, String action, VoidCallback done) async {
    DateTime? end;
    if (action == 'suspension') {
      final now = DateTime.now();
      final d = await showDatePicker(
        context: context,
        helpText: 'آخر يوم في الإيقاف',
        firstDate: DateTime(now.year, now.month, now.day),
        lastDate: DateTime(now.year + 1, now.month, now.day),
        initialDate: now.add(const Duration(days: 7)),
      );
      if (d == null || !context.mounted) return;
      end = DateTime(d.year, d.month, d.day, 23, 59, 59);
    }
    final reason = await askReason(
      context,
      '${actionWords[action]}: ${u['full_name']}${end == null ? '' : ' حتى نهاية ${day(end)}'}',
      actionWords[action]!,
    );
    if (reason == null) return;
    await api.post('/admin/users/$id/actions', {
      'action': action,
      'reason': reason,
      if (end != null) 'end_at': end.toUtc().toIso8601String(),
    });
    if (context.mounted) toast(context, 'تم، ووصل المستخدم إشعار.');
    done();
  }

  Widget _body(BuildContext context, Json u, VoidCallback done) {
    final driver = u['driver'] as Json?;
    final vehicle = driver?['vehicle'] as Json?;
    final actions = (u['actions'] as List).cast<Json>();
    final active = u['status'] == 'active';
    Widget button(String action, Kind kind) => SizedBox(
      width: 190,
      child: ActionButton(label: actionWords[action]!, kind: kind, onPressed: () => _act(context, u, action, done)),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Heading('${u['full_name']}', sub: driver == null ? 'راكب' : 'سائق'),
          Panel(
            children: [
              Fact('حالة الحساب', _accountWords[u['status']]!),
              Fact('الهاتف', ltr(u['phone'])),
              Fact(
                'التقييم',
                u['avg_rating'] == null ? 'لا يوجد بعد' : '${u['avg_rating']} من 5 (${u['rating_count']})',
              ),
              Fact('عدد الرحلات', '${u['ride_count']}'),
              Fact('تاريخ التسجيل', when(u['created_at'])),
            ],
          ),
          if (driver != null)
            Panel(
              title: 'بيانات السائق',
              children: [
                Fact('الطلب', _verifyWords[driver['verification_status']]!),
                if (driver['rejection_reason'] != null) Fact('سبب الرفض', '${driver['rejection_reason']}'),
                Fact('الاتصال', u['is_online'] == true ? 'متصل الآن' : 'غير متصل'),
                Fact('رقم الهوية', '${u['national_id']}'),
                Fact('رقم الرخصة', ltr(u['license_number'])),
                Fact('انتهاء الرخصة', day(DateTime.parse('${driver['license_expiry']}'))),
                if (vehicle != null) Fact('السيارة', '${vehicle['make_model']}، لوحة ${ltr(vehicle['plate_number'])}'),
              ],
            ),
          if (driver != null)
            PhotosPanel(api: api, driverId: id, data: driver, pending: driver['verification_status'] == 'pending'),
          Panel(
            title: 'إجراء على الحساب',
            children: [
              if (u['active_ride_id'] != null)
                Text(
                  'المستخدم في الرحلة ${u['active_ride_id']} الآن. الإيقاف والحظر متاحان بعد انتهائها.',
                  style: const TextStyle(color: C.muted, height: 1.6),
                ),
              const SizedBox(height: 2),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  button('warning', Kind.outline),
                  if (active) button('suspension', Kind.danger),
                  if (u['status'] != 'blocked') button('block', Kind.danger),
                  if (!active) button('lift', Kind.olive),
                ],
              ),
            ],
          ),
          if (actions.isNotEmpty)
            Panel(
              title: 'الإجراءات السابقة',
              children: [
                for (final a in actions)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${actionWords[a['action']]}${a['end_at'] == null ? '' : ' حتى ${when(a['end_at'])}'}'),
                    subtitle: Text('${a['reason']}\n${a['admin_name']}، ${when(a['created_at'])}'),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// FR-90: read-only.
class LogPage extends StatelessWidget {
  const LogPage({super.key, required this.api, required this.openUser});
  final Api api;
  final void Function(int) openUser;
  @override
  Widget build(BuildContext context) => Loader<List<dynamic>>(
    load: () async => await api.get('/admin/audit') as List,
    builder: (context, rows, reload) => ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                const Heading('سجل الإجراءات', sub: 'كل ما فعله المشرفون، الأحدث أولاً. لا يمكن تعديله.'),
                Panel(
                  children: [
                    if (rows.isEmpty) const Text('لا توجد إجراءات بعد.', style: TextStyle(color: C.muted)),
                    for (final r in rows.cast<Json>())
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          [
                            actionWords[r['kind']] ?? '${r['kind']}',
                            if (r['target_name'] != null) '${r['target_name']}',
                          ].join(': '),
                        ),
                        subtitle: Text(
                          [
                            if (r['kind'] == 'fare_settings')
                              'النسخة ${r['target_id']}'
                            else if (r['detail'] != null)
                              '${r['detail']}',
                            '${r['admin_name']}، ${when(r['at'])}',
                          ].join('\n'),
                        ),
                        trailing: r['target_name'] == null
                            ? null
                            : TextButton(
                                onPressed: () => openUser(r['target_id'] as int),
                                child: const Text('فتح الحساب'),
                              ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
