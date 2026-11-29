import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'engine.dart';

/// Сохранения: рекорд, снежинки, покупки, вход в Winter Chat.
class Save {
  static Map<String, dynamic> data = {};
  static File? _file;

  static Future<void> load() async {
    try {
      final dir = await getApplicationSupportDirectory();
      _file = File('${dir.path}${Platform.pathSeparator}winter_runner.json');
      if (await _file!.exists()) data = jsonDecode(await _file!.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      data = {};
    }
  }

  static Future<void> flush() async {
    final f = _file;
    if (f == null) return;
    try {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(data), flush: true);
      await tmp.rename(f.path);
    } catch (_) {}
  }

  static int getInt(String k, [int d = 0]) => (data[k] as num?)?.toInt() ?? d;
  static String getStr(String k, [String d = '']) => data[k]?.toString() ?? d;
  static Future<void> set(String k, Object? v) async {
    data[k] = v;
    await flush();
  }

  static int get best => getInt('best');
  static int get bank => getInt('bank'); // снежинки на счету
  static int get runs => getInt('runs');
  static String get skin => getStr('skin', 'ice');
  static List<String> get ownedSkins => [...(data['skins'] as List? ?? const ['ice']).map((e) => '$e')];
  static bool get sound => data['sound'] != false;

  static Perks get perks => Perks(
        magnetLevel: getInt('magnet'),
        doubleLevel: getInt('double'),
        startShield: getInt('shieldStart') > 0,
      );

  /// Итог забега: возвращает true, если новый рекорд.
  static Future<bool> finishRun(int score, int flakes, double meters) async {
    data['runs'] = runs + 1;
    data['bank'] = bank + flakes;
    data['flakesTotal'] = getInt('flakesTotal') + flakes;
    data['meters'] = getInt('meters') + meters.round();
    final record = score > best;
    if (record) data['best'] = score;
    await flush();
    return record;
  }

  /// Покупка: снять снежинки, если хватает.
  static Future<bool> spend(int price) async {
    if (bank < price) return false;
    data['bank'] = bank - price;
    await flush();
    return true;
  }
}
