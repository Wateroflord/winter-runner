import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:winter_core/winter_core.dart';

import 'engine.dart';
import 'game_screen.dart';
import 'net.dart';
import 'painter.dart';
import 'sprites.dart';
import 'store.dart';
import 'ui.dart';

Future<void> main() => runWinterApp(repo: 'winter-runner', appName: 'Зимний раннер', body: _main);

Future<void> _main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // На телефоне — альбомный экран во весь экран (на ПК ничего не меняет).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  await Save.load();
  final sprites = await Sprites.load();
  runApp(WinterCrashBanner(child: RunnerApp(sprites: sprites)));
}

class RunnerApp extends StatelessWidget {
  const RunnerApp({super.key, required this.sprites});
  final Sprites sprites;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Зимний раннер',
        debugShowCheckedModeBanner: false,
        theme: winterTheme(),
        home: MenuScreen(sprites: sprites),
      );
}

/// Главное меню: на фоне бегает герой (демо без препятствий).
class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key, required this.sprites});
  final Sprites sprites;

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> with SingleTickerProviderStateMixin {
  final demo = World(seed: 7);
  late final _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  double time = 0;

  @override
  void initState() {
    super.initState();
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration e) {
    final dt = _last == Duration.zero ? 0.0 : (e - _last).inMicroseconds / 1e6;
    _last = e;
    time += dt;
    // Демо: мир едет, препятствий нет.
    demo.dist += 120 * dt;
    if (mounted) setState(() {});
  }

  Future<void> _open(Widget page) async {
    _ticker.stop();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    _last = Duration.zero;
    if (mounted) {
      _ticker.start();
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: WorldPainter(demo, skinById(Save.skin), widget.sprites, time))),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('ЗИМНИЙ', style: pixelStyle(40, color: W.ice)),
                  Text('РАННЕР', style: pixelStyle(52)),
                  const SizedBox(height: 10),
                  Text('рекорд ${Save.best}   ❄ ${Save.bank}', style: pixelStyle(16, color: W.text)),
                  const SizedBox(height: 26),
                  PixelButton('Играть', onTap: () => _open(GameScreen(sprites: widget.sprites))),
                  const SizedBox(height: 10),
                  PixelButton('Забег дня', secondary: true, onTap: () => _open(DailyScreen(sprites: widget.sprites))),
                  const SizedBox(height: 10),
                  PixelButton('Магазин', secondary: true, onTap: () => _open(const ShopScreen())),
                  const SizedBox(height: 10),
                  PixelButton('Рекорды друзей', secondary: true, onTap: () => _open(const FriendsScreen())),
                  const SizedBox(height: 10),
                  PixelButton('Как играть', secondary: true, onTap: () => _open(const HelpScreen())),
                ]),
              ),
            ),
          ),
        ]),
      );
}

// ───────────────────────────── Забег дня ─────────────────────────────

/// Одна трасса на всех на сутки (без улучшений магазина) и таблица друзей; лучшие бегут рядом призраками.
class DailyScreen extends StatefulWidget {
  const DailyScreen({super.key, required this.sprites});
  final Sprites sprites;

  @override
  State<DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends State<DailyScreen> {
  List<(String, int, String, bool)>? rows;
  String? error;
  bool loading = false;
  final String day = dailyKey(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!Leaderboard.loggedIn) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      rows = await Leaderboard.daily(day);
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _run() async {
    // Призраки: три лучших друга (кроме себя) и мой лучший забег.
    final ghosts = <Ghost>[];
    for (final r in rows ?? const <(String, int, String, bool)>[]) {
      if (r.$3.isEmpty) continue;
      if (r.$4 || ghosts.where((g) => g.name != 'ты').length < 3) {
        ghosts.add(Ghost(r.$4 ? 'ты' : r.$1, ghostFromString(r.$3)));
      }
    }
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => GameScreen(sprites: widget.sprites, daily: true, ghosts: ghosts)));
    await _load();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final mine = Save.getInt('daily_$day');
    return Scaffold(
      appBar: AppBar(title: Text('Забег дня · $day', style: pixelStyle(18))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
          'Сегодня у всех одна и та же трасса и одинаковые условия — без улучшений из магазина. '
          'Лучшие друзья бегут рядом полупрозрачными призраками. Завтра — новая трасса.',
          style: TextStyle(color: W.muted),
        ),
        const SizedBox(height: 14),
        Center(child: Text('твой лучший сегодня: $mine', style: pixelStyle(16, color: W.ice))),
        const SizedBox(height: 14),
        Center(child: PixelButton('Бежать', onTap: _run)),
        const SizedBox(height: 20),
        if (!Leaderboard.loggedIn)
          const Text('Войди в «Рекорды друзей» (логин Winter Chat), чтобы видеть таблицу и призраков.', style: TextStyle(color: W.muted))
        else if (loading && rows == null)
          const Center(child: CircularProgressIndicator())
        else if (error != null)
          Text(error!, style: const TextStyle(color: W.bad))
        else if ((rows ?? []).isEmpty)
          const Text('Сегодня ещё никто не бегал — будь первым!', style: TextStyle(color: W.muted))
        else
          for (final (i, r) in rows!.indexed)
            Card(
              color: r.$4 ? W.ice.withValues(alpha: 0.15) : W.surface,
              child: ListTile(
                leading: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}', style: pixelStyle(20)),
                title: Text(r.$4 ? '${r.$1} (ты)' : r.$1, style: pixelStyle(15)),
                subtitle: r.$3.isNotEmpty && i < 3 && !r.$4 ? const Text('бежит призраком', style: TextStyle(color: W.muted)) : null,
                trailing: Text('${r.$2}', style: pixelStyle(18, color: W.warn)),
              ),
            ),
      ]),
    );
  }
}

