import 'package:flutter/material.dart';

import 'farm_chat.dart';
import 'farm_livestock.dart' show NeutralFarmPage;
import 'farm_local.dart';
import 'farm_poultry.dart';

typedef Labels = (String, String);
typedef Calc = ({
  String id,
  Labels label,
  List<Labels> inputs,
  Labels unit,
  double Function(List<double>) run,
});
const kg = ('кг', 'кг');
const money = ('₸', '₸');
const heads = ('Животных, голов', 'Мал саны, бас');
const days = ('Дней', 'Күн');
const hayNorm = ('Сена на голову в сутки, кг', 'Бір басқа тәулігіне шөп, кг');
const bales = ('Количество рулонов', 'Орам саны');
const baleWeight = ('Вес рулона, кг', 'Орам салмағы, кг');
const hectares = ('Площадь, га', 'Аудан, га');
const hours = ('Рабочее время, ч', 'Жұмыс уақыты, сағ');
const distance = ('Расстояние, км', 'Қашықтық, км');

final calculators = <Calc>[
  (
    id: 'winter',
    label: ('Сено на зиму', 'Қысқа шөп'),
    inputs: [heads, days, hayNorm, ('Резерв, %', 'Қор, %')],
    unit: kg,
    run: (v) => v[0] * v[1] * v[2] * (1 + v[3] / 100),
  ),
  (
    id: 'bales',
    label: (
      'Рулоны в килограммы и тонны',
      'Орамды килограмм мен тоннаға аудару',
    ),
    inputs: [bales, baleWeight],
    unit: kg,
    run: (v) => v[0] * v[1],
  ),
  (
    id: 'haycost',
    label: ('Стоимость сена', 'Шөп құны'),
    inputs: [bales, ('Стоимость рулона, ₸', 'Орам бағасы, ₸')],
    unit: money,
    run: (v) => v[0] * v[1],
  ),
  (
    id: 'feed',
    label: ('Корм для животных', 'Мал азығы'),
    inputs: [
      heads,
      days,
      ('Корма на голову в сутки, кг', 'Бір басқа тәулігіне азық, кг'),
    ],
    unit: kg,
    run: (v) => v[0] * v[1] * v[2],
  ),
  (
    id: 'water',
    label: ('Потребность в воде', 'Су қажеттілігі'),
    inputs: [
      heads,
      days,
      ('Воды на голову в сутки, л', 'Бір басқа тәулігіне су, л'),
    ],
    unit: ('л', 'л'),
    run: (v) => v[0] * v[1] * v[2],
  ),
  (
    id: 'diesel',
    label: ('Расход дизеля', 'Дизель шығыны'),
    inputs: [hours, ('Расход дизеля, л/ч', 'Дизель шығыны, л/сағ')],
    unit: ('л', 'л'),
    run: (v) => v[0] * v[1],
  ),
  (
    id: 'tractor',
    label: ('Стоимость работы трактора', 'Трактор жұмысының құны'),
    inputs: [
      hours,
      ('Тариф за час, ₸', 'Сағаттық тариф, ₸'),
      ('Дополнительные расходы, ₸', 'Қосымша шығын, ₸'),
    ],
    unit: money,
    run: (v) => v[0] * v[1] + v[2],
  ),
  (
    id: 'time',
    label: ('Время обработки поля', 'Танап өңдеу уақыты'),
    inputs: [hectares, ('Производительность, га/ч', 'Өнімділік, га/сағ')],
    unit: ('ч', 'сағ'),
    run: (v) => v[1] == 0 ? double.nan : v[0] / v[1],
  ),
  (
    id: 'area',
    label: ('Площадь прямоугольного участка', 'Тікбұрышты учаскенің ауданы'),
    inputs: [('Длина, м', 'Ұзындығы, м'), ('Ширина, м', 'Ені, м')],
    unit: ('га', 'га'),
    run: (v) => v[0] * v[1] / 10000,
  ),
  (
    id: 'seed',
    label: ('Количество семян', 'Тұқым мөлшері'),
    inputs: [hectares, ('Норма высева, кг/га', 'Себу нормасы, кг/га')],
    unit: kg,
    run: (v) => v[0] * v[1],
  ),
  (
    id: 'yield',
    label: ('Урожайность', 'Өнімділік'),
    inputs: [('Собрано зерна, т', 'Жиналған астық, т'), hectares],
    unit: ('т/га', 'т/га'),
    run: (v) => v[1] == 0 ? double.nan : v[0] / v[1],
  ),
  (
    id: 'profit',
    label: ('Доходы, расходы и прибыль', 'Кіріс, шығын және пайда'),
    inputs: [('Выручка, ₸', 'Түсім, ₸'), ('Расходы, ₸', 'Шығын, ₸')],
    unit: money,
    run: (v) => v[0] - v[1],
  ),
  (
    id: 'delivery',
    label: ('Стоимость доставки', 'Жеткізу құны'),
    inputs: [
      distance,
      ('Тариф за километр, ₸', 'Километр тарифі, ₸'),
      ('Погрузка и фиксированные расходы, ₸', 'Тиеу және тұрақты шығын, ₸'),
    ],
    unit: money,
    run: (v) => v[0] * v[1] + v[2],
  ),
];

