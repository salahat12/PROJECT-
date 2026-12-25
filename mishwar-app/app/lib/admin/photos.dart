import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../screens/driver_photos.dart' show photoKinds;
import '../theme.dart';
import '../widgets.dart';
import 'dashboard.dart';
import 'people.dart' show when;

/// UC-15 step 2: the photos of an application. They are read with the admin's session each time and
/// kept only in memory.
class PhotosPanel extends StatelessWidget {
  const PhotosPanel({super.key, required this.api, required this.driverId, required this.data, this.askAgain});
  final Api api;
  final int driverId;

  /// Holds `photos` and `missing_photos`.
  final Json data;

  /// Given while the application is pending.
  final Future<void> Function(String kind)? askAgain;

  @override
  Widget build(BuildContext context) {
    final photos = {for (final p in (data['photos'] as List).cast<Json>()) '${p['kind']}': p};
    final missing = {for (final k in data['missing_photos'] as List) '$k'};
    return Panel(
      title: 'الصور',
      children: [
        Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final MapEntry(key: kind, value: (label, _)) in photoKinds.entries)
              if (photos[kind] case final Json p)
                SizedBox(
                  width: 210,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      _Photo(
                        key: ValueKey('$driverId$kind${p['uploaded_at']}'),
                        label: label,
                        load: () => api.getBytes('/admin/drivers/$driverId/photos/$kind'),
                      ),
                      Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('وصلت ${when(p['uploaded_at'])}', style: const TextStyle(color: C.muted, fontSize: 14)),
                      if (askAgain != null)
                        SizedBox(
                          width: 210,
                          child: ActionButton(
                            label: 'اطلب صورة أوضح',
                            kind: Kind.outline,
                            onPressed: () => askAgain!(kind),
                          ),
                        ),
                    ],
                  ),
                )
              else if (missing.contains(kind))
                SizedBox(
                  width: 210,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Container(
                        height: 140,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: C.stone, borderRadius: BorderRadius.circular(12)),
                        child: const Icon(Icons.hide_image_outlined, color: C.muted, size: 34),
                      ),
                      Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                      const Text('لم تصل بعد', style: TextStyle(color: C.danger, fontSize: 14)),
                    ],
                  ),
                ),
          ],
        ),
      ],
    );
  }
}

class _Photo extends StatefulWidget {
  const _Photo({super.key, required this.label, required this.load});
  final String label;
  final Future<Uint8List> Function() load;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late Future<Uint8List> _bytes = widget.load();

  void _open(Uint8List bytes) => showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InteractiveViewer(maxScale: 6, child: Image.memory(bytes, semanticLabel: widget.label)),
          PositionedDirectional(
            top: 10,
            end: 10,
            child: IconButton.filled(
              tooltip: 'إغلاق الصورة',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 140,
    width: 210,
    child: Material(
      color: C.stone,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: FutureBuilder(
        future: _bytes,
        builder: (context, s) {
          if (s.hasError) {
            return TextButton(
              onPressed: () => setState(() => _bytes = widget.load()),
              child: const Text('لم تُفتح الصورة. حاول مرة أخرى'),
            );
          }
          final bytes = s.data;
          if (bytes == null) return const Center(child: CircularProgressIndicator());
          return Semantics(
            button: true,
            label: 'تكبير ${widget.label}',
            child: InkWell(
              onTap: () => _open(bytes),
              child: Ink.image(image: MemoryImage(bytes), fit: BoxFit.cover),
            ),
          );
        },
      ),
    ),
  );
}
