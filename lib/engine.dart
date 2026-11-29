import 'dart:convert';
import 'dart:math' as math;

/// Движок «Зимнего раннера» — чистая логика без Flutter (проверяется тестами).
///
/// Мир: земля на y = 0, вверх — плюс. Игрок стоит на месте по x, мир едет на него справа налево.
/// Единицы — «пиксели мира»: высота видимой части ≈ 360.

enum ObKind { snowman, tallSnowman, ice, log, crow, icicle, bat, rock, eagle, snowballLow, snowballHigh }

/// Зоны: каждые 1000 м — новая, на границе — босс.
enum Zone { forest, cave, mountains }

const zoneNames = ['Зимний лес', 'Ледяная пещера', 'Горы'];
const bossNames = ['Снежный великан', 'Ледяной голем', 'Горный йети'];

/// Метров в одной зоне (1 м = 10 единиц мира).
const zoneMeters = 1000;
const bossSeconds = 14.0;

enum PickKind { flake, magnet, shield, double }

class Box {
  final double x, y, w, h; // x, y — левый нижний угол
  const Box(this.x, this.y, this.w, this.h);
  bool hits(Box o, {double slack = 0}) =>
      x + slack < o.x + o.w - slack && o.x + slack < x + w - slack && y + slack < o.y + o.h - slack && o.y + slack < y + h - slack;
}

class Obstacle {
  final ObKind kind;
  double x;
  final double y, w, h;
  bool passed = false;
  Obstacle(this.kind, this.x, this.y, this.w, this.h);
  Box get box => Box(x, y, w, h);
}

/// Размеры препятствий: (ширина, высота, высота низа над землёй).
const obSize = {
  ObKind.snowman: (22.0, 46.0, 0.0),
  ObKind.tallSnowman: (26.0, 62.0, 0.0),
  ObKind.ice: (46.0, 24.0, 0.0),
  ObKind.log: (72.0, 20.0, 0.0),
  ObKind.crow: (34.0, 20.0, 34.0), // летит на уровне головы — пригнись
  ObKind.bat: (30.0, 18.0, 34.0), // то же в пещере
  ObKind.eagle: (40.0, 20.0, 34.0), // то же в горах
  ObKind.icicle: (20.0, 46.0, 28.0), // сосулька свисает сверху — пригнись
  ObKind.rock: (34.0, 30.0, 0.0),
  ObKind.snowballLow: (18.0, 18.0, 0.0), // снежок босса по земле — прыгай
  ObKind.snowballHigh: (18.0, 18.0, 30.0), // снежок босса на уровне головы — пригнись
};

/// Нужно пригнуться (иначе — прыгать).
bool isHigh(ObKind k) => k == ObKind.crow || k == ObKind.bat || k == ObKind.eagle || k == ObKind.icicle || k == ObKind.snowballHigh;

class Pickup {
  final PickKind kind;
  double x, y;
  bool taken = false;
  Pickup(this.kind, this.x, this.y);
}

/// Улучшения из магазина.
class Perks {
  final int magnetLevel, doubleLevel;
  final bool startShield;
  const Perks({this.magnetLevel = 0, this.doubleLevel = 0, this.startShield = false});
  double get magnetSeconds => 6 + 2.0 * magnetLevel;
  double get doubleSeconds => 8 + 2.0 * doubleLevel;
}

class World {
  static const playerX = 80.0;
  static const playerW = 26.0, standH = 44.0, slideH = 22.0;
  static const gravity = 2300.0, jumpV = 780.0, doubleJumpV = 690.0;
  static const startSpeed = 270.0, maxSpeed = 640.0;
  static const magnetRadius = 230.0;

  final math.Random rnd;
  final Perks perks;

  double speed = startSpeed;
  double dist = 0, t = 0;
  int flakes = 0, flakePoints = 0;
  bool over = false;

  // Игрок.
  double y = 0, vy = 0;
  int jumpsLeft = 2;
  double slideLeft = 0; // сколько ещё секунд пригнулся
  bool slideHeld = false;

  // Бонусы.
  double magnetLeft = 0, doubleLeft = 0, invulnLeft = 0;
  bool shield;

