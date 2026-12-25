
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../session.dart';
import '../theme.dart';
import '../widgets.dart';

/// Kinds known to the backend, in the order they are asked for.
const photoKinds = {
  'personal': ('صورة شخصية', 'وجهك واضح، بدون نظارة شمسية'),
  'national_id': ('بطاقة الهوية', 'الوجه الذي عليه الرقم والصورة'),
  'license': ('رخصة القيادة', 'الرقم وتاريخ الانتهاء ظاهران'),
};

typedef PickPhoto = Future<Uint8List?> Function(ImageSource source);

/// The phone makes the photo smaller before it is sent (UC-02 5b).
Future<Uint8List?> pickPhoto(ImageSource source) async {
  final file = await ImagePicker().pickImage(source: source, maxWidth: 1800, maxHeight: 1800, imageQuality: 85);
  return file?.readAsBytes();
}

/// The photos of a pending application: what was sent, what is missing, and sending each one.
class DriverPhotos extends StatefulWidget {
  const DriverPhotos({super.key, required this.session, this.pick = pickPhoto});
  final Session session;
  final PickPhoto pick;
  @override
  State<DriverPhotos> createState() => _DriverPhotosState();
}

class _DriverPhotosState extends State<DriverPhotos> {
  /// What was sent in this visit. The server never gives a photo back to the driver's phone.
  final _sent = <String, Uint8List>{};
  String? _busy;

  Future<void> _add(String kind) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('التقاط صورة'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('اختيار من الصور'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    setState(() => _busy = kind);
    String? problem;
    try {
      final bytes = await widget.pick(source);
      if (bytes != null) {
        await widget.session.sendDriverPhoto(kind, bytes);
        _sent[kind] = bytes;
      }
    } on ApiError catch (e) {
      problem = e.text;
    } on PlatformException {
      problem = 'لم نتمكن من فتح الكاميرا أو الصور. اسمح لمشوار بذلك من إعدادات الهاتف.';
    }
    if (!mounted) return;
    setState(() => _busy = null);
    if (problem != null) toast(context, problem);
  }

  @override
  Widget build(BuildContext context) {
    final driver = widget.session.me!['driver'] as Json;
    final have = {for (final p in driver['photos'] as List) '${(p as Json)['kind']}'};
    final missing = {for (final k in driver['missing_photos'] as List) '$k'};
    return Column(
      spacing: 12,
      children: [
        for (final MapEntry(key: kind, value: (label, hint)) in photoKinds.entries)
          if (have.contains(kind) || missing.contains(kind)) _row(kind, label, hint, have.contains(kind)),
      ],
    );
  }

  Widget _row(String kind, String label, String hint, bool done) {
    final preview = _sent[kind];
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: done ? C.line : C.taxi, width: done ? 1 : 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _busy == null ? () => _add(kind) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            spacing: 14,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 74,
                  height: 56,
                  child: preview != null
                      ? Image.memory(preview, fit: BoxFit.cover, excludeFromSemantics: true)
                      : ColoredBox(
                          color: C.stone,
                          child: Icon(done ? Icons.check_rounded : Icons.add_a_photo_outlined, color: C.olive),
                        ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16.5)),
                    Text(
                      done ? 'وصلت' : hint,
                      style: TextStyle(color: done ? C.olive : C.muted, fontSize: 14.5, height: 1.5),
                    ),
                  ],
                ),
              ),
              if (_busy == kind)
                const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
              else
                Text(
                  done ? 'تغيير' : 'إضافة',
                  style: const TextStyle(color: C.olive, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
