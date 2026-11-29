import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'engine.dart';
import 'sprites.dart';

/// Рисует мир: небо с северным сиянием, горы и ёлки (параллакс), снег, игрока и препятствия.
/// Всё — «пиксельно», без сглаживания. Свои спрайты (sprites.dart) подменяют нарисованные кодом.
class WorldPainter extends CustomPainter {
  final World w;
  final Skin skin;
  final Sprites sprites;
  final double time; // для анимаций (идёт и на паузе меню)
  WorldPainter(this.w, this.skin, this.sprites, this.time);

  static const viewH = 360.0;
  late double s, groundY;
  final _p = Paint()..isAntiAlias = false;

  double sx(double x) => x * s;
  double sy(double y) => groundY - y * s;

  void _rect(Canvas c, double x, double y, double ww, double hh, Color col) {
    _p.color = col;
    c.drawRect(Rect.fromLTWH(sx(x), sy(y + hh), ww * s, hh * s), _p);
  }

  /// Только герой (превью в магазине): [scale] — сколько точек экрана в единице мира.
  void paintPlayerOnly(Canvas canvas, Size size, double scale) {
    s = scale;
    groundY = size.height - 2;
    _player(canvas);
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Видно не меньше 720 единиц вперёд, даже в узком окне, — иначе не успеть среагировать.
    s = math.min(size.height / viewH, size.width / 720);
    groundY = size.height * 0.8;
    _sky(canvas, size);
    _mountains(canvas, size);
    _pines(canvas, size, parallax: 0.22, spacing: 58, scale: 0.55, color: const Color(0xFF16284A), snow: const Color(0xFF3B5683), seed: 3);
    _pines(canvas, size, parallax: 0.48, spacing: 130, scale: 1.0, color: const Color(0xFF0F1E38), snow: const Color(0xFFB8CDE8), seed: 11);
    _ground(canvas, size);
    for (final p in w.pickups) {
      if (!p.taken) _pickup(canvas, p);
    }
    for (final o in w.obstacles) {
      _obstacle(canvas, o);
    }
    _player(canvas);
    _snowfall(canvas, size);
  }

  // ───── фон ─────

