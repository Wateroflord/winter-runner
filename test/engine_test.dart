import 'package:flutter_test/flutter_test.dart';
import 'package:winter_runner/engine.dart';

/// Простой «бот»: прыгает перед наземными препятствиями и пригибается под ворон.
void autopilot(World w) {
  for (final o in w.obstacles) {
    final ahead = o.x - (World.playerX + World.playerW);
    if (ahead < 0 || ahead > w.speed * 0.32) continue;
    if (o.kind == ObKind.crow) {
      if (w.onGround) w.slide(hold: true);
    } else if (w.onGround && ahead < w.speed * 0.2) {
      w.release();
      w.jump();
    }
    return;
  }
  w.release();
}

void main() {
  test('прыжок и двойной прыжок, приземление', () {
    final w = World(seed: 3);
    w.jump();
    for (var i = 0; i < 10; i++) {
      w.step(1 / 60);
    }
    expect(w.y, greaterThan(50));
    w.jump();
    expect(w.jumpsLeft, 0);
    w.jump(); // третьего прыжка нет
    expect(w.jumpsLeft, 0);
    for (var i = 0; i < 120; i++) {
      w.step(1 / 60);
    }
    expect(w.onGround, isTrue);
    expect(w.jumpsLeft, 2);
  });

  test('пригнуться: игрок ниже вороны', () {
    final w = World();
    w.slide();
    expect(w.playerH, World.slideH);
    final crow = obSize[ObKind.crow]!;
    expect(World.slideH, lessThan(crow.$3));
    expect(World.standH, greaterThan(crow.$3));
  });

  test('столкновение заканчивает игру, щит спасает один раз', () {
    final w = World(perks: const Perks(startShield: true));
    w.obstacles.add(Obstacle(ObKind.snowman, World.playerX + 5, 0, 22, 46));
    w.step(1 / 60);
    expect(w.over, isFalse);
    expect(w.shield, isFalse);
    expect(w.events, contains('shield'));
    for (var i = 0; i < 90; i++) {
      w.step(1 / 60); // неуязвимость после щита
    }
    w.obstacles.add(Obstacle(ObKind.snowman, World.playerX + 5, 0, 22, 46));
    w.step(1 / 60);
    expect(w.over, isTrue);
  });

  test('снежинки, магнит и двойные очки', () {
    final w = World();
    w.pickups.add(Pickup(PickKind.flake, World.playerX + 10, 10));
    w.step(1 / 60);
    expect(w.flakes, 1);
    expect(w.flakePoints, 1);
    w.pickups.add(Pickup(PickKind.double, World.playerX + 10, 10));
    w.step(1 / 60);
    expect(w.doubleLeft, greaterThan(0));
    w.pickups.add(Pickup(PickKind.flake, World.playerX + 10, 10));
    w.step(1 / 60);
    expect(w.flakePoints, 3);
    // Магнит тянет дальнюю снежинку.
    w.pickups.add(Pickup(PickKind.magnet, World.playerX + 10, 10));
    w.step(1 / 60);
    w.pickups.add(Pickup(PickKind.flake, World.playerX + 180, 120));
    for (var i = 0; i < 40; i++) {
      w.step(1 / 60);
    }
    expect(w.flakes, 3);
  });

  test('скорость растёт, но не выше предела', () {
    final w = World();
    for (var i = 0; i < 60 * 200; i++) {
      w.step(1 / 60);
      autopilot(w);
      if (w.over) break;
    }
    expect(w.speed, lessThanOrEqualTo(World.maxSpeed));
    expect(w.dist, greaterThan(1000));
  });

  test('честная игра: бот долго бегает на любых сидах', () {
    var total = 0.0;
    for (var seed = 1; seed <= 20; seed++) {
      final w = World(seed: seed);
      var steps = 0;
      while (!w.over && steps < 60 * 45) {
        autopilot(w);
        w.step(1 / 60);
        steps++;
      }
      total += w.t;
      // Первые 8 секунд — только простые препятствия: бот обязан их пройти.
      expect(w.t, greaterThan(8), reason: 'seed $seed: упал на ${w.t.toStringAsFixed(1)} с');
    }
    expect(total / 20, greaterThan(20));
  });

  test('между препятствиями хватает места на прыжок', () {
    final w = World(seed: 9);
    final airTime = 2 * World.jumpV / World.gravity;
    for (final sp in [World.startSpeed, 400.0, World.maxSpeed]) {
      w.speed = sp;
      expect(w.minGap, greaterThan(sp * airTime + 40));
    }
  });

  test('магазин и скины', () {
    expect(magnetPrice(0), 120);
    expect(magnetPrice(5), 0);
    expect(skinById('gold').name, 'Золотой');
    expect(skinById('нет').id, 'ice');
    expect(skins.first.price, 0);
    expect(const Perks(magnetLevel: 2).magnetSeconds, 10);
  });
}