// ───────────────────────────── Магазин ─────────────────────────────

class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  Future<void> _buy(int price, Future<void> Function() apply) async {
    if (!await Save.spend(price)) {
      if (mounted) toast(context, 'Не хватает снежинок: нужно $price, есть ${Save.bank}');
      return;
    }
    await apply();
    if (mounted) setState(() {});
  }

  Widget _upgrade(String title, String desc, int level, int price, String key) => Card(
        color: W.surface,
        child: ListTile(
          title: Text(title, style: pixelStyle(15)),
          subtitle: Text('$desc\nуровень $level из 5', style: const TextStyle(color: W.muted)),
          isThreeLine: true,
          trailing: level >= 5
              ? Text('МАКС', style: pixelStyle(13, color: W.good))
              : FilledButton(
                  onPressed: () => _buy(price, () => Save.set(key, level + 1)),
                  child: Text('❄ $price'),
                ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = Save.perks;
    final owned = Save.ownedSkins;
    return Scaffold(
      appBar: AppBar(title: Text('Магазин   ❄ ${Save.bank}', style: pixelStyle(18))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Text('Улучшения', style: pixelStyle(18, color: W.ice)),
        const SizedBox(height: 6),
        _upgrade('🧲 Магнит', 'Притягивает снежинки: ${p.magnetSeconds.round()} с', p.magnetLevel, magnetPrice(p.magnetLevel), 'magnet'),
        _upgrade('×2 Двойные снежинки', 'Каждая снежинка — за две: ${p.doubleSeconds.round()} с', p.doubleLevel,
            doublePrice(p.doubleLevel), 'double'),
        Card(
          color: W.surface,
          child: ListTile(
            title: Text('🛡 Щит на старте', style: pixelStyle(15)),
            subtitle: const Text('Каждый забег начинается со щитом — одна ошибка прощается', style: TextStyle(color: W.muted)),
            trailing: p.startShield
                ? Text('ЕСТЬ', style: pixelStyle(13, color: W.good))
                : FilledButton(onPressed: () => _buy(startShieldPrice, () => Save.set('shieldStart', 1)), child: const Text('❄ $startShieldPrice')),
          ),
        ),
        const SizedBox(height: 14),
        Text('Герои', style: pixelStyle(18, color: W.ice)),
        const SizedBox(height: 6),
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.78,
          children: [
            for (final sk in skins)
              InkWell(
                onTap: () async {
                  if (owned.contains(sk.id)) {
                    await Save.set('skin', sk.id);
                  } else {
                    await _buy(sk.price, () async {
                      await Save.set('skins', [...owned, sk.id]);
                      await Save.set('skin', sk.id);
                    });
                  }
                  if (mounted) setState(() {});
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: W.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Save.skin == sk.id ? W.ice : W.border, width: Save.skin == sk.id ? 2 : 1),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: Column(children: [
                    Expanded(child: CustomPaint(painter: _SkinPreview(sk), size: Size.infinite)),
                    Text(sk.name, style: pixelStyle(12)),
                    Text(
                      Save.skin == sk.id ? 'выбран' : (owned.contains(sk.id) ? 'выбрать' : '❄ ${sk.price}'),
                      style: pixelStyle(11, color: Save.skin == sk.id ? W.good : W.muted),
                    ),
                  ]),
                ),
              ),
          ],
        ),
      ]),
    );
  }
}

/// Превью героя в магазине: тот же пиксельный человечек.
class _SkinPreview extends CustomPainter {
  _SkinPreview(this.skin);
  final Skin skin;

  @override
  void paint(Canvas canvas, Size size) {
    final w = World();
    final p = WorldPainter(w, skin, Sprites.none, 0);
    // Рисуем только героя: сдвигаем мир так, чтобы он был по центру.
    canvas.save();
    final scale = size.height / 60;
    canvas.translate(size.width / 2 - (World.playerX + World.playerW / 2) * scale, 0);
    canvas.clipRect(Rect.fromLTWH((World.playerX - 10) * scale, 0, (World.playerW + 20) * scale, size.height));
    p.paintPlayerOnly(canvas, Size(size.width, size.height), scale);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SkinPreview old) => old.skin.id != skin.id;
}

