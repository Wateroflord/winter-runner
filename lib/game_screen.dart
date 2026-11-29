import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'engine.dart';
import 'net.dart';
import 'painter.dart';
import 'sprites.dart';
import 'store.dart';
import 'ui.dart';

/// Сам забег. Тап / пробел / ↑ — прыжок (в воздухе ещё раз — двойной). Свайп вниз / ↓ — пригнуться.
class GameScreen extends StatefulWidget {
  const GameScreen({super.key, required this.sprites, this.daily = false, this.ghosts = const []});
  final Sprites sprites;

  /// «Забег дня»: одна трасса на всех, без улучшений, с призраками друзей.
  final bool daily;
  final List<Ghost> ghosts;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late World world;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double time = 0;
  bool paused = false, finished = false, record = false;
  final _focus = FocusNode();
  double? _dragStartY;
  String? banner;
  double _bannerUntil = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _newWorld();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !finished) setState(() => paused = true);
  }

  void _newWorld() {
    world = widget.daily
        ? World(seed: dailySeed(DateTime.now()), recordGhost: true)
        : World(seed: DateTime.now().microsecondsSinceEpoch & 0x7fffffff, perks: Save.perks);
    banner = widget.daily ? 'Забег дня — трасса одна на всех' : null;
    _bannerUntil = time + 3;
    finished = false;
    record = false;
    paused = false;
    dailyRecord = false;
  }

  void _tick(Duration elapsed) {
    final dt = _last == Duration.zero ? 0.0 : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    time += dt;
    if (!paused && !finished) {
      world.step(dt);
      for (final e in world.events) {
        switch (e) {
          case 'crash':
            HapticFeedback.heavyImpact();
          case 'shield':
            HapticFeedback.mediumImpact();
          case 'bonus':
            HapticFeedback.lightImpact();
          case 'boss':
            HapticFeedback.heavyImpact();
            _show('Босс: ${bossNames[world.zone.index]}! Продержись ${bossSeconds.round()} с');
          case 'boss_win':
            HapticFeedback.mediumImpact();
            _show('+30 ❄  Новая зона: ${zoneNames[world.zone.index]}');
        }
      }
      world.events.clear();
      if (world.over) unawaited(_finish());
    }
    setState(() {});
  }

  void _show(String text) {
    banner = text;
    _bannerUntil = time + 3;
  }

  Future<void> _finish() async {
    if (finished) return;
    finished = true;
    record = await Save.finishRun(world.score, world.flakes, world.dist / 10);
    unawaited(Leaderboard.submit(world.score, world.flakes, (world.dist / 10).round()));
    if (widget.daily) {
      final day = dailyKey(DateTime.now());
      final key = 'daily_$day';
      dailyRecord = world.score > Save.getInt(key);
      if (dailyRecord) await Save.set(key, world.score);
      unawaited(Leaderboard.submitDaily(day, world.score, ghostToString(world.ghost)));
    }
    if (mounted) setState(() {});
  }

  bool dailyRecord = false;

  void _jump() {
    if (finished || paused) return;
    world.jump();
  }

  void _slide({bool hold = false}) {
    if (finished || paused) return;
    world.slide(hold: hold);
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final k = e.logicalKey;
    final jumpKey = k == LogicalKeyboardKey.space || k == LogicalKeyboardKey.arrowUp || k == LogicalKeyboardKey.keyW;
    final slideKey = k == LogicalKeyboardKey.arrowDown || k == LogicalKeyboardKey.keyS || k == LogicalKeyboardKey.shiftLeft;
    if (e is KeyDownEvent) {
      if (jumpKey) {
        if (finished) {
          _restart();
        } else {
          _jump();
        }
        return KeyEventResult.handled;
      }
      if (slideKey) {
        _slide(hold: true);
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.escape || k == LogicalKeyboardKey.keyP) {
        if (!finished) setState(() => paused = !paused);
        return KeyEventResult.handled;
      }
    } else if (e is KeyUpEvent && slideKey) {
      world.release();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _restart() {
    setState(_newWorld);
  }

  @override
  Widget build(BuildContext context) {
    final skin = skinById(Save.skin);
    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        focusNode: _focus,
        onKeyEvent: _onKey,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => _jump(),
          onVerticalDragStart: (d) => _dragStartY = d.localPosition.dy,
          onVerticalDragUpdate: (d) {
            final st = _dragStartY;
            if (st == null) return;
            final dy = d.localPosition.dy - st;
            if (dy > 24) {
              _slide();
              _dragStartY = null;
            } else if (dy < -24) {
              _jump();
              _dragStartY = null;
            }
          },
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: WorldPainter(world, skin, widget.sprites, time, ghosts: widget.ghosts))),
            if (banner != null && time < _bannerUntil)
              Positioned(
                left: 0,
                right: 0,
                top: 70,
                child: IgnorePointer(child: Center(child: Text(banner!, style: pixelStyle(20, color: W.warn), textAlign: TextAlign.center))),
              ),
            SafeArea(child: _hud()),
            // Кнопка «пригнуться» для телефона (можно и свайпом вниз).
            if (!finished && !paused)
              Positioned(
                left: 16,
                bottom: 24,
                child: GestureDetector(
                  onTapDown: (_) => _slide(hold: true),
                  onTapUp: (_) => world.release(),
                  onTapCancel: world.release,
                  child: Container(
                    width: 74,
                    height: 74,
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white38, width: 2),
                    ),
                    child: const Icon(Icons.keyboard_double_arrow_down, color: Colors.white70, size: 38),
                  ),
                ),
              ),
            if (paused && !finished) _pauseOverlay(),
            if (finished) _overOverlay(),
          ]),
        ),
      ),
    );
  }

  Widget _hud() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Flexible(
            fit: FlexFit.tight,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${world.score}', style: pixelStyle(30)),
            Text('❄ ${world.flakes}   ${(world.dist / 10).round()} м', style: pixelStyle(15, color: W.ice)),
            const SizedBox(height: 6),
            if (world.magnetLeft > 0) _timer('🧲', world.magnetLeft, Save.perks.magnetSeconds, W.bad),
            if (world.doubleLeft > 0) _timer('×2', world.doubleLeft, Save.perks.doubleSeconds, W.warn),
            if (world.shield) Text('🛡 щит', style: pixelStyle(14, color: W.ice)),
            if (world.inBoss) ...[
              const SizedBox(height: 4),
              Text(bossNames[world.zone.index], style: pixelStyle(14, color: W.bad)),
              SizedBox(
                width: 140,
                height: 8,
                child: LinearProgressIndicator(
                  value: (world.bossLeft / bossSeconds).clamp(0.0, 1.0).toDouble(),
                  color: W.bad,
                  backgroundColor: Colors.white24,
                ),
              ),
            ] else
              Text('${zoneNames[world.zone.index]} · до босса ${math.max(0, (world.zoneIndex + 1) * zoneMeters - world.meters)} м',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: pixelStyle(11, color: W.muted)),
            ]),
          ),
          Text(widget.daily ? 'забег дня' : 'рекорд ${math.max(Save.best, finished ? 0 : world.score)}', style: pixelStyle(13, color: W.muted)),
          const SizedBox(width: 6),
          IconButton(
            onPressed: finished ? null : () => setState(() => paused = !paused),
            icon: Icon(paused ? Icons.play_arrow : Icons.pause, color: Colors.white),
          ),
        ]),
      );

  Widget _timer(String icon, double left, double total, Color c) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 26, child: Text(icon, style: pixelStyle(14, color: c))),
          SizedBox(
            width: 70,
            height: 6,
            child: LinearProgressIndicator(value: (left / total).clamp(0.0, 1.0).toDouble(), color: c, backgroundColor: Colors.white24),
          ),
        ]),
      );

  Widget _pauseOverlay() => Positioned.fill(
        child: Container(
          color: Colors.black54,
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('ПАУЗА', style: pixelStyle(42)),
              const SizedBox(height: 18),
              PixelButton('Продолжить', onTap: () => setState(() => paused = false)),
              const SizedBox(height: 10),
              PixelButton('В меню', secondary: true, onTap: () => Navigator.pop(context)),
            ]),
          ),
        ),
      );

  Widget _overOverlay() => Positioned.fill(
        child: Container(
          color: Colors.black54,
          child: Center(
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(
                  widget.daily
                      ? (dailyRecord ? 'ЛУЧШИЙ ЗАБЕГ ДНЯ!' : 'ЗАБЕГ ДНЯ')
                      : (record ? 'НОВЫЙ РЕКОРД!' : 'ПОЙМАН СУГРОБОМ'),
                  style: pixelStyle(28, color: record || dailyRecord ? W.warn : Colors.white),
                ),
                if (world.bossesBeaten > 0) Text('боссов побеждено: ${world.bossesBeaten}', style: pixelStyle(14, color: W.good)),
                const SizedBox(height: 12),
                Text('${world.score}', style: pixelStyle(56)),
                Text('❄ +${world.flakes} на счёт · ${(world.dist / 10).round()} м', style: pixelStyle(16, color: W.ice)),
                const SizedBox(height: 6),
                Text('всего снежинок: ${Save.bank}', style: pixelStyle(13, color: W.muted)),
                if (Leaderboard.loggedIn)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('результат ушёл в таблицу друзей', style: pixelStyle(12, color: W.muted)),
                  ),
                const SizedBox(height: 20),
                PixelButton('Ещё раз', onTap: _restart),
                const SizedBox(height: 10),
                PixelButton('В меню', secondary: true, onTap: () => Navigator.pop(context)),
                const SizedBox(height: 8),
                Text('пробел — ещё раз', style: pixelStyle(11, color: W.muted)),
              ]),
            ),
          ),
        ),
      );
}
