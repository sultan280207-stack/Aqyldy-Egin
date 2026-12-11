import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'farm_chat.dart';

import 'farm_ages.dart';
import 'farm_livestock.dart';
import 'farm_local.dart';
import 'farm_poultry.dart';

const feeds = {
  'poultry_feed': ('Комбикорм для кур', 'Тауыққа арналған құрама жем'),
  'hay': ('Сено', 'Шөп'),
  'grain': ('Зерно', 'Астық'),
  'mix': ('Комбикорм', 'Құрама жем'),
};
const winterChecklist = [
  (
    'Устранить сквозняки и проверить вентиляцию',
    'Өтпе желді азайтып, желдетуді тексеру',
  ),
  ('Подготовить сухую подстилку', 'Құрғақ төсеніш дайындау'),
  (
    'Проверить водопой и защиту труб от замерзания',
    'Суат пен құбырлардың қатудан қорғалуын тексеру',
  ),
  (
    'Проверить сухость склада и доступ к кормам',
    'Қойманың құрғақтығын және азыққа қолжетімділікті тексеру',
  ),
  (
    'Проверить проходы, освещение и план на непогоду',
    'Өтетін жолдарды, жарықты және қолайсыз ауа райы жоспарын тексеру',
  ),
];

class FeedBalance {
  const FeedBalance(this.required, this.stock, this.price);
  final double required, stock, price;
  double get missing => math.max(0, required - stock);
  double get cost => missing * price;
}

Map<String, FeedBalance> computeWinter({
  required Iterable<RowData> animals,
  required RowData plan,
  required Map<String, double> stock,
  Iterable<RowData> poultryGroups = const [],
}) {
  final norms = plan['norms'] as Map? ?? {};
  final prices = plan['prices'] as Map? ?? {};
  final days = amount(plan['days']);
  final extra = 1 + amount(plan['reserve']) / 100;
  return {
    for (final f in feeds.keys)
      f: FeedBalance(
        (animals
                    .where(animalActive)
                    .fold(0.0, (sum, a) => sum + _animalNorm(norms, a, f)) +
                (f == 'poultry_feed'
                    ? poultryGroups.fold<double>(
                        0,
                        (sum, row) =>
                            sum +
                            rationValue(row['feedGrams']) *
                                amount(row['heads']) /
                                1000,
                      )
                    : 0)) *
            days *
            extra,
        stock[f] ?? 0,
        amount(prices[f]),
      ),
  };
}

double _animalNorm(Map norms, RowData animal, String feed) {
  final species = animal['species'];
  final age = animalAge(animal);
  final broad = age == null ? '' : (age < 1 ? 'young' : 'adult');
  final stage = recordedStage(animal)?.id;
  final suggested = species == 'chicken' && feed == 'poultry_feed'
      ? rationValue(animal['feedGrams']) / 1000
      : 0.0;
  return amount(
    (norms[animal['id']] as Map?)?[feed] ??
        (stage == null
            ? null
            : (norms['$species:stage:$stage'] as Map?)?[feed]) ??
        (norms['$species:$broad'] as Map?)?[feed] ??
        (norms[species] as Map?)?[feed] ??
        suggested,
  );
}

class WinterPlanner extends StatefulWidget {
  const WinterPlanner({
    super.key,
    required this.stock,
    required this.openLivestock,
    this.openPoultry,
  });
  final Map<String, double> stock;
  final VoidCallback openLivestock;
  final VoidCallback? openPoultry;
  @override
  State<WinterPlanner> createState() => _WinterPlannerState();
}

class _WinterPlannerState extends State<WinterPlanner> {
  final store = FarmRecords.instance;
  late RowData plan = store.settings('winter_plan');
  late final days = TextEditingController(text: plan['days']?.toString() ?? '');
  late final reserve = TextEditingController(
    text: plan['reserve']?.toString() ?? '',
  );
  late final bale = TextEditingController(text: plan['bale']?.toString() ?? '');
  late final costs = {
    for (final f in feeds.keys)
      f: TextEditingController(
        text: (plan['prices'] as Map?)?[f]?.toString() ?? '',
      ),
  };
  final form = GlobalKey<FormState>();
  bool saving = false;

