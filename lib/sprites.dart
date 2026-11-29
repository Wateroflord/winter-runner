import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// Свои спрайты вместо нарисованных кодом (необязательно).
///
/// Положи PNG в assets/sprites/ и опиши их в assets/sprites/sprites.json:
/// {
///   "run":   {"file": "run.png",   "frames": 6, "fps": 12},
///   "jump":  {"file": "jump.png",  "frames": 1},
///   "slide": {"file": "slide.png", "frames": 2},
///   "snowman": {"file": "snowman.png"}, "tallSnowman": {...}, "ice": {...}, "log": {...},
///   "crow":  {"file": "crow.png", "frames": 4, "fps": 10},
///   "flake": {"file": "flake.png"}
/// }
/// Кадры анимации — в одну строку слева направо, все одного размера.
/// Спрайт растягивается на размер объекта в игре, пиксели остаются чёткими.
class SpriteSheet {
  final ui.Image image;
  final int frames;
  final double fps;
  SpriteSheet(this.image, this.frames, this.fps);

  double get frameW => image.width / frames;

  /// Прямоугольник кадра в картинке для момента [t] (секунды).
  ui.Rect frameAt(double t) {
    final i = frames <= 1 ? 0 : (t * fps).floor() % frames;
    return ui.Rect.fromLTWH(i * frameW, 0, frameW, image.height.toDouble());
  }
}

class Sprites {
  final Map<String, SpriteSheet> sheets;
  const Sprites(this.sheets);
  static const none = Sprites({});

  SpriteSheet? operator [](String id) => sheets[id];

  static Future<Sprites> load() async {
    try {
      final raw = await rootBundle.loadString('assets/sprites/sprites.json');
      final j = jsonDecode(raw) as Map<String, dynamic>;
      final out = <String, SpriteSheet>{};
      for (final e in j.entries) {
        final m = e.value;
        if (m is! Map || m['file'] == null) continue;
        try {
          final bytes = await rootBundle.load('assets/sprites/${m['file']}');
          final codec = await ui.instantiateImageCodec(bytes.buffer.asUint8List());
          final img = (await codec.getNextFrame()).image;
          out[e.key] = SpriteSheet(img, ((m['frames'] as num?) ?? 1).toInt().clamp(1, 64), ((m['fps'] as num?) ?? 10).toDouble());
        } catch (_) {}
      }
      return Sprites(out);
    } catch (_) {
      return none; // своих спрайтов нет — рисуем кодом
    }
  }
}
