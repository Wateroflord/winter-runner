import 'dart:convert';

import 'package:http/http.dart' as http;

import 'store.dart';

/// Таблица рекордов друзей через сервер Winter Chat (тот же логин и пароль, что в Winter Chat).
class Leaderboard {
  static String get server => Save.getStr('server');
  static String get token => Save.getStr('token');
  static String get me => Save.getStr('me');
  static bool get loggedIn => server.isNotEmpty && token.isNotEmpty;

  static String normalize(String input) {
    var s = input.trim();
    if (s.isEmpty) return s;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    final u = Uri.parse(s);
    final port = u.hasPort ? u.port : (u.scheme == 'https' ? 443 : 8090);
    return Uri(scheme: u.scheme, host: u.host, port: port).toString().replaceAll(RegExp(r'/$'), '');
  }

  static Future<void> login(String serverInput, String username, String password) async {
    final url = normalize(serverInput);
    if (url.isEmpty) throw 'Введи адрес сервера Winter Chat';
    http.Response r;
    try {
      r = await http
          .post(Uri.parse('$url/api/collections/users/auth-with-password'),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode({'identity': username.trim(), 'password': password}))
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw 'Сервер не отвечает. Проверь адрес и что сервер Winter Chat (и Winter VPN) включены.';
    }
    if (r.statusCode != 200) throw 'Неверный логин или пароль';
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    await Save.set('server', url);
    await Save.set('token', j['token']);
    await Save.set('me', (j['record'] as Map)['id']);
    await Save.set('myName', (j['record'] as Map)['name'] ?? (j['record'] as Map)['username'] ?? '');
  }

  static Future<void> logout() async {
    await Save.set('token', '');
    await Save.set('me', '');
  }

  /// Отправить результат (сервер сам хранит лучший). Без входа или без сети — молча пропускаем.
  static Future<void> submit(int score, int flakes, int meters) async {
    if (!loggedIn) return;
    try {
      await http
          .post(Uri.parse('$server/api/wc/runner/score'),
              headers: {'Content-Type': 'application/json', 'Authorization': token},
              body: jsonEncode({'score': score, 'flakes': flakes, 'meters': meters}))
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  /// [(имя, рекорд, это я)] по убыванию.
  static Future<List<(String, int, bool)>> top() async {
    final r = await http.get(
      Uri.parse('$server/api/collections/runner_scores/records').replace(queryParameters: {
        'sort': '-best',
        'perPage': '50',
        'expand': 'user',
        'fields': 'best,user,expand.user.name,expand.user.username',
      }),
      headers: {'Authorization': token},
    ).timeout(const Duration(seconds: 10));
    if (r.statusCode == 401 || r.statusCode == 403) throw 'Вход устарел — войди заново';
    if (r.statusCode == 404) throw 'На сервере нет таблицы рекордов — обнови Winter Chat Server через Winter Hub';
    if (r.statusCode != 200) throw 'Сервер ответил ${r.statusCode}';
    final items = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['items'] as List? ?? [];
    return [
      for (final it in items.whereType<Map>())
        (
          () {
            final u = (it['expand'] as Map?)?['user'] as Map?;
            final n = '${u?['name'] ?? ''}'.trim();
            return n.isNotEmpty ? n : '${u?['username'] ?? 'Кто-то'}';
          }(),
          (it['best'] as num?)?.toInt() ?? 0,
          it['user'] == me,
        ),
    ];
  }

  /// Результат «Забега дня» (сервер хранит лучший и его призрак).
  static Future<void> submitDaily(String day, int score, String ghost) async {
    if (!loggedIn) return;
    try {
      await http
          .post(Uri.parse('$server/api/wc/runner/daily'),
              headers: {'Content-Type': 'application/json', 'Authorization': token},
              body: jsonEncode({'day': day, 'score': score, 'ghost': ghost}))
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  /// Таблица «Забега дня»: [(имя, очки, призрак, это я)] по убыванию.
  static Future<List<(String, int, String, bool)>> daily(String day) async {
    final r = await http.get(
      Uri.parse('$server/api/collections/runner_daily/records').replace(queryParameters: {
        'filter': "day = '$day'",
        'sort': '-score',
        'perPage': '50',
        'expand': 'user',
        'fields': 'score,ghost,user,expand.user.name,expand.user.username',
      }),
      headers: {'Authorization': token},
    ).timeout(const Duration(seconds: 12));
    if (r.statusCode == 401 || r.statusCode == 403) throw 'Вход устарел — войди заново';
    if (r.statusCode == 404) throw 'Обнови Winter Chat Server через Winter Hub — в старом нет «Забега дня»';
    if (r.statusCode != 200) throw 'Сервер ответил ${r.statusCode}';
    final items = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['items'] as List? ?? [];
    return [
      for (final it in items.whereType<Map>())
        (
          () {
            final u = (it['expand'] as Map?)?['user'] as Map?;
            final n = '${u?['name'] ?? ''}'.trim();
            return n.isNotEmpty ? n : '${u?['username'] ?? 'Кто-то'}';
          }(),
          (it['score'] as num?)?.toInt() ?? 0,
          '${it['ghost'] ?? ''}',
          it['user'] == me,
        ),
    ];
  }
}
