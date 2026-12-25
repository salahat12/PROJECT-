import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'dashboard.dart';
import 'people.dart';

/// UC-18: prices are never edited. A new version is added, and rides keep the version they used.
class PricesPage extends StatelessWidget {
  const PricesPage({super.key, required this.api});
  final Api api;
  @override
  Widget build(BuildContext context) => Loader<List<dynamic>>(
    load: () async => await api.get('/admin/fare-settings/history') as List,
    builder: (context, rows, reload) {
      final list = rows.cast<Json>();
      return SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                const Heading('الأسعار', sub: 'السعر الجديد يسري على الطلبات الجديدة فقط'),
                if (list.isNotEmpty) Panel(title: 'السعر الحالي', children: _facts(list.first)),
                PriceForm(
                  key: ValueKey(list.firstOrNull?['fare_settings_id']),
                  api: api,
                  current: list.firstOrNull,
                  saved: reload,
                ),
                if (list.length > 1)
                  Panel(
                    title: 'النسخ السابقة',
                    children: [
                      for (final f in list.skip(1))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text('${money(f['base_fare'])} + ${money(f['price_per_km'])} لكل كم'),
                          subtitle: Text('العمولة ${percent(f['commission_rate'])}، ${when(f['created_at'])}'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  static String percent(dynamic v) {
    final p = double.parse('$v') * 100;
    return '${p == p.roundToDouble() ? p.round() : p.toStringAsFixed(2)}%';
  }

  List<Widget> _facts(Json f) => [
    Fact('الأجرة الأساسية', money(f['base_fare'])),
    Fact('سعر الكيلومتر', money(f['price_per_km'])),
    Fact('التقريب إلى أقرب', money(f['rounding_step'])),
    Fact('العمولة', percent(f['commission_rate'])),
    if (f['note'] != null)
      Directionality(
        textDirection: RegExp('[\u0600-\u06FF]').hasMatch('${f['note']}') ? TextDirection.rtl : TextDirection.ltr,
        child: Text('${f['note']}', style: const TextStyle(color: C.muted, height: 1.6)),
      ),
  ];
}

class PriceForm extends StatefulWidget {
  const PriceForm({super.key, required this.api, required this.current, required this.saved});
  final Api api;
  final Json? current;
  final VoidCallback saved;
  @override
  State<PriceForm> createState() => _PriceFormState();
}

class _PriceFormState extends State<PriceForm> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _c = {
    'base_fare': TextEditingController(text: '${widget.current?['base_fare'] ?? ''}'),
    'price_per_km': TextEditingController(text: '${widget.current?['price_per_km'] ?? ''}'),
    'rounding_step': TextEditingController(text: '${widget.current?['rounding_step'] ?? '0.10'}'),
    'commission': TextEditingController(
      text: widget.current == null ? '0' : PricesPage.percent(widget.current!['commission_rate']).replaceAll('%', ''),
    ),
    'note': TextEditingController(),
  };

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(String k) => double.tryParse(_c[k]!.text.trim());

  /// The same formula as the backend (FR-35). Shown to the admin as an example only.
  String _example(double factor) {
    final base = _n('base_fare');
    final perKm = _n('price_per_km');
    final step = _n('rounding_step');
    if (base == null || perKm == null || step == null || step <= 0) return '؟';
    final steps = ((base + 3 * perKm * factor) / step + 1e-9 + .5).floor();
    return money((steps * step).toStringAsFixed(2));
  }

  Widget _field(String key, String label, bool Function(double) ok, String help) => SizedBox(
    width: 230,
    child: TextFormField(
      controller: _c[key],
      textDirection: TextDirection.ltr,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      onChanged: (_) => setState(() {}),
      validator: (_) {
        final n = _n(key);
        final two = RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(_c[key]!.text.trim());
        return n != null && two && ok(n) ? null : help;
      },
    ),
  );

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('اعتماد الأسعار الجديدة؟'),
        content: Text(
          'رحلة 3 كم تصبح ${_example(1)}، وبالسيارة المريحة ${_example(1.3)}. يسري السعر فوراً على كل طلب جديد.',
          style: const TextStyle(height: 1.7),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('اعتماد الأسعار')),
        ],
      ),
    );
    if (!(sure ?? false)) return;
    final note = _c['note']!.text.trim();
    await widget.api.post('/admin/fare-settings', {
      'base_fare': _c['base_fare']!.text.trim(),
      'price_per_km': _c['price_per_km']!.text.trim(),
      'rounding_step': _c['rounding_step']!.text.trim(),
      'commission_rate': (_n('commission')! / 100).toStringAsFixed(4),
      if (note.isNotEmpty) 'note': note,
    });
    if (mounted) toast(context, 'اعتُمدت الأسعار الجديدة.');
    widget.saved();
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Panel(
      title: 'أسعار جديدة',
      children: [
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          runSpacing: 14,
          children: [
            _field('base_fare', 'الأجرة الأساسية (₪)', (n) => n >= 0 && n < 1000, 'رقم مثل 5.00'),
            _field('price_per_km', 'سعر الكيلومتر (₪)', (n) => n > 0 && n < 1000, 'رقم أكبر من صفر'),
            _field('rounding_step', 'التقريب (₪)', (n) => n > 0 && n <= 10, 'رقم مثل 0.10'),
            _field('commission', 'العمولة (%)', (n) => n >= 0 && n < 100, 'من 0 إلى 99'),
          ],
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: _c['note'],
          maxLength: 500,
          decoration: const InputDecoration(labelText: 'ملاحظة (اختياري): من وافق ولماذا'),
        ),
        Text(
          'مثال، رحلة 3 كم: ${_example(1)}، وبالسيارة المريحة ${_example(1.3)}',
          style: const TextStyle(fontSize: 15.5),
        ),
        const SizedBox(height: 8),
        ActionButton(label: 'اعتماد أسعار جديدة', onPressed: _save),
      ],
    ),
  );
}