// ───────────────────────────── Рекорды друзей ─────────────────────────────

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  List<(String, int, bool)>? rows;
  String? error;
  bool busy = false;
  final _server = TextEditingController(text: Save.getStr('server'));
  final _user = TextEditingController();
  final _pass = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (Leaderboard.loggedIn) _load();
  }

  Future<void> _load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // Свой рекорд тоже отправляем — вдруг он поставлен до входа.
      if (Save.best > 0) await Leaderboard.submit(Save.best, 0, 0);
      rows = await Leaderboard.top();
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _login() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await Leaderboard.login(_server.text, _user.text, _pass.text);
      _pass.clear();
      await _load();
      return;
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text('Рекорды друзей', style: pixelStyle(18)),
          actions: [
            if (Leaderboard.loggedIn) IconButton(onPressed: busy ? null : _load, icon: const Icon(Icons.refresh)),
            if (Leaderboard.loggedIn)
              IconButton(
                tooltip: 'Выйти',
                onPressed: () async {
                  await Leaderboard.logout();
                  setState(() => rows = null);
                },
                icon: const Icon(Icons.logout),
              ),
          ],
        ),
        body: Leaderboard.loggedIn ? _table() : _loginForm(),
      );

  Widget _loginForm() => ListView(padding: const EdgeInsets.all(16), children: [
        const Text(
          'Таблица рекордов живёт на твоём сервере Winter Chat. Войди тем же логином и паролем, что в Winter Chat '
          '(адрес — как в Winter Chat, например 10.55.0.1:8090 через Winter VPN).',
          style: TextStyle(color: W.muted),
        ),
        const SizedBox(height: 14),
        TextField(controller: _server, decoration: const InputDecoration(labelText: 'Адрес сервера')),
        TextField(controller: _user, decoration: const InputDecoration(labelText: 'Логин')),
        TextField(controller: _pass, obscureText: true, decoration: const InputDecoration(labelText: 'Пароль'), onSubmitted: (_) => _login()),
        const SizedBox(height: 16),
        if (error != null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(error!, style: const TextStyle(color: W.bad))),
        Center(child: PixelButton(busy ? 'Вхожу…' : 'Войти', onTap: busy ? null : _login)),
      ]);

  Widget _table() {
    if (busy && rows == null) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(error!, style: const TextStyle(color: W.bad), textAlign: TextAlign.center),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: _load, child: const Text('Повторить')),
          ]),
        ),
      );
    }
    final r = rows ?? [];
    if (r.isEmpty) return const Center(child: Text('Пока никто не бегал — будь первым!', style: TextStyle(color: W.muted)));
    return ListView(padding: const EdgeInsets.all(12), children: [
      for (final (i, row) in r.indexed)
        Card(
          color: row.$3 ? W.ice.withValues(alpha: 0.15) : W.surface,
          child: ListTile(
            leading: Text(i < 3 ? ['🥇', '🥈', '🥉'][i] : '${i + 1}', style: pixelStyle(20)),
            title: Text(row.$3 ? '${row.$1} (ты)' : row.$1, style: pixelStyle(15)),
            trailing: Text('${row.$2}', style: pixelStyle(18, color: W.warn)),
          ),
        ),
    ]);
  }
}

// ───────────────────────────── Как играть ─────────────────────────────

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('Как играть', style: pixelStyle(18))),
        body: ListView(padding: const EdgeInsets.all(16), children: const [
          _Help('Прыжок', 'Тап по экрану, пробел, W или ↑. В воздухе — ещё раз для двойного прыжка.'),
          _Help('Пригнуться', 'Кнопка ▼ слева внизу, свайп вниз, S или ↓ (держи — бежишь пригнувшись). В воздухе — быстро вниз.'),
          _Help('Снеговики, лёд, брёвна', 'Перепрыгивай. Большой снеговик в цилиндре — выше, прыгай раньше.'),
          _Help('Вороны', 'Летят на уровне головы — пригнись или перепрыгни двойным прыжком.'),
          _Help('Зоны и боссы', 'Каждые 1000 м — новая зона: Зимний лес, Ледяная пещера (сосульки — пригнись), Горы. '
              'На границе зоны — босс: 14 секунд кидает снежки — низкие перепрыгивай, высокие пропускай пригнувшись. '
              'Продержался — +30 ❄.'),
          _Help('Забег дня', 'Одна трасса на всех на сутки, без улучшений. Лучшие друзья бегут рядом призраками.'),
          _Help('❄ Снежинки', '+10 очков каждая и копятся на счёт — их тратишь в магазине.'),
          _Help('🧲 ×2 🛡', 'Магнит притягивает снежинки, ×2 удваивает их, щит прощает одно столкновение.'),
          _Help('Рекорды друзей', 'Войди логином Winter Chat — лучший результат сам уйдёт в общую таблицу.'),
          _Help('Пауза', 'Кнопка вверху справа, Esc или P.'),
        ]),
      );
}

class _Help extends StatelessWidget {
  const _Help(this.title, this.text);
  final String title, text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: pixelStyle(16, color: W.ice)),
          const SizedBox(height: 2),
          Text(text, style: const TextStyle(color: W.text, height: 1.35)),
        ]),
      );
}
