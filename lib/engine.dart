import 'dart:math' as math;

/// Движок «Зимнего раннера» — чистая логика без Flutter (проверяется тестами).
///
/// Мир: земля на y = 0, вверх — плюс. Игрок стоит на месте по x, мир едет на него справа налево.
/// Единицы — «пиксели мира»: высота видимой части ≈ 360.

enum ObKind { snowman, tallSnowman, ice, log, crow }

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
};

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

  World({int seed = 1, this.perks = const Perks()})
      : rnd = math.Random(seed),
        shield = perks.startShield;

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
    obstacles.removeWhere((o) => o.x + o.w < -60);
    pickups.removeWhere((p) => p.taken || p.x < -40);

    _spawn();
    _collect(dt);
    _collide();
  }

  // ───── появление препятствий и снежинок ─────

  /// Минимальный просвет между препятствиями: чтобы успеть приземлиться и снова прыгнуть.
  double get minGap => speed * 0.78 + 130;

  void _spawn() {
    const spawnX = 900.0;
    if (dist >= _nextObstacleAt) {
      final kind = _pickKind();
      final s = obSize[kind]!;
      obstacles.add(Obstacle(kind, spawnX, s.$3, s.$1, s.$2));
      // Связка из двух, когда уже быстро: ледышка и сразу ворона.
      var extra = 0.0;
      if (t > 40 && rnd.nextDouble() < 0.18 && kind != ObKind.crow) {
        final c = obSize[ObKind.crow]!;
        final off = s.$1 + speed * 0.55;
        obstacles.add(Obstacle(ObKind.crow, spawnX + off, c.$3, c.$1, c.$2));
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
    if (r < 0.26) return ObKind.snowman;
    if (r < 0.44) return ObKind.ice;
    if (r < 0.60) return ObKind.log;
    if (r < 0.78) return ObKind.tallSnowman;
    return ObKind.crow;
  }

  void _flakes(double x, double gap, ObKind kind) {
    final n = 5 + rnd.nextInt(4);
    final arc = kind != ObKind.crow && rnd.nextBool();
    for (var i = 0; i < n; i++) {
      final f = n == 1 ? 0.5 : i / (n - 1);
      if (arc) {
        // Дуга прыжка над препятствием.
        final px = x - 70 + f * 200;
        final py = 30 + math.sin(f * math.pi) * 100;
        pickups.add(Pickup(PickKind.flake, px, py));
      } else {
        pickups.add(Pickup(PickKind.flake, x + 120 + f * math.min(gap - 200, 260), kind == ObKind.crow ? 8 : 14));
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
