import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'engine.dart';
import 'sprites.dart';

/// Рисует мир: небо с северным сиянием, горы и ёлки (параллакс), снег, игрока и препятствия.
/// Всё — «пиксельно», без сглаживания. Свои спрайты (sprites.dart) подменяют нарисованные кодом.
/// Призрак друга в «Забеге дня»: имя и высоты каждые 0,1 с.
class Ghost {
  final String name;
  final List<int> samples;
  const Ghost(this.name, this.samples);
}

/// Цвета зоны.
class _Pal {
  final List<Color> sky;
  final Color far, farSnow, pineFar, pineFarSnow, pineNear, pineNearSnow, ground, groundMark;
  final bool stars, aurora;
  const _Pal(this.sky, this.far, this.farSnow, this.pineFar, this.pineFarSnow, this.pineNear, this.pineNearSnow, this.ground,
      this.groundMark, {this.stars = true, this.aurora = true});
}

const _palettes = {
  Zone.forest: _Pal([Color(0xFF070E22), Color(0xFF13234A), Color(0xFF2A4677)], Color(0xFF24395F), Color(0xFF8FA9CF),
      Color(0xFF16284A), Color(0xFF3B5683), Color(0xFF0F1E38), Color(0xFFB8CDE8), Color(0xFFDDE9F8), Color(0xFFB8CDE8)),
  Zone.cave: _Pal([Color(0xFF07060F), Color(0xFF151127), Color(0xFF2A2347)], Color(0xFF221C3A), Color(0xFF4F7BB0),
      Color(0xFF1A1630), Color(0xFF5A86C2), Color(0xFF110E22), Color(0xFF7FD8FF), Color(0xFFBFD4F0), Color(0xFF8FB2DE),
      stars: false, aurora: false),
  Zone.mountains: _Pal([Color(0xFF1B2450), Color(0xFF6A4C8C), Color(0xFFF29E7C)], Color(0xFF4B3F73), Color(0xFFF4E4EC),
      Color(0xFF3A3560), Color(0xFFE9D7E6), Color(0xFF2A2548), Color(0xFFFFFFFF), Color(0xFFF4F1F8), Color(0xFFD9CDE6),
      stars: true, aurora: false),
};

class WorldPainter extends CustomPainter {
  final World w;
  final Skin skin;
  final Sprites sprites;
  final double time; // для анимаций (идёт и на паузе меню)
  final List<Ghost> ghosts;
  WorldPainter(this.w, this.skin, this.sprites, this.time, {this.ghosts = const []});