  final obstacles = <Obstacle>[];
  final pickups = <Pickup>[];
  double _nextObstacleAt = 700; // по dist
  double _nextBonusAt = 1600;

  /// Что случилось за последний шаг — для звука и вибрации.
  final events = <String>[];

  // Зоны и босс.
  int zoneIndex = 0; // сколько зон пройдено (0 — первая)
  double bossLeft = 0; // идёт бой с боссом, сек
  double _nextThrow = 0;
  int bossesBeaten = 0;
  double bossWindup = 0; // замах перед броском (для анимации)

  /// Запись «призрака»: высота игрока каждые 0,1 с.
  final bool recordGhost;
  final ghost = <int>[];
  double _ghostT = 0;

  World({int seed = 1, this.perks = const Perks(), this.recordGhost = false})
      : rnd = math.Random(seed),
        shield = perks.startShield;

  Zone get zone => Zone.values[zoneIndex % 3];
  bool get inBoss => bossLeft > 0;
  int get meters => (dist / 10).floor();

  bool get onGround => y <= 0;
  bool get sliding => slideLeft > 0 || (slideHeld && onGround);
  double get playerH => sliding ? slideH : standH;
  Box get playerBox => Box(playerX, y, playerW, playerH);

  /// Очки: дистанция + снежинки (×2 под бонусом «двойные»).
  int get score => (dist / 8).floor() + flakePoints * 10;

  void jump() {
    if (over || jumpsLeft <= 0) return;
    vy = jumpsLeft == 2 ? jumpV : doubleJumpV;
    jumpsLeft--;
    slideLeft = 0;
    events.add(jumpsLeft == 1 ? 'jump' : 'jump2');
  }

  /// Пригнуться (в воздухе — быстро вниз).
  void slide({bool hold = false}) {
    if (over) return;
    slideHeld = hold;
    if (!onGround) {
      vy = math.min(vy, -1100);
    }
    slideLeft = 0.6;
    events.add('slide');
  }

  void release() => slideHeld = false;

  void step(double dt) {
    if (over) return;
    dt = math.min(dt, 1 / 30);
    t += dt;
    speed = math.min(maxSpeed, startSpeed + t * 5.2);
    final dx = speed * dt;
    dist += dx;

    // Физика прыжка.
    vy -= gravity * dt;
    y += vy * dt;
    if (y <= 0) {
      if (vy < -50) events.add('land');
      y = 0;
      vy = 0;
      jumpsLeft = 2;
    }
    if (slideLeft > 0) slideLeft = math.max(0, slideLeft - dt);
    magnetLeft = math.max(0, magnetLeft - dt);
    doubleLeft = math.max(0, doubleLeft - dt);
    invulnLeft = math.max(0, invulnLeft - dt);

    for (final o in obstacles) {
      o.x -= dx;
    }
    for (final p in pickups) {
      p.x -= dx;
    }
    // Снежки босса летят быстрее мира.
    for (final o in obstacles) {
      if (o.kind == ObKind.snowballLow || o.kind == ObKind.snowballHigh) o.x -= 170 * dt;
    }
    obstacles.removeWhere((o) => o.x + o.w < -60);
    pickups.removeWhere((p) => p.taken || p.x < -40);

    if (recordGhost) {
      _ghostT += dt;
      while (_ghostT >= 0.1) {
        _ghostT -= 0.1;
        ghost.add(encodeGhostSample(y, sliding));
      }
    }

    _bossStep(dt);
    if (!inBoss) _spawn();
    _collect(dt);
    _collide();
  }

  // ───── появление препятствий и снежинок ─────

  /// Минимальный просвет между препятствиями: чтобы успеть приземлиться и снова прыгнуть.
  double get minGap => speed * 0.78 + 130;

