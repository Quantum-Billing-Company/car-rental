import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';

const damageColors = {
  'ok': Color(0xFF2E7D32),
  'scratch': Color(0xFFF9A825),
  'dent': Color(0xFFEF6C00),
  'broken': Color(0xFFC62828),
  'missing': Color(0xFF6A1B9A),
};

/// The car from above, drawn simply: body, glass, lights and wheels.
class _CarPainter extends CustomPainter {
  const _CarPainter(this.color, this.line);
  final Color color, line;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final body = Paint()..color = color;
    final edge = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final glass = Paint()..color = line.withValues(alpha: 0.18);
    final tyre = Paint()..color = const Color(0xFF37474F);
    // Wheels, under the body.
    for (final (x, y) in [(0.13, 0.22), (0.87, 0.22), (0.13, 0.78), (0.87, 0.78)]) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(w * x, h * y), width: w * 0.1, height: h * 0.14),
              const Radius.circular(6)),
          tyre);
    }
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.17, h * 0.02, w * 0.66, h * 0.96), Radius.circular(w * 0.2));
    canvas.drawRRect(r, body);
    canvas.drawRRect(r, edge);
    // Windscreen, roof and rear glass.
    final front = Path()
      ..moveTo(w * 0.25, h * 0.33)
      ..lineTo(w * 0.75, h * 0.33)
      ..lineTo(w * 0.70, h * 0.24)
      ..lineTo(w * 0.30, h * 0.24)
      ..close();
    canvas.drawPath(front, glass);
    final rear = Path()
      ..moveTo(w * 0.27, h * 0.70)
      ..lineTo(w * 0.73, h * 0.70)
      ..lineTo(w * 0.69, h * 0.77)
      ..lineTo(w * 0.31, h * 0.77)
      ..close();
    canvas.drawPath(rear, glass);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTRB(w * 0.27, h * 0.35, w * 0.73, h * 0.68), const Radius.circular(8)),
        Paint()..color = line.withValues(alpha: 0.07));
    // Side windows.
    for (final x in [0.21, 0.79]) {
      canvas.drawLine(Offset(w * x, h * 0.34), Offset(w * x, h * 0.68),
          Paint()
            ..color = line.withValues(alpha: 0.25)
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round);
    }
    // Lights.
    final light = Paint()..color = const Color(0xFFFFE082);
    final brake = Paint()..color = const Color(0xFFEF9A9A);
    for (final x in [0.27, 0.73]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(w * x, h * 0.045), width: w * 0.1, height: h * 0.02), light);
      canvas.drawOval(Rect.fromCenter(center: Offset(w * x, h * 0.955), width: w * 0.1, height: h * 0.02), brake);
    }
    // Mirrors.
    for (final x in [0.13, 0.87]) {
      canvas.drawOval(Rect.fromCenter(center: Offset(w * x, h * 0.32), width: w * 0.08, height: h * 0.03), body);
      canvas.drawOval(Rect.fromCenter(center: Offset(w * x, h * 0.32), width: w * 0.08, height: h * 0.03), edge);
    }
  }

  @override
  bool shouldRepaint(_CarPainter old) => old.color != color || old.line != line;
}

/// The car's condition on a top-view drawing: a dot on each spot, green
/// when fine and coloured by the damage found. Tapping a dot sets it.
/// With [before], spots damaged since the car went out are ringed in red.
class DamageMap extends StatelessWidget {
  const DamageMap({super.key, required this.values, this.onChanged, this.before, this.height = 320});
  final Map<String, String> values;
  final ValueChanged<Map<String, String>>? onChanged;
  final Map<String, String>? before;
  final double height;

