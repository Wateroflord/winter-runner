import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:winter_runner/engine.dart';
import 'package:winter_runner/game_screen.dart';
import 'package:winter_runner/main.dart';
import 'package:winter_runner/painter.dart';
import 'package:winter_runner/sprites.dart';
import 'package:winter_runner/store.dart';

void main() {
  setUp(() => Save.data = {'bank': 5000});

  testWidgets('меню, магазин, рекорды и правила открываются без ошибок', (t) async {
    t.view.physicalSize = const Size(1600, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const RunnerApp(sprites: Sprites.none));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('РАННЕР'), findsOneWidget);

    await t.tap(find.text('Магазин'));
    await t.pumpAndSettle();
    expect(find.text('Герои'), findsOneWidget);
    await t.ensureVisible(find.text('Огонёк'));
    await t.pumpAndSettle();
    await t.tap(find.text('Огонёк'));
    await t.pumpAndSettle();
    expect(Save.skin, 'fire');
    expect(Save.bank, 5000 - 150);
    await t.pageBack();
    // В меню снова бежит фон (тикер), поэтому без pumpAndSettle.
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }

    await t.tap(find.text('Рекорды друзей'));
    await t.pumpAndSettle();
    expect(find.text('Войти'), findsOneWidget);
    await t.pageBack();
    // В меню снова бежит фон (тикер), поэтому без pumpAndSettle.
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }

    await t.tap(find.text('Как играть'));
    await t.pumpAndSettle();
    expect(find.text('Вороны'), findsOneWidget);
    expect(find.text('Зоны и боссы'), findsOneWidget);
    await t.pageBack();
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }

    await t.tap(find.text('Забег дня'));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('Бежать'), findsOneWidget);
  });

  testWidgets('забег рисуется, прыжок работает, после столкновения — итог', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: GameScreen(sprites: Sprites.none)));
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    final state = t.state(find.byType(GameScreen)) as dynamic;
    final World w = state.world;
    expect(w.dist, greaterThan(0));
    await t.tapAt(const Offset(640, 200));
    await t.pump(const Duration(milliseconds: 16));
    await t.pump(const Duration(milliseconds: 100));
    expect(w.y, greaterThan(0));
    // Ставим препятствие прямо в героя.
    w.obstacles.add(Obstacle(ObKind.snowman, World.playerX, 0, 22, 46));
    w.y = 0;
    w.vy = 0;
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(w.over, isTrue);
    expect(find.text('Ещё раз'), findsOneWidget);
    expect(Save.runs, 1);
  });

  testWidgets('узкое окно и телефон в портрете — без ошибок рисования', (t) async {
    for (final size in const [Size(390, 844), Size(700, 1000), Size(2560, 1080)]) {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      await t.pumpWidget(const MaterialApp(home: GameScreen(sprites: Sprites.none)));
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(milliseconds: 16));
      }
      expect(t.takeException(), isNull);
    }
    t.view.reset();
  });

  testWidgets('забег дня с призраком и бой с боссом рисуются', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(
      home: GameScreen(sprites: Sprites.none, daily: true, ghosts: [Ghost('Вова', [0, 10, 40, 80, 40, 10, 0, 255, 255, 0])]),
    ));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    final state = t.state(find.byType(GameScreen)) as dynamic;
    final World w = state.world;
    expect(w.recordGhost, isTrue);
    // Перематываем к боссу.
    w.dist = zoneMeters * 10.0 - 2;
    w.obstacles.clear();
    for (var i = 0; i < 120; i++) {
      await t.pump(const Duration(milliseconds: 16));
      if (w.over) break;
    }
    expect(t.takeException(), isNull);
    expect(w.inBoss || w.over, isTrue);
  });
}
