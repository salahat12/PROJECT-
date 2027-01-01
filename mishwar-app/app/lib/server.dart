import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'theme.dart';
import 'widgets.dart';

/// Builds for testing on real phones (--dart-define=TEST_BUILD=true) let the tester type the address
/// of the computer that runs the backend, because it changes with the Wi-Fi network. Other builds
/// use API_URL only and never show this.
const testBuild = bool.fromEnvironment('TEST_BUILD');

const _storage = FlutterSecureStorage();
const _key = 'server';

Future<Api> openApi() async => Api(base: (testBuild ? await _storage.read(key: _key) : null) ?? apiUrl);

/// "192.168.1.10" becomes "http://192.168.1.10:8000/api/v1". Null if it is not an address.
String? serverBase(String typed) {
  var s = typed.trim().replaceAll(RegExp(r'[٫،,]'), '.');
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  final plain = !s.contains('://');
  final uri = Uri.tryParse(plain ? 'http://$s' : s);
  if (uri == null || !RegExp(r'^[A-Za-z0-9.\-]+$').hasMatch(uri.host) || !['http', 'https'].contains(uri.scheme)) {
    return null;
  }
  final port = uri.hasPort ? ':${uri.port}' : (plain ? ':8000' : '');
  return '${uri.scheme}://${uri.host}$port/api/v1';
}

class ServerButton extends StatefulWidget {
  const ServerButton(this.api, {super.key, this.color = C.muted, this.onChanged});
  final Api api;
  final Color color;
  final VoidCallback? onChanged;
  @override
  State<ServerButton> createState() => _ServerButtonState();
}

class _ServerButtonState extends State<ServerButton> {
  Future<void> _open() async {
    final base = await showDialog<String>(context: context, builder: (_) => _ServerDialog(widget.api.base));
    if (base == null || !mounted) return;
    setState(() => widget.api.base = base);
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _open,
    style: TextButton.styleFrom(foregroundColor: widget.color),
    child: Text('نسخة تجريبية. السيرفر: \u2066${Uri.parse(widget.api.base).host}\u2069'),
  );
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog(this.current);
  final String current;
  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  late final _address = TextEditingController(text: Uri.parse(widget.current).host);
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final base = serverBase(_address.text);
    if (base == null) return setState(() => _error = 'اكتب عنواناً مثل 192.168.1.10');
    setState(() => _error = null);
    try {
      await Api(base: base).get('/health');
    } on ApiError {
      if (mounted) setState(() => _error = 'لم نصل إلى السيرفر. تأكّد أنه يعمل وأن الهاتف على نفس شبكة الواي فاي.');
      return;
    }
    await _storage.write(key: _key, value: base);
    if (mounted) Navigator.pop(context, base);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('عنوان السيرفر'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        TextField(
          controller: _address,
          keyboardType: TextInputType.url,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          decoration: InputDecoration(labelText: 'عنوان الكمبيوتر', errorText: _error, errorMaxLines: 3),
        ),
        ActionButton(label: 'تجربة الاتصال وحفظ', onPressed: _save),
      ],
    ),
  );
}
