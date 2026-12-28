import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app_state.dart';
import '../device.dart';
import '../widgets.dart';

/// Takes a photo of the car (or picks one on a PC) and keeps a copy in the
/// app's photo folder. Returns its path, or null.
Future<String?> takeCarPhoto(BuildContext context, String prefix) async {
  final picker = ImagePicker();
  final phone = !kIsWeb && (Platform.isAndroid || Platform.isIOS);
  XFile? f;
  try {
    f = await picker.pickImage(
        source: phone ? ImageSource.camera : ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 70);
  } catch (_) {
    // No camera (or no permission): choose a picture instead.
    try {
      f = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1600, maxHeight: 1600, imageQuality: 70);
    } catch (e) {
      if (context.mounted) toast(context, '$e');
      return null;
    }
  }
  if (f == null) return null;
  final dir = Directory(p.join(Device.overrideDir ?? (await getApplicationSupportDirectory()).path, 'photos'));
  await dir.create(recursive: true);
  final name = '${prefix}_${DateTime.now().millisecondsSinceEpoch}${p.extension(f.path).isEmpty ? '.jpg' : p.extension(f.path)}';
  final to = p.join(dir.path, name);
  await File(f.path).copy(to);
  return to;
}

/// A row of the car's photos, with a button to add one. Photos taken on
/// another device of the company show as missing here.
class PhotoStrip extends StatelessWidget {
  const PhotoStrip({super.key, required this.paths, this.onAdd, this.onRemove, required this.title});
  final String title;
  final List<String> paths;
  final VoidCallback? onAdd;
  final ValueChanged<String>? onRemove;

  void _view(BuildContext context, String path) => showDialog(
        context: context,
        builder: (ctx) => Dialog(
          child: Stack(children: [
            InteractiveViewer(child: Image.file(File(path), fit: BoxFit.contain)),
            Positioned(
              top: 4,
              right: 4,
              child: Row(children: [
                if (onRemove != null)
                  IconButton.filledTonal(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () {
                      Navigator.pop(ctx);
                      onRemove!(path);
                    },
                  ),
                IconButton.filledTonal(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
              ]),
            ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.photo_camera_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text('$title (${paths.length})', style: const TextStyle(fontWeight: FontWeight.bold))),
            if (onAdd != null)
              FilledButton.tonalIcon(onPressed: onAdd, icon: const Icon(Icons.add_a_photo_rounded), label: Text(tr('add_photo'))),
          ]),
          if (paths.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(tr('photos_hint'), style: TextStyle(color: cs.outline, fontSize: 12)),
            )
          else ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 88,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final path in paths)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: InkWell(
                      onTap: File(path).existsSync() ? () => _view(context, path) : null,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: File(path).existsSync()
                            ? Image.file(File(path), width: 88, height: 88, fit: BoxFit.cover)
                            : Container(
                                width: 88,
                                height: 88,
                                color: cs.surfaceContainerHighest,
                                alignment: Alignment.center,
                                child: Icon(Icons.image_not_supported_rounded, color: cs.outline),
                              ),
                      ),
                    ),
                  ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}