class CalculatorsPage extends StatelessWidget {
  const CalculatorsPage({super.key, this.initialBales, this.initialWeight});
  final double? initialBales, initialWeight;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FarmRecords.instance,
    builder: (context, _) => NeutralFarmPage(
      title: tr('Калькуляторы', 'Калькуляторлар'),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.egg_outlined),
            title: Text(tr('Корм и вода для кур', 'Тауыққа жем мен су')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push<void>(
              context,
              MaterialPageRoute(builder: (_) => const PoultryPage()),
            ),
          ),
        ),
        for (final calc in calculators)
          Card(
            child: ListTile(
              leading: const Icon(Icons.calculate_outlined),
              title: Text(tr(calc.label.$1, calc.label.$2)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => _Calculate(
                    calc: calc,
                    initial: calc.id == 'bales'
                        ? [initialBales, initialWeight]
                        : const [],
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(height: 14),
        Text(
          tr('Сохранённые расчёты', 'Сақталған есептер'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        for (final row in FarmRecords.instance.rows('calculations'))
          ListTile(
            title: Text(tr(row['ru'] as String, row['kk'] as String)),
            subtitle: Text('${row['result']} · ${row['date']}'),
            trailing: IconButton(
              tooltip: tr('Удалить', 'Жою'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () => saveFarmAction(
                context,
                () => FarmRecords.instance.update(
                  'calculations',
                  row['id'] as String,
                  null,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Calculate extends StatefulWidget {
  const _Calculate({required this.calc, required this.initial});
  final Calc calc;
  final List<double?> initial;
  @override
  State<_Calculate> createState() => _CalculateState();
}

class _CalculateState extends State<_Calculate> {
  final form = GlobalKey<FormState>();
  late final inputs = List.generate(
    widget.calc.inputs.length,
    (i) => TextEditingController(
      text: i < widget.initial.length && widget.initial[i] != null
          ? shortNumber(widget.initial[i]!)
          : '',
    ),
  );
  double? output;
  @override
  void dispose() {
    for (final c in inputs) {
      c.dispose();
    }
    super.dispose();
  }

  String resultText(double value) =>
      '${shortNumber(value)} ${tr(widget.calc.unit.$1, widget.calc.unit.$2)}'
      '${widget.calc.id == 'bales' ? ' · ${shortNumber(value / 1000)} т' : ''}';

  @override
  Widget build(BuildContext context) {
    final result = output;
    final calc = widget.calc;
    return Form(
      key: form,
      child: NeutralFarmPage(
        title: tr(calc.label.$1, calc.label.$2),
        children: [
          for (final (i, label) in calc.inputs.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextFormField(
                controller: inputs[i],
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(labelText: tr(label.$1, label.$2)),
                onChanged: (_) {
                  if (output != null) setState(() => output = null);
                },
                validator: (v) {
                  final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                  return n == null || !n.isFinite || n < 0
                      ? tr(
                          'Введите число от нуля',
                          'Нөлден басталатын сан енгізіңіз',
                        )
                      : null;
                },
              ),
            ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              final calculated = calc.run(
                inputs.map((c) => amount(c.text)).toList(),
              );
              if (!calculated.isFinite) {
                farmMessage(
                  context,
                  tr(
                    'Проверьте исходные числа и делитель.',
                    'Бастапқы сандар мен бөлгішті тексеріңіз.',
                  ),
                );
                return;
              }
              setState(() => output = calculated);
            },
            child: Text(tr('Рассчитать', 'Есептеу')),
          ),
          if (result != null) ...[
            Card(
              child: ListTile(
                leading: const Icon(Icons.assessment_outlined),
                title: Text(
                  resultText(result),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: Text(tr('Сохранить', 'Сақтау')),
                  onPressed: () => saveFarmAction(context, () async {
                    final store = FarmRecords.instance;
                    await store.update('calculations', store.id(), {
                      'ru': calc.label.$1,
                      'kk': calc.label.$2,
                      'result': resultText(result),
                      'value': result,
                      'inputs': inputs.map((c) => c.text).toList(),
                      'date': todayIso(),
                    });
                    if (context.mounted) {
                      farmMessage(
                        context,
                        tr('Расчёт сохранён.', 'Есеп сақталды.'),
                      );
                    }
                  }),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(tr('Объяснить с ИИ', 'ЖИ-мен түсіндіру')),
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
                            tr('Объясни этот расчёт:', 'Осы есепті түсіндір:'),
                            tr(calc.label.$1, calc.label.$2),
                            for (final (i, field) in calc.inputs.indexed)
                              '${tr(field.$1, field.$2)}: ${inputs[i].text}',
                            '${tr('Результат', 'Нәтиже')}: ${resultText(result)}',
                          ].join('\n'),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