  void _sky(Canvas c, Size size) {
    final rect = Offset.zero & size;
    c.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF070E22), Color(0xFF13234A), Color(0xFF2A4677)],
          stops: [0, 0.55, 0.85],
        ).createShader(rect),
    );
    // Звёзды.
    final star = Paint()..isAntiAlias = false;
    for (var i = 0; i < 70; i++) {
      final x = ((i * 137.5 + 31) % 997) / 997 * size.width;
      final y = ((i * 71.3 + 17) % 499) / 499 * groundY * 0.55;
      final tw = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(time * (1.5 + i % 5 * 0.4) + i));
      star.color = Colors.white.withValues(alpha: tw * 0.8);
      final d = (i % 7 == 0 ? 2.0 : 1.0) * s;
      c.drawRect(Rect.fromLTWH(x, y, d, d), star);
    }
    // Луна.
    final moon = Offset(size.width * 0.82, groundY * 0.18);
    c.drawCircle(moon, 26 * s, Paint()..color = const Color(0x22C8EEFF));
    c.drawCircle(moon, 16 * s, Paint()..color = const Color(0xFFEAF2FF));
    c.drawCircle(moon + Offset(5 * s, -3 * s), 13 * s, Paint()..color = const Color(0xFFCFE2F7));
    // Северное сияние.
    for (var band = 0; band < 3; band++) {
      final path = Path();
      final baseY = groundY * (0.22 + band * 0.07);
      path.moveTo(0, baseY);
      for (var x = 0.0; x <= size.width; x += 12) {
        final yy = baseY + math.sin(x / size.width * 5 + time * 0.35 + band) * 18 * s + math.sin(x / 90 + time * 0.8) * 5 * s;
        path.lineTo(x, yy);
      }
      path.lineTo(size.width, baseY + 46 * s);
      path.lineTo(0, baseY + 46 * s);
      path.close();
      final col = [const Color(0xFF5EE6A8), const Color(0xFF7FD8FF), const Color(0xFFB57BFF)][band];
      c.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [col.withValues(alpha: 0.0), col.withValues(alpha: 0.16), col.withValues(alpha: 0.0)],
          ).createShader(Rect.fromLTWH(0, baseY - 20 * s, size.width, 80 * s)),
      );
    }
  }

  double _ridge(double x, int seed) =>
      math.sin(x * 0.011 + seed) * 0.5 + math.sin(x * 0.023 + seed * 2) * 0.3 + math.sin(x * 0.051 + seed * 3) * 0.2;

  void _mountains(Canvas c, Size size) {
    final off = w.dist * 0.06;
    final path = Path()..moveTo(0, groundY);
    final snow = Path();
    for (var x = 0.0; x <= size.width + 8; x += 8) {
      final wx = x / s + off;
      final h = 95 + _ridge(wx, 5) * 55;
      final y = sy(h);
      path.lineTo(x, y);
      if (h > 110) {
        snow.addRect(Rect.fromLTWH(x, y, 8, (h - 110) * s * 0.9));
      }
    }
    path.lineTo(size.width, groundY);
    path.close();
    c.drawPath(path, Paint()..color = const Color(0xFF24395F));
    c.drawPath(snow, Paint()..color = const Color(0xFF8FA9CF));
  }

  void _pines(Canvas c, Size size,
      {required double parallax, required double spacing, required double scale, required Color color, required Color snow, required int seed}) {
    final off = w.dist * parallax;
    final first = (off / spacing).floor() - 1;
    final last = ((off + size.width / s) / spacing).ceil() + 1;
    for (var i = first; i <= last; i++) {
      final jitter = ((i * 9301 + seed * 49297) % 233280) / 233280.0;
      final x = i * spacing - off + jitter * spacing * 0.6;
      final h = (60 + jitter * 50) * scale;
      _pine(c, x, h, color, snow);
    }
  }

  void _pine(Canvas c, double x, double h, Color color, Color snow) {
    // Ёлка из трёх ярусов, ступеньками (пиксельно).
    final trunk = h * 0.12;
    _rect(c, x - 2, 0, 4, trunk, const Color(0xFF2A1C16));
    for (var tier = 0; tier < 3; tier++) {
      final base = trunk + tier * h * 0.26;
      final wdt = h * (0.62 - tier * 0.16);
      for (var step = 0; step < 4; step++) {
        final ww = wdt * (1 - step * 0.24);
        _rect(c, x - ww / 2, base + step * h * 0.08, ww, h * 0.085, color);
      }
      _rect(c, x - wdt * 0.38, base + h * 0.08, wdt * 0.76, h * 0.025, snow);
    }
    _rect(c, x - h * 0.05, trunk + h * 0.78 + h * 0.08 * 2, h * 0.1, h * 0.06, snow);
  }

  void _ground(Canvas c, Size size) {
    _p.color = const Color(0xFFDDE9F8);
    c.drawRect(Rect.fromLTWH(0, groundY, size.width, size.height - groundY), _p);
    _p.color = const Color(0xFFFFFFFF);
    c.drawRect(Rect.fromLTWH(0, groundY, size.width, 3 * s), _p);
    // Следы и бугорки снега едут со скоростью мира.
    final off = w.dist % 64;
    _p.color = const Color(0xFFB8CDE8);
    for (var x = -off; x < size.width / s + 64; x += 64) {
      c.drawRect(Rect.fromLTWH(sx(x), groundY + 10 * s, 18 * s, 2 * s), _p);
      c.drawRect(Rect.fromLTWH(sx(x + 34), groundY + 22 * s, 10 * s, 2 * s), _p);
    }
    _p.color = const Color(0xFFA6BEDF);
    final off2 = w.dist % 150;
    for (var x = -off2; x < size.width / s + 150; x += 150) {
      c.drawRect(Rect.fromLTWH(sx(x + 70), groundY + 38 * s, 26 * s, 3 * s), _p);
    }
  }

  void _snowfall(Canvas c, Size size) {
    final p = Paint()..isAntiAlias = false;
    for (var i = 0; i < 90; i++) {
      final speed = 30.0 + (i % 5) * 14;
      final drift = math.sin(time * 0.9 + i) * 14;
      final x = ((i * 97.0 + 13) - time * (20 + w.speed * 0.25) * (0.4 + (i % 3) * 0.3)) % (size.width + 40) - 20 + drift;
      final y = ((i * 53.0 + time * speed) % (size.height + 20)) - 10;
      final d = (i % 4 == 0 ? 3.0 : 2.0) * s * 0.7;
      p.color = Colors.white.withValues(alpha: i % 3 == 0 ? 0.9 : 0.55);
      c.drawRect(Rect.fromLTWH(x, y, d, d), p);
    }
  }

  // ───── игрок ─────

  static const _run1 = [
    '.....hh......',
    '....HHHH.....',
    '...HHHHHH....',
    '...hhhhhhh...',
    '...SSSSSSS...',
    '...SSSSSES...',
    '...SSSSSSS...',
    '..FFFFFFFFF..',
    'FFF.CCCCCC...',
    '.F..CCCCCCG..',
    '...CCCCCCCG..',
    '..GCCCCCCC...',
    '..G.CCCCCC...',
    '....CCCCCC...',
    '....LLLLLL...',
    '....LL..LL...',
    '...LL....LL..',
    '...LL....LL..',
    '..LL......LL.',
    '..BB......BB.',
    '.BBB.....BBB.',
    '.............',
  ];
  static const _run2 = [
    '.....hh......',
    '....HHHH.....',
    '...HHHHHH....',
    '...hhhhhhh...',
    '...SSSSSSS...',
    '...SSSSSES...',
    '...SSSSSSS...',
    '.FFFFFFFFFF..',
    'FF..CCCCCC...',
    '....CCCCCCG..',
    '...GCCCCCCG..',
    '...GCCCCCC...',
    '....CCCCCC...',
    '....CCCCCC...',
    '....LLLLLL...',
    '.....LLLL....',
    '.....LL.LL...',
    '....LL..LL...',
    '....LL..LL...',
    '....BB..BB...',
    '...BBB.BBB...',
    '.............',
  ];
  static const _jump = [
    '.....hh......',
    '....HHHH.....',
    '...HHHHHH....',
    '...hhhhhhh...',
    '...SSSSSSS...',
    '...SSSSSES...',
    '...SSSSSSS...',
    '.FFFFFFFFFF..',
    'F...CCCCCCGG.',
    '...GCCCCCC...',
    '..GGCCCCCC...',
    '....CCCCCC...',
    '....CCCCCC...',
    '....LLLLLL...',
    '...LLL..LLL..',
    '...LL....LL..',
    '...BB....BB..',
    '..BBB...BBB..',
    '.............',
    '.............',
    '.............',
    '.............',
  ];
  static const _slide = [
    '...HHHHHH....',
    '...hhhhhhh...',
    '...SSSSSES...',
    'FFFFFFFFFFF..',
    '.F.CCCCCCCG..',
    '...CCCCCCCC..',
    '..LLLLLLLLLL.',
    '.LLL....LLL..',
    '.BBB....BBBB.',
    '.............',
    '.............',
  ];

  void _player(Canvas c) {
    final box = w.playerBox;
    // Щит — светящийся пузырь.
    if (w.shield || w.invulnLeft > 0) {
      final blink = w.invulnLeft > 0 && (time * 12).floor().isEven;
      if (!blink) {
        c.drawCircle(
          Offset(sx(box.x + box.w / 2), sy(box.y + box.h / 2)),
          34 * s,
          Paint()..color = const Color(0x557FD8FF),
        );
      }
    }
    // Свои спрайты.
    final id = w.sliding ? 'slide' : (w.onGround ? 'run' : 'jump');
    final sheet = sprites[id];
    if (sheet != null) {
      c.drawImageRect(sheet.image, sheet.frameAt(time), Rect.fromLTWH(sx(box.x), sy(box.y + box.h), box.w * s, box.h * s),
          Paint()..filterQuality = FilterQuality.none);
      return;
    }
    final grid = w.sliding ? _slide : (!w.onGround ? _jump : ((w.dist / 34).floor().isEven ? _run1 : _run2));
    final colors = {
      'H': Color(skin.hat),
      'h': Color(skin.scarf),
      'S': const Color(0xFFF2C9A0),
      'E': const Color(0xFF14182E),
      'F': Color(skin.scarf),
      'C': Color(skin.coat),
      'G': Color(skin.scarf),
      'L': const Color(0xFF1C2440),
      'B': const Color(0xFF3A2A22),
    };
    const pix = 2.0; // размер «пикселя» спрайта в единицах мира
    final top = box.y + grid.length * pix;
    for (var r = 0; r < grid.length; r++) {
      final row = grid[r];
      for (var col = 0; col < row.length; col++) {
        final ch = row[col];
        final color = colors[ch];
        if (color == null) continue;
        _rect(c, box.x + col * pix, top - (r + 1) * pix, pix, pix, color);
      }
    }
  }

  // ───── препятствия ─────

  void _pixCircle(Canvas c, double cx, double cy, double r, Color col) {
    const pix = 2.0;
    for (var yy = -r; yy <= r; yy += pix) {
      final half = math.sqrt(math.max(0, r * r - yy * yy));
      final x0 = ((cx - half) / pix).round() * pix;
      final x1 = ((cx + half) / pix).round() * pix;
      _rect(c, x0, ((cy + yy) / pix).round() * pix, x1 - x0, pix, col);
    }
  }

  void _obstacle(Canvas c, Obstacle o) {
    final sheet = sprites[o.kind.name];
    if (sheet != null) {
      c.drawImageRect(sheet.image, sheet.frameAt(time), Rect.fromLTWH(sx(o.x), sy(o.y + o.h), o.w * s, o.h * s),
          Paint()..filterQuality = FilterQuality.none);
      return;
    }
    const white = Color(0xFFF4F8FF), shade = Color(0xFFB8CDE8);
    switch (o.kind) {
      case ObKind.snowman:
      case ObKind.tallSnowman:
        final tall = o.kind == ObKind.tallSnowman;
        final cx = o.x + o.w / 2;
        // Три шара по ширине препятствия: высота как раз равна его высоте (у большого — плюс цилиндр).
        final r1 = o.w / 2, r2 = o.w * 0.36, r3 = o.w * 0.26;
        final y1 = r1, y2 = r1 * 2 + r2 - 2, y3 = y2 + r2 + r3 - 2;
        _pixCircle(c, cx, y1, r1, shade);
        _pixCircle(c, cx - 1, y1 + 1, r1 - 2, white);
        _pixCircle(c, cx, y2, r2, shade);
        _pixCircle(c, cx - 1, y2 + 1, r2 - 2, white);
        _pixCircle(c, cx, y3, r3, shade);
        _pixCircle(c, cx - 1, y3 + 1, r3 - 1.5, white);
        // Глаза-угольки, морковка, пуговицы, руки-палки.
        _rect(c, cx - 5, y3 + 2, 2, 2, const Color(0xFF14182E));
        _rect(c, cx - 1, y3 + 2, 2, 2, const Color(0xFF14182E));
        _rect(c, cx - 10, y3 - 1, 8, 2, const Color(0xFFFF8A3D));
        _rect(c, cx - 1, y2 + 2, 2, 2, const Color(0xFF14182E));
        _rect(c, cx - 1, y2 - 4, 2, 2, const Color(0xFF14182E));
        _rect(c, cx - r2 - 10, y2 + 2, 10, 2, const Color(0xFF5A3A24));
        _rect(c, cx + r2, y2 + 4, 10, 2, const Color(0xFF5A3A24));
        if (tall) {
          // Цилиндр и шарф — «главный снеговик».
          _rect(c, cx - 9, y3 + r3 - 2, 18, 3, const Color(0xFF14182E));
          _rect(c, cx - 6, y3 + r3 + 1, 12, 9, const Color(0xFF14182E));
          _rect(c, cx - 6, y3 + r3 + 2, 12, 2, const Color(0xFFFF5A4E));
          _rect(c, cx - r2 + 2, y2 + r2 - 4, r2 * 2 - 4, 4, const Color(0xFFFF5A4E));
        }
      case ObKind.ice:
        // Ледяные шипы.
        final path = Path();
        final n = 3;
        for (var i = 0; i < n; i++) {
          final x0 = o.x + i * o.w / n;
          final h = o.h * (i == 1 ? 1.0 : 0.7);
          path.moveTo(sx(x0), sy(0));
          path.lineTo(sx(x0 + o.w / n / 2), sy(h));
          path.lineTo(sx(x0 + o.w / n), sy(0));
          path.close();
        }
        c.drawPath(path, Paint()..color = const Color(0xFF7FD8FF)..isAntiAlias = false);
        for (var i = 0; i < n; i++) {
          final x0 = o.x + i * o.w / n;
          final h = o.h * (i == 1 ? 1.0 : 0.7);
          _rect(c, x0 + o.w / n / 2 - 1, h * 0.35, 2, h * 0.45, const Color(0xFFE6F7FF));
        }
      case ObKind.log:
        _rect(c, o.x, 0, o.w, o.h - 4, const Color(0xFF6B4528));
        _rect(c, o.x, 4, o.w, 2, const Color(0xFF543520));
        _rect(c, o.x, 10, o.w, 2, const Color(0xFF543520));
        _pixCircle(c, o.x + o.w - 6, (o.h - 4) / 2, (o.h - 4) / 2, const Color(0xFFB08454));
        _pixCircle(c, o.x + o.w - 6, (o.h - 4) / 2, 3, const Color(0xFF6B4528));
        _rect(c, o.x - 2, o.h - 6, o.w + 2, 6, white);
        _rect(c, o.x + 6, o.h - 8, 10, 2, white);
      case ObKind.crow:
        final flap = math.sin(time * 18 + o.x * 0.05);
        final body = const Color(0xFF14182E);
        _rect(c, o.x + 4, o.y + 4, o.w - 10, o.h - 10, body);
        _rect(c, o.x, o.y + 6, 8, 6, body); // голова
        _rect(c, o.x - 6, o.y + 8, 6, 2, const Color(0xFFFFC46B)); // клюв
        _rect(c, o.x + 2, o.y + 10, 2, 2, const Color(0xFFFF5A4E)); // глаз
        _rect(c, o.x + o.w - 8, o.y + 8, 8, 4, body); // хвост
        // Крыло вверх-вниз.
        if (flap > 0) {
          _rect(c, o.x + 10, o.y + o.h - 6, 12, 6, body);
          _rect(c, o.x + 14, o.y + o.h, 8, 4, body);
        } else {
          _rect(c, o.x + 10, o.y, 12, 4, body);
          _rect(c, o.x + 14, o.y - 4, 8, 4, body);
        }
    }
  }

  // ───── снежинки и бонусы ─────

  void _pickup(Canvas c, Pickup p) {
    final bob = math.sin(time * 4 + p.x * 0.03) * 2;
    final y = p.y + bob;
    if (p.kind == PickKind.flake) {
      final sheet = sprites['flake'];
      if (sheet != null) {
        c.drawImageRect(sheet.image, sheet.frameAt(time), Rect.fromLTWH(sx(p.x - 8), sy(y + 8), 16 * s, 16 * s),
            Paint()..filterQuality = FilterQuality.none);
        return;
      }
      c.drawCircle(Offset(sx(p.x), sy(y)), 9 * s, Paint()..color = const Color(0x337FD8FF));
      const col = Color(0xFFEAF8FF);
      _rect(c, p.x - 1, y - 7, 2, 14, col);
      _rect(c, p.x - 7, y - 1, 14, 2, col);
      _rect(c, p.x - 5, y - 5, 2, 2, col);
      _rect(c, p.x + 3, y + 3, 2, 2, col);
      _rect(c, p.x - 5, y + 3, 2, 2, col);
      _rect(c, p.x + 3, y - 5, 2, 2, col);
      _rect(c, p.x - 1, y - 1, 2, 2, const Color(0xFF7FD8FF));
      return;
    }
    final glow = switch (p.kind) {
      PickKind.magnet => const Color(0xFFFF5A4E),
      PickKind.shield => const Color(0xFF7FD8FF),
      _ => const Color(0xFFFFD44D),
    };
    c.drawCircle(Offset(sx(p.x), sy(y)), (14 + math.sin(time * 6) * 2) * s, Paint()..color = glow.withValues(alpha: 0.28));
    c.drawCircle(Offset(sx(p.x), sy(y)), 11 * s, Paint()..color = const Color(0xFF13234A));
    final icon = switch (p.kind) {
      PickKind.magnet => '🧲',
      PickKind.shield => '🛡',
      _ => '×2',
    };
    final tp = TextPainter(
      text: TextSpan(text: icon, style: TextStyle(fontSize: 13 * s, fontWeight: FontWeight.w900, color: glow)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(sx(p.x) - tp.width / 2, sy(y) - tp.height / 2));
  }

  @override
  bool shouldRepaint(WorldPainter old) => true;
}
