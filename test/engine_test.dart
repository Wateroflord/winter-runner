import 'package:flutter_test/flutter_test.dart';
import 'package:winter_runner/engine.dart';

/// Простой «бот»: прыгает перед наземными препятствиями и пригибается под ворон.
void autopilot(World w) {
  for (final o in w.obstacles) {
    final ahead = o.x - (World.playerX + World.playerW);
    final sp = w.speed + (o.kind == ObKind.snowballLow || o.kind == ObKind.snowballHigh ? 170 : 0);
    if (ahead < 0 || ahead > sp * 0.32) continue;
    if (isHigh(o.kind)) {
      if (w.onGround) w.slide(hold: true);
    } else if (w.onGround && ahead < sp * 0.2) {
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
      while (!w.over && steps < 60 * 60) {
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

  test('зоны и босс: на 1000 м начинается бой, потом новая зона и награда', () {
    final w = World(seed: 4);
    w.dist = zoneMeters * 10.0 - 5;
    w.t = 30;
    w.step(1 / 60);
    w.step(1 / 60);
    expect(w.inBoss, isTrue);
    expect(w.events, contains('boss'));
    w.obstacles.clear();
    var thrown = 0;
    final before = w.flakes;
    for (var i = 0; i < 60 * 16 && !w.over; i++) {
      w.events.clear();
      autopilot(w);
      w.step(1 / 60);
      if (w.events.contains('throw')) thrown++;
    }
    expect(w.over, isFalse, reason: 'бот должен пережить босса');
    expect(thrown, greaterThan(5));
    expect(w.inBoss, isFalse);
    expect(w.zone, Zone.cave);
    expect(w.bossesBeaten, 1);
    expect(w.flakes, greaterThanOrEqualTo(before + 30));
  });

  test('в пещере свои препятствия: сосульки — пригнуться', () {
    final w = World(seed: 8)..zoneIndex = 1;
    w.t = 20;
    final kinds = <ObKind>{};
    for (var i = 0; i < 60 * 40; i++) {
      autopilot(w);
      w.step(1 / 60);
      kinds.addAll(w.obstacles.map((o) => o.kind));
      if (w.over || w.inBoss) break;
    }
    expect(kinds.contains(ObKind.crow), isFalse);
    expect(kinds.intersection({ObKind.icicle, ObKind.bat, ObKind.rock}), isNotEmpty);
    expect(isHigh(ObKind.icicle), isTrue);
    expect(isHigh(ObKind.rock), isFalse);
    final ic = obSize[ObKind.icicle]!;
    expect(World.slideH, lessThan(ic.$3));
  });

  test('призрак: запись, строка и обратно', () {
    final w = World(seed: 2, recordGhost: true);
    for (var i = 0; i < 60; i++) {
      if (i == 10) w.jump();
      w.step(1 / 60);
    }
    expect(w.ghost.length, inInclusiveRange(9, 11)); // каждые 0,1 с
    expect(w.ghost.any((v) => v > 0 && v < 255), isTrue);
    final back = ghostFromString(ghostToString(w.ghost));
    expect(back, w.ghost);
    expect(decodeGhostSample(encodeGhostSample(0, true)), (0.0, true));
    expect(decodeGhostSample(encodeGhostSample(100, false)).$1, 100);
    expect(ghostFromString('не base64!'), isEmpty);
  });

  test('забег дня: один сид на день у всех', () {
    final a = DateTime.utc(2026, 11, 29, 1), b = DateTime.utc(2026, 11, 29, 23);
    expect(dailySeed(a), dailySeed(b));
    expect(dailySeed(a), isNot(dailySeed(DateTime.utc(2026, 11, 30))));
    expect(dailyKey(a), '2026-11-29');
    // Одинаковый сид — одинаковые препятствия.
    final w1 = World(seed: dailySeed(a)), w2 = World(seed: dailySeed(b));
    for (var i = 0; i < 600; i++) {
      w1.step(1 / 60);
      w2.step(1 / 60);
    }
    expect(w1.obstacles.map((o) => o.kind).toList(), w2.obstacles.map((o) => o.kind).toList());
  });
}
