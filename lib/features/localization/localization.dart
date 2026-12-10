import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../risk_assessment/domain/risk_engine.dart';
import '../settings/settings_controller.dart';
import 'strings_en.dart';
import 'strings_more.dart';
import 'strings_ky.dart';
import 'strings_ru.dart';

Map<String, String> _more(int column) =>
    moreStrings.map((key, texts) => MapEntry(key, texts[column]));

final Map<String, Map<String, String>> allStrings = {
  'ru': {...stringsRu, ..._more(0)},
  'ky': {...stringsKy, ..._more(1)},
  'en': {...stringsEn, ..._more(2)},
};

/// Translator. Usage: `final t = ref.watch(trProvider); t('home.hello')`.
class Tr {
  const Tr(this.lang);
  final String lang;

  String call(String key, [Map<String, String> params = const {}]) {
    var text = allStrings[lang]?[key] ?? allStrings['en']![key] ?? key;
    params.forEach((name, value) {
      final shown = value.startsWith('@') ? call(value.substring(1)) : value;
      text = text.replaceAll('{$name}', shown);
    });
    return text;
  }

  String note(Note n) => call(n.key, n.params);
}

final trProvider = Provider<Tr>((ref) => Tr(ref.watch(
    settingsProvider.select((s) => s.valueOrNull?.language ?? 'ru'))));