  /// Граница зоны — начинается бой с боссом; продержался — награда и новая зона.
  void _bossStep(double dt) {
    if (!inBoss && meters >= (zoneIndex + 1) * zoneMeters) {
      bossLeft = bossSeconds;
      _nextThrow = 1.6;
      events.add('boss');
      return;
    }
    if (!inBoss) return;
    bossLeft -= dt;
    _nextThrow -= dt;
    bossWindup = math.max(0, bossWindup - dt);
    if (_nextThrow <= 0.45 && bossWindup == 0 && _nextThrow > 0) bossWindup = 0.45;
    if (_nextThrow <= 0 && bossLeft > 1.5) {
      final high = rnd.nextBool();
      final k = high ? ObKind.snowballHigh : ObKind.snowballLow;
      final sz = obSize[k]!;
      obstacles.add(Obstacle(k, 760, sz.$3, sz.$1, sz.$2));
      // Чем дальше, тем чаще бросает, но не чаще, чем успеваешь приземлиться.
      _nextThrow = math.max(0.95, 1.6 - bossesBeaten * 0.12) + rnd.nextDouble() * 0.5;
      events.add('throw');
    }
    if (bossLeft <= 0) {
      bossLeft = 0;
      bossesBeaten++;
      zoneIndex++;
      flakes += 30;
      flakePoints += 30;
      _nextObstacleAt = dist + minGap;
      events.add('boss_win');
    }
  }

  void _spawn() {
    const spawnX = 900.0;
    // Перед боссом — пустая дорога, чтобы препятствия не совпали со снежками.
    final calmBeforeBoss = meters >= (zoneIndex + 1) * zoneMeters - 90;
    if (dist >= _nextObstacleAt && !calmBeforeBoss) {
      final kind = _pickKind();
      final s = obSize[kind]!;
      obstacles.add(Obstacle(kind, spawnX, s.$3, s.$1, s.$2));
      // Связка из двух, когда уже быстро: ледышка и сразу ворона.
      var extra = 0.0;
      if (t > 40 && rnd.nextDouble() < 0.18 && !isHigh(kind)) {
        final flyer = switch (zone) { Zone.forest => ObKind.crow, Zone.cave => ObKind.bat, Zone.mountains => ObKind.eagle };
        final c = obSize[flyer]!;
        final off = s.$1 + speed * 0.55;
        obstacles.add(Obstacle(flyer, spawnX + off, c.$3, c.$1, c.$2));
        extra = off;
      }
      final gap = minGap + extra + rnd.nextDouble() * (260 + 80 * math.max(0, 1 - t / 60));
      // Снежинки — дугой над препятствием или рядком между.
      if (rnd.nextDouble() < 0.7) _flakes(spawnX, gap, kind);
      _nextObstacleAt = dist + gap;
    }
    if (dist >= _nextBonusAt) {
      final kinds = [PickKind.magnet, PickKind.double, if (!shield) PickKind.shield];
      pickups.add(Pickup(kinds[rnd.nextInt(kinds.length)], spawnX + minGap * 0.5, 70));
      _nextBonusAt = dist + 1800 + rnd.nextDouble() * 1400;
    }
  }

  ObKind _pickKind() {
    final r = rnd.nextDouble();
    if (t < 8) return r < 0.6 ? ObKind.snowman : ObKind.ice; // начало — попроще
    switch (zone) {
      case Zone.forest:
        if (r < 0.26) return ObKind.snowman;
        if (r < 0.44) return ObKind.ice;
        if (r < 0.60) return ObKind.log;
        if (r < 0.78) return ObKind.tallSnowman;
        return ObKind.crow;
      case Zone.cave:
        if (r < 0.30) return ObKind.ice;
        if (r < 0.50) return ObKind.icicle;
        if (r < 0.68) return ObKind.rock;
        if (r < 0.84) return ObKind.bat;
        return ObKind.tallSnowman;
      case Zone.mountains:
        if (r < 0.28) return ObKind.rock;
        if (r < 0.46) return ObKind.log;
        if (r < 0.62) return ObKind.snowman;
        if (r < 0.80) return ObKind.eagle;
        return ObKind.icicle;
    }
  }

  void _flakes(double x, double gap, ObKind kind) {
    final n = 5 + rnd.nextInt(4);
    final arc = !isHigh(kind) && rnd.nextBool();
    for (var i = 0; i < n; i++) {
      final f = n == 1 ? 0.5 : i / (n - 1);
      if (arc) {
        // Дуга прыжка над препятствием.
        final px = x - 70 + f * 200;
        final py = 30 + math.sin(f * math.pi) * 100;
        pickups.add(Pickup(PickKind.flake, px, py));
      } else {
        pickups.add(Pickup(PickKind.flake, x + 120 + f * math.min(gap - 200, 260), isHigh(kind) ? 8 : 14));
      }
    }
  }