  @override
  void dispose() {
    for (final c in [days, reserve, bale, ...costs.values]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save([RowData changes = const {}]) async {
    if (saving) return;
    setState(() => saving = true);
    await saveFarmAction(context, () async {
      final next = {...plan, ...changes};
      await store.replace('winter_plan', next);
      if (mounted) setState(() => plan = next);
    });
    if (mounted) setState(() => saving = false);
  }

  Future<void> _norm(String key, String label) async {
    final normList = RowData.from(plan['norms'] as Map? ?? {});
    final previous = normList[key] as Map? ?? {};
    final result = await showDialog<RowData>(
      context: context,
      builder: (_) => _NormDialog(label: label, previous: previous),
    );
    if (result != null && mounted) {
      await _save({
        'norms': {...normList, key: result},
      });
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final animals = store.rows('animals').where(animalActive).toList();
      final groups = store.rows('poultry_groups');
      final data = computeWinter(
        animals: animals,
        plan: plan,
        stock: widget.stock,
        poultryGroups: groups,
      );
      final checks = (plan['checks'] as List? ?? []).cast<int>().toSet();
      final normList = plan['norms'] as Map? ?? {};
      final missingGroups = animals
          .where(
            (row) => feeds.keys.every(
              (feed) => _animalNorm(normList, row, feed) == 0,
            ),
          )
          .length;
      final missingPoultry = groups
          .where((row) => rationValue(row['feedGrams']) == 0)
          .length;
      final hasPlan =
          amount(plan['days']) > 0 &&
          (animals.isNotEmpty || groups.isNotEmpty) &&
          missingGroups == 0 &&
          missingPoultry == 0;
      final cover = hasPlan
          ? data.values
                .where((v) => v.required > 0)
                .map((v) => (v.stock / v.required).clamp(0.0, 1.0))
                .fold<double>(1, math.min)
          : 0.0;
      final progress = ((cover + checks.length / winterChecklist.length) * 50)
          .round();
      final baleMass = amount(plan['bale']);
      return Form(
        key: form,
        child: NeutralFarmPage(
          title: tr('План зимовки', 'Қыстату жоспары'),
          children: [
            if (widget.openPoultry != null)
              ListTile(
                leading: const Icon(Icons.egg_outlined),
                title: Text(
                  tr(
                    'Подготовка курятника к зиме',
                    'Тауық қорасын қысқа дайындау',
                  ),
                ),
                subtitle: missingPoultry == 0
                    ? null
                    : Text(
                        tr(
                          'Групп без нормы: $missingPoultry',
                          'Жем мөлшері көрсетілмеген топ: $missingPoultry',
                        ),
                      ),
                trailing: const Icon(Icons.chevron_right),
                onTap: widget.openPoultry,
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Готовность · $progress%', 'Дайындық · $progress%'),
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: progress / 100),
                    const SizedBox(height: 8),
                    Text(
                      tr(
                        'Половина оценки за запасы, половина за подготовку помещений.',
                        'Бағаның жартысы азық қорына, жартысы қораны дайындауға беріледі.',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.pets_outlined),
              title: Text(
                tr(
                  'Поголовье · ${animals.length}',
                  'Мал саны · ${animals.length}',
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: widget.openLivestock,
            ),
            Text(
              tr(
                'Укажите согласованные с ветеринаром нормы. Расчёт показывает потребность по вашим данным.',
                'Ветеринармен келісілген нормаларды енгізіңіз. Есеп сіздің деректеріңіз бойынша қажеттілікті көрсетеді.',
              ),
            ),
            if (missingGroups > 0)
              Text(
                tr(
                  'Для $missingGroups животных нормы не заданы.',
                  '$missingGroups мал үшін норма көрсетілмеді.',
                ),
              ),
            for (final key
                in animals.map((a) => a['species'] as String).toSet())
              ExpansionTile(
                title: Text(
                  '${optionName(species, key)} · ${animals.where((a) => a['species'] == key).length}',
                ),
                subtitle: Text(
                  _summary(animals.where((a) => a['species'] == key).toList()),
                ),
                children: [
                  ListTile(
                    title: Text(
                      tr('Общая норма по виду', 'Түр бойынша жалпы норма'),
                    ),
                    onTap: () => _norm(key, optionName(species, key)),
                  ),
                  for (final (stage, ru, kk) in [
                    ('young', 'Молодняк до 1 года', '1 жасқа дейінгі төл'),
                    ('adult', 'Старше 1 года', '1 жастан үлкен'),
                  ])
                    ListTile(
                      title: Text(tr(ru, kk)),
                      onTap: () => _norm('$key:$stage', tr(ru, kk)),
                    ),
                  for (final a in animals.where((x) => x['species'] == key))
                    ListTile(
                      title: Text(animalName(a)),
                      subtitle: Text(tr('Индивидуальная норма', 'Жеке норма')),
                      onTap: () => _norm(a['id'] as String, animalName(a)),
                    ),
                  for (final stage in stagesFor(key))
                    if (animals.any(
                      (a) =>
                          a['species'] == key &&
                          recordedStage(a)?.id == stage.id,
                    ))
                      ListTile(
                        title: Text(stageTitle(stage)),
                        onTap: () =>
                            _norm('$key:stage:${stage.id}', stageTitle(stage)),
                      ),
                ],
              ),
            const SizedBox(height: 10),
            for (final (controller, ru, kk) in [
              (days, 'Длительность зимовки, дней', 'Қыстау ұзақтығы, күн'),
              (reserve, 'Резерв, %', 'Қор, %'),
              (bale, 'Средний вес рулона, кг', 'Орамның орташа салмағы, кг'),
              for (final f in feeds.keys)
                (costs[f]!, '${feeds[f]!.$1}, ₸/кг', '${feeds[f]!.$2}, ₸/кг'),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _number(
                  controller,
                  tr(ru, kk),
                  required: controller == days,
                ),
              ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () {
                      if (form.currentState!.validate()) {
                        _save({
                          'days': days.text,
                          'reserve': reserve.text,
                          'bale': bale.text,
                          'prices': {
                            for (final f in feeds.keys) f: costs[f]!.text,
                          },
                        });
                      }
                    },
              child: Text(
                tr('Сохранить и пересчитать', 'Сақтау және қайта есептеу'),
              ),
            ),
            if (amount(plan['days']) > 0) ...[
              for (final e in data.entries)
                Card(
                  child: ListTile(
                    leading: Icon(
                      e.value.missing > 0
                          ? Icons.warning_amber
                          : Icons.inventory_2_outlined,
                    ),
                    title: Text(optionName(feeds, e.key)),
                    subtitle: Text(
                      tr(
                        'Нужно ${shortNumber(e.value.required)} кг · На складе ${shortNumber(e.value.stock)} кг\nДефицит ${shortNumber(e.value.missing)} кг · Закупка ${shortNumber(e.value.cost)} ₸',
                        'Қажет ${shortNumber(e.value.required)} кг · Қоймада ${shortNumber(e.value.stock)} кг\nЖетіспейді ${shortNumber(e.value.missing)} кг · Сатып алу ${shortNumber(e.value.cost)} ₸',
                      ),
                    ),
                  ),
                ),
              if (baleMass > 0)
                Text(
                  tr(
                    'Рулоны: нужно ${(data['hay']!.required / baleMass).ceil()}, докупить ${(data['hay']!.missing / baleMass).ceil()}.',
                    'Орам: ${(data['hay']!.required / baleMass).ceil()} қажет, ${(data['hay']!.missing / baleMass).ceil()} сатып алу керек.',
                  ),
                ),
              Text(
                tr(
                  'Всего к закупке: ${shortNumber(data.values.fold(0.0, (n, f) => n + f.cost))} ₸',
                  'Жалпы сатып алу: ${shortNumber(data.values.fold(0.0, (n, f) => n + f.cost))} ₸',
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(
                  tr('Обсудить план с ИИ', 'Жоспарды ЖИ-мен талқылау'),
                ),
                onPressed: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => Scaffold(
                      appBar: AppBar(
                        title: Text(tr('Помощник ИИ', 'ЖИ көмекшісі')),
                      ),
                      body: FarmChat(
                        channel: farmNative,
                        initialPrompt: [
                          tr(
                            'Помоги проверить план зимовки:',
                            'Қыстату жоспарын тексеруге көмектес:',
                          ),
                          tr(
                            "Дней: ${plan['days']}, голов: ${animals.length}",
                            "Күн: ${plan['days']}, мал басы: ${animals.length}",
                          ),
                          for (final e in data.entries)
                            '${optionName(feeds, e.key)}: ${shortNumber(e.value.required)} / ${shortNumber(e.value.stock)} кг',
                          tr(
                            'Для каждого корма указано: потребность / запас. Что ещё учесть?',
                            'Әр азыққа қажеттілік / қор көрсетілген. Тағы нені ескеру керек?',
                          ),
                        ].join('\n'),
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const Divider(height: 30),
            Text(
              tr('Подготовка помещений', 'Қораны дайындау'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            for (final (i, label) in winterChecklist.indexed)
              CheckboxListTile(
                title: Text(tr(label.$1, label.$2)),
                value: checks.contains(i),
                onChanged: saving
                    ? null
                    : (v) {
                        if (v == true) {
                          checks.add(i);
                        } else {
                          checks.remove(i);
                        }
                        _save({'checks': checks.toList()});
                      },
              ),
            Text(
              tr(
                'Храните сухие корма с вентиляцией и защитой от осадков. Проверяйте запах, нагрев, а также следы плесени и грызунов.',
                'Құрғақ азықты желдетілетін, жауыннан қорғалған жерде сақтаңыз. Иісін, қызуын, зең мен кеміргіш іздерін тексеріңіз.',
              ),
            ),
          ],
        ),
      );
    },
  );

  String _summary(List<RowData> rows) {
    final weights = rows
        .map((r) => amount(r['weight']))
        .where((w) => w > 0)
        .toList();
    final ages = rows.map(animalAge).whereType<double>().toList();
    final w = weights.isEmpty
        ? '—'
        : shortNumber(weights.reduce((a, b) => a + b) / weights.length);
    final a = ages.isEmpty
        ? '—'
        : shortNumber(ages.reduce((a, b) => a + b) / ages.length);
    return tr(
      'Средний возраст: $a лет · Вес: $w кг',
      'Орташа жас: $a жыл · Салмақ: $w кг',
    );
  }
}

Widget _number(
  TextEditingController c,
  String label, {
  bool required = false,
}) => TextFormField(
  controller: c,
  keyboardType: const TextInputType.numberWithOptions(decimal: true),
  decoration: InputDecoration(labelText: label),
  validator: (value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty && !required) return null;
    final n = double.tryParse(text.replaceAll(',', '.'));
    return n == null || !n.isFinite || n < 0 || (required && n == 0)
        ? tr('Введите допустимое число', 'Жарамды сан енгізіңіз')
        : null;
  },
);

class _NormDialog extends StatefulWidget {
  const _NormDialog({required this.label, required this.previous});
  final String label;
  final Map previous;
  @override
  State<_NormDialog> createState() => _NormDialogState();
}

class _NormDialogState extends State<_NormDialog> {
  late final controllers = {
    for (final f in feeds.keys)
      f: TextEditingController(text: widget.previous[f]?.toString() ?? ''),
  };
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.label),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(
                'Килограммов на голову в сутки. Пустое поле наследует общую норму.',
                'Бір басқа тәулігіне килограмм. Бос жол жалпы норманы қолданады.',
              ),
            ),
            for (final f in feeds.keys)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _number(controllers[f]!, optionName(feeds, f)),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Отмена', 'Болдырмау')),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, {
              for (final f in feeds.keys)
                if (controllers[f]!.text.trim().isNotEmpty)
                  f: controllers[f]!.text,
            });
          }
        },
        child: Text(tr('Сохранить', 'Сақтау')),
      ),
    ],
  );
}
