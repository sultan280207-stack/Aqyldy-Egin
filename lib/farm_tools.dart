import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'farm_chat.dart';
import 'farm_inventory.dart';
import 'farm_library.dart';
import 'farm_livestock.dart';
import 'farm_local.dart';
import 'farm_notes.dart';
import 'farm_weather.dart';

class FarmSettings extends StatelessWidget {
  const FarmSettings({super.key, required this.reloaded});
  final Future<void> Function() reloaded;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: FarmLocale.settings,
    builder: (context, prefs, _) => NeutralFarmPage(
      title: tr('Настройки', 'Баптаулар'),
      children: [
        Text(
          tr('Язык приложения', 'Қолданба тілі'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Русский')),
            ButtonSegment(value: true, label: Text('Қазақша')),
          ],
          selected: {prefs.kazakh},
          onSelectionChanged: (v) => saveFarmAction(
            context,
            () => FarmLocale.save(prefs.copyWith(kazakh: v.first)),
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<ThemeMode>(
          initialValue: prefs.theme,
          decoration: InputDecoration(labelText: tr('Тема', 'Тақырып')),
          items: [
            DropdownMenuItem(
              value: ThemeMode.system,
              child: Text(tr('Как в телефоне', 'Телефондағыдай')),
            ),
            DropdownMenuItem(
              value: ThemeMode.light,
              child: Text(tr('Светлая', 'Ашық')),
            ),
            DropdownMenuItem(
              value: ThemeMode.dark,
              child: Text(tr('Тёмная', 'Қараңғы')),
            ),
          ],
          onChanged: (v) {
            if (v != null) {
              saveFarmAction(
                context,
                () => FarmLocale.save(prefs.copyWith(theme: v)),
              );
            }
          },
        ),
        const SizedBox(height: 14),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Размер текста', 'Мәтін өлшемі')),
          trailing: Text('${(prefs.scale * 100).round()}%'),
        ),
        Slider(
          value: prefs.scale,
          min: .9,
          max: 1.4,
          divisions: 5,
          onChanged: (v) => saveFarmAction(
            context,
            () => FarmLocale.save(prefs.copyWith(scale: v)),
          ),
        ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.auto_awesome_outlined),
          title: Text(tr('Настройки ИИ', 'ЖИ баптаулары')),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => const AiSettings(channel: farmNative),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.save_alt),
          title: Text(tr('Сохранить резервную копию', 'Сақтық көшірме жасау')),
          onTap: () => _file(context, 'backup'),
        ),
        ListTile(
          leading: const Icon(Icons.restore),
          title: Text(tr('Восстановить данные', 'Деректерді қалпына келтіру')),
          onTap: () => _restore(context),
        ),
        ListTile(
          leading: const Icon(Icons.table_chart_outlined),
          title: Text(tr('Экспорт в CSV', 'CSV файлына экспорттау')),
          onTap: () => _file(context, 'csv'),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: Text(tr('Фотографии и лицензии', 'Суреттер және лицензиялар')),
          onTap: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) => NeutralFarmPage(
                title: tr('Фотографии и лицензии', 'Суреттер және лицензиялар'),
                children: [
                  for (final data
                      in FarmImages.credits.value.values.whereType<Map>())
                    Card(
                      child: ListTile(
                        title: Text(data['title'].toString()),
                        subtitle: Text(
                          "${data['author']} · ${data['license']}"
                          "${data['modified'] == true ? tr(' · уменьшен', ' · кішірейтілген') : ''}",
                        ),
                        onTap: () async {
                          try {
                            await farmNative.invokeMethod<void>(
                              'open',
                              data['url'],
                            );
                          } catch (_) {
                            if (context.mounted) {
                              farmMessage(
                                context,
                                tr(
                                  'Ссылка недоступна.',
                                  'Сілтеме қолжетімсіз.',
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _file(BuildContext context, String kind) async {
    try {
      final payload = kind == 'csv' ? csvExport(await _legacy()) : null;
      final success = await farmNative.invokeMethod<bool>('fileExport', [
        kind,
        payload,
      ]);
      if (success == true && context.mounted) {
        farmMessage(context, tr('Файл сохранён.', 'Файл сақталды.'));
      }
    } catch (_) {
      if (context.mounted) {
        farmMessage(
          context,
          tr('Не удалось сохранить файл.', 'Файлды сақтау мүмкін болмады.'),
        );
      }
    }
  }

  Future<RowData> _legacy() async {
    final data = await farmNative.invokeMethod<String>('load');
    return data == null ? {} : RowData.from(jsonDecode(data) as Map);
  }

  Future<void> _restore(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(
          tr(
            'Восстановить резервную копию?',
            'Сақтық көшірмені қалпына келтіру керек пе?',
          ),
        ),
        content: Text(
          tr(
            'Записи хозяйства из файла заменят текущие. Ключ Gemini хранится отдельно.',
            'Файлдағы шаруашылық жазбалары ағымдағысын алмастырады. Gemini кілті бөлек сақталады.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(tr('Отмена', 'Болдырмау')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Выбрать файл', 'Файл таңдау')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final success = await farmNative.invokeMethod<bool>('fileRestore');
      if (success == true) {
        await reloaded();
        if (context.mounted) {
          farmMessage(
            context,
            tr('Данные восстановлены.', 'Деректер қалпына келтірілді.'),
          );
        }
      }
    } catch (_) {
      if (context.mounted) {
        farmMessage(
          context,
          tr(
            'Не удалось восстановить данные. Проверьте файл.',
            'Деректер қалпына келмеді. Файлды тексеріңіз.',
          ),
        );
      }
    }
  }
}

String csvExport(RowData legacy) {
  final store = FarmRecords.instance;
  final rows = <List<Object?>>[
    ['collection', 'id', 'title', 'date', 'quantity', 'unit', 'details'],
    for (final row in legacy['fields'] as List? ?? [])
      [
        'field',
        '',
        row['Название'],
        '',
        row['Площадь, га'],
        'ha',
        row['Состояние'],
      ],
    for (final row in legacy['jobs'] as List? ?? [])
      [
        'job',
        '',
        row['Название'],
        row['date'],
        '',
        '',
        row['Участок или место'],
      ],
    for (final row in legacy['stock'] as List? ?? [])
      [
        'hay',
        '',
        row['Название'],
        '',
        row['Рулоны'],
        'bale',
        row['Место хранения'],
      ],
    for (final row in store.rows('animals'))
      [
        'animal',
        row['tag'],
        row['name'],
        row['bought'],
        row['weight'],
        'kg',
        row['species'],
      ],
    for (final row in store.rows('inventory'))
      [
        'inventory',
        row['id'],
        row['name'],
        row['expires'],
        resourceBalance(row),
        row['unit'],
        row['location'],
      ],
    for (final row in store.rows('finance'))
      [
        'finance',
        row['id'],
        row['name'],
        row['date'],
        row['value'],
        'KZT',
        row['category'],
      ],
    for (final row in store.rows('calculations'))
      [
        'calculation',
        row['id'],
        row['ru'],
        row['date'],
        row['value'],
        '',
        row['result'],
      ],
    for (final row in store.rows('contacts'))
      [
        'contact',
        row['id'],
        row['name'],
        row['meeting'],
        row['price'],
        '',
        row['notes'],
      ],
    for (final row in store.rows('tractor_history'))
      [
        'tractor',
        row['id'],
        row['name'],
        row['date'],
        row['bales'],
        'bale',
        row['location'],
      ],
  ];
  String escape(Object? raw) {
    var value = raw?.toString() ?? '';
    if (RegExp(r'^[\s]*[=+\-@]').hasMatch(value) && raw is! num) {
      value = "'$value";
    }
    return '"${value.replaceAll('"', '""')}"';
  }

  return '\ufeff${rows.map((r) => r.map(escape).join(',')).join('\r\n')}';
}

const _financeTypes = {
  'income': ('Доход', 'Кіріс'),
  'expense': ('Расход', 'Шығын'),
};

class FarmStatistics extends StatelessWidget {
  const FarmStatistics({super.key, required this.fields, required this.tasks});
  final int fields, tasks;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FarmRecords.instance,
    builder: (context, _) {
      final store = FarmRecords.instance;
      final finance = store.rows('finance');
      final animals = store.rows('animals').where(animalActive).toList();
      final income = finance
          .where((r) => r['category'] == 'income')
          .fold(0.0, (n, r) => n + amount(r['value']));
      final expense = finance
          .where((r) => r['category'] == 'expense')
          .fold(0.0, (n, r) => n + amount(r['value']));
      final cap = math.max(1.0, math.max(income, expense));
      return NeutralFarmPage(
        title: tr('Статистика и финансы', 'Статистика және қаржы'),
        children: [
          Card(
            child: ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: Text(tr('Хозяйство', 'Шаруашылық')),
              subtitle: Text(
                tr(
                  '$fields участков · ${animals.length} животных · $tasks работ',
                  '$fields учаске · ${animals.length} мал · $tasks жұмыс',
                ),
              ),
            ),
          ),
          if (animals.isNotEmpty) ...[
            Text(
              tr('Поголовье по видам', 'Түрлер бойынша мал саны'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            for (final key in animals.map((r) => r['species']).toSet())
              _bar(
                context,
                optionName(species, key),
                animals.where((r) => r['species'] == key).length.toDouble(),
                animals.length.toDouble(),
              ),
          ],
          const SizedBox(height: 12),
          Text(
            tr('Доходы и расходы, ₸', 'Кіріс және шығын, ₸'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          _bar(context, tr('Доход', 'Кіріс'), income, cap),
          _bar(context, tr('Расход', 'Шығын'), expense, cap),
          ListTile(
            title: Text(tr('Прибыль', 'Пайда')),
            trailing: Text('${shortNumber(income - expense)} ₸'),
          ),
          FilledButton.icon(
            onPressed: () => _edit(context),
            icon: const Icon(Icons.add),
            label: Text(tr('Записать операцию', 'Операцияны жазу')),
          ),
          for (final r in finance)
            ListTile(
              title: Text(r['name'] as String),
              subtitle: Text(
                "${r['date']} · ${optionName(_financeTypes, r['category'])} · ${r['value']} ₸",
              ),
              onTap: () => _edit(context, r),
              trailing: IconButton(
                tooltip: tr('Удалить', 'Жою'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  if (await confirmFarmDelete(context) && context.mounted) {
                    await saveFarmAction(
                      context,
                      () => store.update('finance', r['id'] as String, null),
                    );
                  }
                },
              ),
            ),
        ],
      );
    },
  );
  Widget _bar(BuildContext context, String name, double value, double cap) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$name · ${shortNumber(value)}'),
            const SizedBox(height: 4),
            LinearProgressIndicator(
              value: (value / cap).clamp(0, 1),
              minHeight: 9,
              borderRadius: BorderRadius.circular(12),
            ),
          ],
        ),
      );
  Future<void> _edit(BuildContext context, [RowData? previous]) async {
    final row = await farmEditor(
      context,
      title: tr('Операция', 'Операция'),
      old: previous,
      fields: const {
        'name': ('Название', 'Атауы'),
        'value': ('Сумма, ₸', 'Сома, ₸'),
        'date': ('Дата', 'Күні'),
        'notes': ('Заметки', 'Жазбалар'),
      },
      requiredKeys: {'name', 'value'},
      numericKeys: {'value'},
      dateKeys: {'date'},
      categories: _financeTypes,
    );
    if (row == null || !context.mounted) return;
    final store = FarmRecords.instance;
    if ((row['date'] as String).isEmpty) row['date'] = todayIso();
    await saveFarmAction(
      context,
      () => store.update(
        'finance',
        previous?['id'] as String? ?? store.id(),
        row,
      ),
    );
  }
}

class FarmNetworkBadge extends StatelessWidget {
  const FarmNetworkBadge({super.key, required this.open});
  final VoidCallback open;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FarmWeather.instance,
    builder: (context, _) {
      final online = FarmWeather.instance.connected;
      return ActionChip(
        avatar: Icon(
          online == true
              ? Icons.cloud_done_outlined
              : online == false
              ? Icons.cloud_off_outlined
              : Icons.cloud_queue,
          size: 19,
        ),
        label: Text(switch (online) {
          true => tr('Интернет есть', 'Интернет бар'),
          false => tr('Офлайн', 'Офлайн'),
          null => tr('Погода', 'Ауа райы'),
        }),
        onPressed: open,
      );
    },
  );
}