  // ───── сбор и столкновения ─────

  void _collect(double dt) {
    final pb = playerBox;
    final cx = World.playerX + playerW / 2, cy = y + playerH / 2;
    for (final p in pickups) {
      if (p.taken) continue;
      if (p.kind == PickKind.flake && magnetLeft > 0) {
        final dx = cx - p.x, dy = cy - p.y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < magnetRadius && d > 1) {
          final pull = math.min(d, 900 * dt);
          p.x += dx / d * pull;
          p.y += dy / d * pull;
        }
      }
      if (Box(p.x - 9, p.y - 9, 18, 18).hits(pb)) {
        p.taken = true;
        switch (p.kind) {
          case PickKind.flake:
            flakes++;
            flakePoints += doubleLeft > 0 ? 2 : 1;
            events.add('flake');
          case PickKind.magnet:
            magnetLeft = perks.magnetSeconds;
            events.add('bonus');
          case PickKind.double:
            doubleLeft = perks.doubleSeconds;
            events.add('bonus');
          case PickKind.shield:
            shield = true;
            events.add('bonus');
        }
      }
    }
  }

  void _collide() {
    final pb = playerBox;
    for (final o in obstacles) {
      if (!o.passed && o.x + o.w < World.playerX) {
        o.passed = true;
      }
      if (invulnLeft > 0 || !pb.hits(o.box, slack: 3)) continue;
      if (shield) {
        shield = false;
        invulnLeft = 1.2;
        events.add('shield');
        continue;
      }
      over = true;
      events.add('crash');
      return;
    }
  }
}

/// Магазин: цены улучшений и скинов.
int magnetPrice(int level) => level >= 5 ? 0 : 120 * (level + 1) * (level + 1);
int doublePrice(int level) => level >= 5 ? 0 : 100 * (level + 1) * (level + 1);
const startShieldPrice = 800;

class Skin {
  final String id, name;
  final int price;
  final int scarf, hat, coat; // цвета ARGB
  const Skin(this.id, this.name, this.price, this.scarf, this.hat, this.coat);
}

const skins = [
  Skin('ice', 'Ледяной', 0, 0xFF7FD8FF, 0xFFEAF2FF, 0xFF2B4C7E),
  Skin('fire', 'Огонёк', 150, 0xFFFF5A4E, 0xFFFFC46B, 0xFF5B2A3A),
  Skin('forest', 'Лесник', 300, 0xFF5EE6A8, 0xFF2F7D4F, 0xFF3A4A2A),
  Skin('night', 'Ночной', 500, 0xFFB57BFF, 0xFF1C1F3A, 0xFF14182E),
  Skin('gold', 'Золотой', 900, 0xFFFFD44D, 0xFFFFE9A8, 0xFF7A5A10),
  Skin('candy', 'Леденец', 1400, 0xFFFF78AA, 0xFFFFFFFF, 0xFFB83D6E),
];

Skin skinById(String id) => skins.firstWhere((s) => s.id == id, orElse: () => skins.first);

// ───── «Призрак» забега и «Забег дня» ─────

/// Отсчёт призрака: высота (0–254, шаг 2) и «пригнулся» (255 — пригнулся на земле).
int encodeGhostSample(double y, bool sliding) => sliding && y <= 0 ? 255 : (y / 2).round().clamp(0, 254);

/// (высота, пригнулся) из отсчёта.
(double, bool) decodeGhostSample(int v) => v == 255 ? (0.0, true) : (v * 2.0, false);

/// Призрак в строку (для сервера): base64 байтов.
String ghostToString(List<int> samples) => base64Encode(samples.map((v) => v.clamp(0, 255)).toList());

List<int> ghostFromString(String s) {
  try {
    return base64Decode(s);
  } catch (_) {
    return const [];
  }
}

/// Сид «Забега дня»: одинаковый у всех в этот день (по UTC).
int dailySeed(DateTime now) {
  final d = now.toUtc();
  return d.year * 10000 + d.month * 100 + d.day;
}

String dailyKey(DateTime now) {
  final d = now.toUtc();
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