  Future<void> _choose(BuildContext context, String spot) async {
    final st = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(title: Text(tr('dmg_$spot'), style: const TextStyle(fontWeight: FontWeight.bold))),
          for (final s in damageStates)
            ListTile(
              leading: Icon(Icons.circle, color: damageColors[s]),
              title: Text(tr('dmg_$s')),
              selected: (values[spot] ?? 'ok') == s,
              onTap: () => Navigator.pop(ctx, s),
            ),
        ]),
      ),
    );
    if (st == null) return;
    final next = {...values};
    if (st == 'ok') {
      next.remove(spot);
    } else {
      next[spot] = st;
    }
    onChanged?.call(next);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final width = height * 0.5;
    return Center(
      child: SizedBox(
        width: width + 40,
        height: height,
        child: LayoutBuilder(builder: (context, c) {
          final w = c.maxWidth - 40, h = c.maxHeight;
          return Stack(clipBehavior: Clip.none, children: [
            Positioned(
              left: 20,
              top: 0,
              width: w,
              height: h,
              child: CustomPaint(painter: _CarPainter(cs.surfaceContainerHighest, cs.outline)),
            ),
            for (final e in damagePoints.entries)
              Positioned(
                left: 20 + e.value.$1 * w - 13,
                top: e.value.$2 * h - 13,
                child: Tooltip(
                  message: tr('dmg_${e.key}'),
                  child: GestureDetector(
                    onTap: onChanged == null ? null : () => _choose(context, e.key),
                    child: Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: damageColors[values[e.key] ?? 'ok']!.withValues(alpha: values.containsKey(e.key) ? 1 : 0.35),
                        border: Border.all(
                          color: before != null && values.containsKey(e.key) && before![e.key] != values[e.key]
                              ? const Color(0xFFC62828)
                              : Colors.white,
                          width: before != null && values.containsKey(e.key) && before![e.key] != values[e.key] ? 3 : 2,
                        ),
                      ),
                      child: values.containsKey(e.key)
                          ? Text(tr('dmg_${values[e.key]}').characters.first,
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))
                          : null,
                    ),
                  ),
                ),
              ),
          ]);
        }),
      ),
    );
  }
}

/// The damage map with its list of findings and the check items, in a card.
class ConditionCard extends StatelessWidget {
  const ConditionCard({
    super.key,
    required this.title,
    required this.values,
    this.onChanged,
    this.before,
  });
  final String title;
  final Map<String, String> values;
  final ValueChanged<Map<String, String>>? onChanged;
  final Map<String, String>? before;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final spots = [for (final p in damagePoints.keys) if (values.containsKey(p)) p];
    final missing = [for (final i in checkItems) if (values['item_$i'] == 'missing') i];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.car_crash_rounded, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.bold))),
            if (onChanged != null && values.isNotEmpty)
              TextButton(onPressed: () => onChanged!({}), child: Text(tr('all_ok'))),
          ]),
          if (onChanged != null) Text(tr('damage_hint'), style: TextStyle(fontSize: 12, color: cs.outline)),
          const SizedBox(height: 8),
          DamageMap(values: values, onChanged: onChanged, before: before),
          const SizedBox(height: 8),
          if (spots.isEmpty && onChanged == null) Text(tr('no_damage'), textAlign: TextAlign.center),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final p in spots)
              Chip(
                visualDensity: VisualDensity.compact,
                avatar: Icon(Icons.circle, size: 12, color: damageColors[values[p]]),
                side: before != null && before![p] != values[p] ? const BorderSide(color: Color(0xFFC62828), width: 2) : null,
                label: Text('${tr('dmg_$p')}: ${tr('dmg_${values[p]}')}', style: const TextStyle(fontSize: 12)),
              ),
          ]),
          const Divider(),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final i in checkItems)
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(tr('chk_$i'), style: const TextStyle(fontSize: 12)),
                selected: values['item_$i'] != 'missing',
                selectedColor: const Color(0xFF2E7D32).withValues(alpha: 0.15),
                checkmarkColor: const Color(0xFF2E7D32),
                onSelected: onChanged == null
                    ? null
                    : (on) {
                        final next = {...values};
                        if (on) {
                          next.remove('item_$i');
                        } else {
                          next['item_$i'] = 'missing';
                        }
                        onChanged!(next);
                      },
              ),
          ]),
          if (onChanged == null && missing.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${tr('missing_items')}: ${missing.map((i) => tr('chk_$i')).join('، ')}',
                  style: TextStyle(color: cs.error, fontSize: 12)),
            ),
        ]),
      ),
    );
  }
}
