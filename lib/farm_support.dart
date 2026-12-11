import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'farm_livestock.dart';
import 'farm_local.dart';

typedef Aid = ({
  String id,
  String category,
  (String, String) name,
  String url,
  (String, String) description,
  (String, String) documents,
});
const _categories = {
  'all': ('Все', 'Барлығы'),
  'subsidy': ('Субсидии', 'Субсидиялар'),
  'credit': ('Льготные кредиты', 'Жеңілдікті несиелер'),
  'leasing': ('Лизинг техники', 'Техника лизингі'),
  'livestock': ('Животноводство', 'Мал шаруашылығы'),
};
const _aid = <Aid>[
  (
    id: 'crops',
    category: 'subsidy',
    name: ('Приоритетные культуры', 'Басым дақылдар'),
    url: 'https://www.gov.kz/services/3377',
    description: (
      'Госуслуга по субсидированию производства приоритетных культур. Проверьте региональные условия на портале.',
      'Басым дақылдар өндірісін субсидиялау қызметі. Өңірлік шарттарды порталда тексеріңіз.',
    ),
    documents: (
      'Для подачи нужна ЭЦП и электронная заявка через Gosagro. Перечень подтверждений указан в форме услуги.',
      'Өтінімге ЭЦҚ және Gosagro арқылы электрондық өтінім керек. Растайтын құжаттар қызмет нысанында көрсетіледі.',
    ),
  ),
  (
    id: 'investment',
    category: 'subsidy',
    name: ('Инвестиции в АПК', 'АӨК инвестициялары'),
    url: 'https://www.gov.kz/services/3854',
    description: (
      'Возмещение части расходов при инвестициях в АПК. Применимость определяется правилами и паспортом проекта.',
      'АӨК инвестициясы шығынының бір бөлігін өтеу. Қолданылуы қағидалар мен жоба паспортына байланысты.',
    ),
    documents: (
      'ЭЦП, электронная заявка и документы, подтверждающие расходы, по правилам выбранного направления.',
      'ЭЦҚ, электрондық өтінім және таңдалған бағыт қағидаларына сай шығындарды растайтын құжаттар.',
    ),
  ),
  (
    id: 'animals',
    category: 'livestock',
    name: ('Племенное животноводство', 'Асыл тұқымды мал шаруашылығы'),
    url: 'https://www.gov.kz/services/3388',
    description: (
      'Субсидирование развития племенного поголовья и повышения продуктивности. Направления различаются по видам работ.',
      'Асыл тұқымды малды дамыту және өнімділікті арттыру субсидиясы. Бағыттар жұмыс түріне қарай өзгереді.',
    ),
    documents: (
      'ЭЦП и заявка в Gosagro. Сведения о хозяйстве и поголовье проверяются по правилам выбранного направления.',
      'ЭЦҚ және Gosagro өтінімі. Шаруашылық пен мал туралы мәлімет таңдалған бағыт қағидалары бойынша тексеріледі.',
    ),
  ),
  (
    id: 'credit',
    category: 'credit',
    name: ('Финансирование АПК', 'АӨК қаржыландыруы'),
    url: 'https://baiterek.gov.kz/ru/instrumenty-podderzhki-kholdinga/finansirovanie-agropromyshlennogo-kompleksa/',
    description: (
      'Холдинг «Байтерек» описывает каналы льготного финансирования АПК через Аграрную кредитную корпорацию и партнёров.',
      '«Бәйтерек» холдингі Аграрлық несие корпорациясы мен серіктестер арқылы АӨК-ті жеңілдікпен қаржыландыру жолдарын сипаттайды.',
    ),
    documents: (
      'Пакет зависит от продукта и заёмщика. Сверьте документы и условия с кредитором по ссылке.',
      'Құжаттар өнім мен қарыз алушыға байланысты. Шарт пен құжатты сілтеме арқылы кредитордан нақтылаңыз.',
    ),
  ),
  (
    id: 'leasing',
    category: 'leasing',
    name: ('Лизинг сельхозтехники', 'Ауыл шаруашылығы техникасының лизингі'),
    url: 'https://baiterek.gov.kz/ru/instrumenty-podderzhki-kholdinga/finansirovanie-agropromyshlennogo-kompleksa/',
    description: (
      'Официальное описание лизинга техники и оборудования через КазАгроФинанс.',
      'ҚазАгроҚаржы арқылы техника және жабдық лизингінің ресми сипаттамасы.',
    ),
    documents: (
      'Список документов уточняется по программе и типу техники у КазАгроФинанс.',
      'Құжаттар тізімін бағдарлама мен техника түрі бойынша ҚазАгроҚаржыдан нақтылаңыз.',
    ),
  ),
];

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  String category = 'all';
  final store = FarmRecords.instance;
  final updating = <String>{};
  String source(Aid a) => a.url.contains('/services/')
      ? '${a.url}?lang=${FarmLocale.kazakh ? 'kk' : 'ru'}'
      : a.url;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final cached = store.settings('support');
      return NeutralFarmPage(
        title: tr('Поддержка фермеров', 'Фермерлерді қолдау'),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final key in _categories.keys)
                ChoiceChip(
                  label: Text(optionName(_categories, key)),
                  selected: category == key,
                  onSelected: (_) => setState(() => category = key),
                ),
            ],
          ),
          Text(
            tr(
              'Справочник сверён 26.11.2026. Перед заявкой проверьте условия по официальной ссылке.',
              'Анықтамалық 26.11.2026 күні тексерілді. Өтінім алдында шарттарды ресми сілтемеден тексеріңіз.',
            ),
          ),
          for (final a in _aid.where(
            (a) => category == 'all' || a.category == category,
          ))
            Card(
              child: ExpansionTile(
                leading: const Icon(Icons.account_balance_outlined),
                title: Text(tr(a.name.$1, a.name.$2)),
                subtitle: Text(optionName(_categories, a.category)),
                childrenPadding: const EdgeInsets.all(14),
                children: [
                  Text(tr(a.description.$1, a.description.$2)),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('Документы', 'Құжаттар')),
                    subtitle: Text(tr(a.documents.$1, a.documents.$2)),
                  ),
                  if (cached[_cacheKey(a)] case final Map entry) ...[
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(entry['title'] as String),
                      subtitle: Text(
                        tr(
                          "Сохранено ${entry['date']}",
                          "Сақталды ${entry['date']}",
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () => _open(source(a)),
                          icon: const Icon(Icons.open_in_new),
                          label: Text(
                            tr('Официальный источник', 'Ресми дереккөз'),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: updating.contains(a.id)
                              ? null
                              : () => _cache(a),
                          icon: const Icon(Icons.refresh),
                          label: Text(
                            tr(
                              'Сохранить сведения сайта',
                              'Сайт мәліметін сақтау',
                            ),
                          ),
                        ),
                      ],
                    ),
                    for (final item
                        in (entry['steps'] as List? ?? []).whereType<String>())
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.description_outlined),
                        title: Text(item),
                      ),
                  ],
                ],
              ),
            ),
          TextButton.icon(
            onPressed: () => _open('https://gosagro.kz/'),
            icon: const Icon(Icons.launch),
            label: const Text('Gosagro'),
          ),
        ],
      );
    },
  );

  Future<void> _open(String url) async {
    try {
      await farmNative.invokeMethod<void>('open', url);
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr('Не удалось открыть источник.', 'Дереккөз ашылмады.'),
        );
      }
    }
  }

  String _cacheKey(Aid a) => "${a.id}/${FarmLocale.kazakh ? 'kk' : 'ru'}";

  Future<void> _cache(Aid a) async {
    final uri = source(a);
    final key = _cacheKey(a);
    setState(() => updating.add(a.id));
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final material = await (() async {
        final request = await client.getUrl(Uri.parse(uri));
        final response = await request.close();
        if (response.statusCode != 200) {
          throw HttpException('HTTP ${response.statusCode}');
        }
        final out = StringBuffer();
        await for (final chunk in response.transform(
          const Utf8Decoder(allowMalformed: true),
        )) {
          out.write(chunk);
          if (out.length >= 500000) {
            break;
          }
        }
        final html = out.toString();
        final match = RegExp(
          r'<title[^>]*>([\s\S]*?)</title>',
          caseSensitive: false,
        ).firstMatch(html);
        final label = match
            ?.group(1)
            ?.replaceAll(RegExp(r'\s+'), ' ')
            .replaceAll('&amp;', '&')
            .replaceAll('&quot;', '"')
            .trim();
        if (label == null || label.isEmpty || label.length > 350) {
          throw const FormatException('title');
        }
        final stepsSection =
            RegExp(
              r'<ol[^>]*class="[^"]*\bsteps\b[^"]*"[^>]*>([\s\S]*?)</ol>',
              caseSensitive: false,
            ).firstMatch(html)?.group(1) ??
            '';
        final steps = RegExp(r'<li[^>]*>([\s\S]*?)</li>', caseSensitive: false)
            .allMatches(stepsSection)
            .map((match) => cleanText(match.group(1)!))
            .where((line) => line.isNotEmpty && line.length <= 500)
            .take(12)
            .toList();
        return {'title': label, 'steps': steps, 'date': todayIso(), 'url': uri};
      })().timeout(const Duration(seconds: 12));
      final local = store.settings('support');
      await store.replace('support', {...local, key: material});
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr(
            'Сайт недоступен. Справочник остаётся доступным офлайн.',
            'Сайт қолжетімсіз. Анықтамалық офлайн қолжетімді.',
          ),
        );
      }
    } finally {
      client.close(force: true);
      if (mounted) setState(() => updating.remove(a.id));
    }
  }

  String cleanText(String html) => html
      .replaceAll(RegExp(r'<[^>]+>'), ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&quot;', '"')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