  _Pal get pal => _palettes[w.zone]!;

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
    final pl = pal;
    _sky(canvas, size);
    _mountains(canvas, size);
    if (w.zone == Zone.cave) {
      _stalagmites(canvas, size, 0.22, 70, 0.6, pl.pineFar, pl.pineFarSnow, 5);
      _stalagmites(canvas, size, 0.48, 150, 1.0, pl.pineNear, pl.pineNearSnow, 13);
      _stalactites(canvas, size);
    } else {
      _pines(canvas, size, parallax: 0.22, spacing: 58, scale: 0.55, color: pl.pineFar, snow: pl.pineFarSnow, seed: 3);
      _pines(canvas, size, parallax: 0.48, spacing: w.zone == Zone.mountains ? 220 : 130, scale: 1.0, color: pl.pineNear, snow: pl.pineNearSnow, seed: 11);
    }
    _ground(canvas, size);
    if (w.inBoss) _boss(canvas);
    for (final p in w.pickups) {
      if (!p.taken) _pickup(canvas, p);
    }
    for (final o in w.obstacles) {
      _obstacle(canvas, o);
    }
    for (final g in ghosts) {
      _ghost(canvas, g);
    }
    _player(canvas);
    if (w.zone != Zone.cave) _snowfall(canvas, size);
  }

  // ───── фон ─────

  void _sky(Canvas c, Size size) {
    final rect = Offset.zero & size;
    c.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: pal.sky,
          stops: const [0, 0.55, 0.85],
        ).createShader(rect),
    );
    if (!pal.stars) return;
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
    if (w.zone == Zone.mountains) {
      // Рассвет: низкое солнце.
      final sun = Offset(size.width * 0.78, groundY * 0.62);
      c.drawCircle(sun, 60 * s, Paint()..color = const Color(0x33FFD9A0));
      c.drawCircle(sun, 30 * s, Paint()..color = const Color(0xFFFFE2B0));
      return;
    }
    // Луна.
    final moon = Offset(size.width * 0.82, groundY * 0.18);
    c.drawCircle(moon, 26 * s, Paint()..color = const Color(0x22C8EEFF));
    c.drawCircle(moon, 16 * s, Paint()..color = const Color(0xFFEAF2FF));
    c.drawCircle(moon + Offset(5 * s, -3 * s), 13 * s, Paint()..color = const Color(0xFFCFE2F7));
    if (!pal.aurora) return;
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
      final h = (w.zone == Zone.mountains ? 150 : 95) + _ridge(wx, 5) * (w.zone == Zone.mountains ? 80 : 55);
      final y = sy(h);
      path.lineTo(x, y);
      final snowLine = w.zone == Zone.mountains ? 160 : 110;
      if (h > snowLine) {
        snow.addRect(Rect.fromLTWH(x, y, 8, (h - snowLine) * s * 0.9));
      }
    }
    path.lineTo(size.width, groundY);
    path.close();
    c.drawPath(path, Paint()..color = pal.far);
    c.drawPath(snow, Paint()..color = pal.farSnow);
  }

  /// Пещера: сталагмиты (вместо ёлок) и сосульки сверху.
  void _stalagmites(Canvas c, Size size, double parallax, double spacing, double scale, Color color, Color glow, int seed) {
    final off = w.dist * parallax;
    final first = (off / spacing).floor() - 1;
    final last = ((off + size.width / s) / spacing).ceil() + 1;
    for (var i = first; i <= last; i++) {
      final j = ((i * 9301 + seed * 49297) % 233280) / 233280.0;
      final x = i * spacing - off + j * spacing * 0.6;
      final h = (50 + j * 70) * scale;
      final wd = h * 0.42;
      for (var step = 0; step < 6; step++) {
        final ww = wd * (1 - step / 6);
        _rect(c, x - ww / 2, step * h / 6, ww, h / 6 + 0.5, color);
      }
      if (j > 0.55) _rect(c, x - 2, h * 0.55, 4, h * 0.25, glow.withValues(alpha: 0.7)); // светящийся кристалл
    }
  }

  void _stalactites(Canvas c, Size size) {
    final off = w.dist * 0.48;
    const spacing = 90.0;
    final top = (groundY / s); // верх экрана в единицах мира
    final first = (off / spacing).floor() - 1;
    final last = ((off + size.width / s) / spacing).ceil() + 1;
    for (var i = first; i <= last; i++) {
      final j = ((i * 7919 + 1013) % 233280) / 233280.0;
      final x = i * spacing - off + j * 40;
      final h = 20 + j * 50;
      for (var step = 0; step < 5; step++) {
        final ww = 18 * (1 - step / 5);
        _rect(c, x - ww / 2, top - (step + 1) * h / 5, ww, h / 5 + 0.5, pal.pineNear);
      }
    }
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
    _p.color = pal.ground;
    c.drawRect(Rect.fromLTWH(0, groundY, size.width, size.height - groundY), _p);
    _p.color = const Color(0xFFFFFFFF);
    c.drawRect(Rect.fromLTWH(0, groundY, size.width, 3 * s), _p);
    // Следы и бугорки снега едут со скоростью мира.
    final off = w.dist % 64;
    _p.color = pal.groundMark;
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

  void _player(Canvas c) => _runner(c, w.y, w.sliding, w.onGround, skin, 1, showShield: true);

  /// Призрак: полупрозрачный человечек с именем, высота — из записи забега.
  void _ghost(Canvas c, Ghost g) {
    final i = (w.t / 0.1).floor();
    if (i < 0 || i >= g.samples.length) return; // призрак уже закончил забег
    final (gy, slide) = decodeGhostSample(g.samples[i]);
    _runner(c, gy, slide, gy <= 0, skins.first, 0.33);
    final tp = TextPainter(
      text: TextSpan(text: g.name, style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 9 * s, fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(c, Offset(sx(World.playerX + World.playerW / 2) - tp.width / 2, sy(gy + (slide ? World.slideH : World.standH) + 6) - tp.height));
  }

  void _runner(Canvas c, double py, bool sliding, bool onGround, Skin skin, double alpha, {bool showShield = false}) {
    final box = Box(World.playerX, py, World.playerW, sliding ? World.slideH : World.standH);
    // Щит — светящийся пузырь.
    if (showShield && (w.shield || w.invulnLeft > 0)) {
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
    final id = sliding ? 'slide' : (onGround ? 'run' : 'jump');
    final sheet = sprites[id];
    if (sheet != null) {
      c.drawImageRect(sheet.image, sheet.frameAt(time), Rect.fromLTWH(sx(box.x), sy(box.y + box.h), box.w * s, box.h * s),
          Paint()
            ..filterQuality = FilterQuality.none
            ..color = Colors.white.withValues(alpha: alpha));
      return;
    }
    final grid = sliding ? _slide : (!onGround ? _jump : ((w.dist / 34).floor().isEven ? _run1 : _run2));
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
        _rect(c, box.x + col * pix, top - (r + 1) * pix, pix, pix, alpha >= 1 ? color : color.withValues(alpha: alpha));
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
      case ObKind.icicle:
        // Сосулька свисает с потолка пещеры.
        final path = Path()
          ..moveTo(sx(o.x), sy(o.y + o.h + 200))
          ..lineTo(sx(o.x + o.w), sy(o.y + o.h + 200))
          ..lineTo(sx(o.x + o.w), sy(o.y + o.h))
          ..lineTo(sx(o.x + o.w / 2), sy(o.y))
          ..lineTo(sx(o.x), sy(o.y + o.h))
          ..close();
        c.drawPath(path, Paint()..color = const Color(0xFF9FDCFF)..isAntiAlias = false);
        _rect(c, o.x + o.w / 2 - 1, o.y + 8, 2, o.h * 0.6, const Color(0xFFEAF8FF));
      case ObKind.rock:
        _pixCircle(c, o.x + o.w / 2, o.h / 2, o.w / 2, const Color(0xFF6B6F86));
        _pixCircle(c, o.x + o.w / 2 - 2, o.h / 2 + 2, o.w / 2 - 4, const Color(0xFF8A8FA8));
        _rect(c, o.x + 4, o.h - 6, o.w - 8, 5, white);
      case ObKind.snowballLow:
      case ObKind.snowballHigh:
        final spin = (time * 12).floor() % 2;
        _pixCircle(c, o.x + o.w / 2, o.y + o.h / 2, o.w / 2, shade);
        _pixCircle(c, o.x + o.w / 2 - 1, o.y + o.h / 2 + 1, o.w / 2 - 2, white);
        _rect(c, o.x + 4 + spin * 6, o.y + 6, 3, 3, shade);
        // След от полёта.
        _rect(c, o.x + o.w, o.y + o.h / 2 - 1, 14, 2, Colors.white.withValues(alpha: 0.5));
      case ObKind.bat:
      case ObKind.eagle:
        final flap2 = math.sin(time * (o.kind == ObKind.bat ? 24 : 12) + o.x * 0.05);
        final body2 = o.kind == ObKind.bat ? const Color(0xFF3B2A5C) : const Color(0xFF6B4A2E);
        _rect(c, o.x + 6, o.y + 4, o.w - 12, o.h - 8, body2);
        _rect(c, o.x, o.y + 6, 8, 6, body2);
        _rect(c, o.x + 2, o.y + 10, 2, 2, o.kind == ObKind.bat ? const Color(0xFFFF5A4E) : const Color(0xFFFFC46B));
        if (o.kind == ObKind.eagle) _rect(c, o.x - 6, o.y + 7, 6, 3, const Color(0xFFFFC46B));
        final wingW = o.kind == ObKind.eagle ? 20.0 : 14.0;
        if (flap2 > 0) {
          _rect(c, o.x + 8, o.y + o.h - 4, wingW, 6, body2);
          _rect(c, o.x + 12, o.y + o.h + 2, wingW - 6, 4, body2);
        } else {
          _rect(c, o.x + 8, o.y - 2, wingW, 6, body2);
          _rect(c, o.x + 12, o.y - 6, wingW - 6, 4, body2);
        }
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

  // ───── босс ─────

  void _boss(Canvas c) {
    final z = w.zone;
    final fur = switch (z) { Zone.forest => const Color(0xFFF4F8FF), Zone.cave => const Color(0xFF9FDCFF), Zone.mountains => const Color(0xFFB8A89A) };
    final dark = switch (z) { Zone.forest => const Color(0xFFB8CDE8), Zone.cave => const Color(0xFF4F7BB0), Zone.mountains => const Color(0xFF7A6A5E) };
    final face = switch (z) { Zone.forest => const Color(0xFF6A8FBF), Zone.cave => const Color(0xFF2A4C7E), Zone.mountains => const Color(0xFF4B3A30) };
    const x = 650.0;
    final bob = math.sin(time * 3) * 2;
    final windup = w.bossWindup > 0;
    // Тело и голова.
    _rect(c, x, 0, 70, 96 + bob, dark);
    _rect(c, x + 3, 3, 64, 90 + bob, fur);
    _rect(c, x + 12, 70 + bob, 46, 40, fur);
    _rect(c, x + 18, 76 + bob, 34, 24, face);
    _rect(c, x + 22, 90 + bob, 6, 6, z == Zone.cave ? const Color(0xFFFFFFFF) : const Color(0xFFFF5A4E));
    _rect(c, x + 40, 90 + bob, 6, 6, z == Zone.cave ? const Color(0xFFFFFFFF) : const Color(0xFFFF5A4E));
    _rect(c, x + 26, 80 + bob, 18, 4, const Color(0xFF14182E)); // рот
    // Рука: замах перед броском.
    if (windup) {
      _rect(c, x - 14, 70 + bob, 18, 46, fur);
      _pixCircle(c, x - 6, 124 + bob, 10, const Color(0xFFF4F8FF));
    } else {
      _rect(c, x - 16, 34 + bob, 20, 40, fur);
    }
    _rect(c, x + 66, 30 + bob, 16, 44, fur);
    // Ноги.
    _rect(c, x + 6, 0, 20, 8, dark);
    _rect(c, x + 44, 0, 20, 8, dark);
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
