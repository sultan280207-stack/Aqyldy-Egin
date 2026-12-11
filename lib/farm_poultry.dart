import 'package:flutter/material.dart';

import 'farm_ages.dart';
import 'farm_livestock.dart';
import 'farm_local.dart';

const poultryNames = {
  'chicken': ('Курица', 'Тауық'),
  'turkey': ('Индейка', 'Күркетауық'),
  'duck': ('Утка', 'Үйрек'),
  'goose': ('Гусь', 'Қаз'),
  'quail': ('Перепелка', 'Бөдене'),
};

String get poultryTitle => tr('Птицеводство', 'Құс шаруашылығы');

const _birdPhotos = {
  'turkey': (
    'f/f3/Domestic_Bronze_Turkey_%281333757314%29.jpg',
    'Jean / Just chaos',
  ),
  'duck': (
    '9/94/Domestic_Mallard_aka_Pekin_Duck_%2850279370868%29.jpg',
    'Don Green / Channel City Camera Club',
  ),
  'goose': ('b/b1/Toulouse_Goose_and_Duck.jpg', 'Jim Linwood'),
  'quail': ('d/db/Japanese_Quail.jpg', 'Ingrid Taylar'),
};

class PoultryReferencePhoto extends StatelessWidget {
  const PoultryReferencePhoto({super.key, required this.species});
  final String species;

  @override
  Widget build(BuildContext context) {
    final photo = _birdPhotos[species];
    if (photo == null) return const SizedBox.shrink();
    final source =
        'https://commons.wikimedia.org/wiki/File:${photo.$1.split('/').last}';
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            'https://upload.wikimedia.org/wikipedia/commons/${photo.$1}',
            height: 216,
            width: double.infinity,
            fit: BoxFit.contain,
            semanticLabel: tr(
              poultryNames[species]!.$1,
              poultryNames[species]!.$2,
            ),
            errorBuilder: (_, _, _) => Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                tr(
                  'Фото доступно через интернет',
                  'Сурет интернет арқылы қолжетімді',
                ),
              ),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            TextButton(
              onPressed: () => farmNative.invokeMethod<void>('open', source),
              child: Text(photo.$2),
            ),
            TextButton(
              onPressed: () => farmNative.invokeMethod<void>(
                'open',
                'https://creativecommons.org/licenses/by/2.0/',
              ),
              child: const Text('CC BY 2.0'),
            ),
          ],
        ),
      ],
    );
  }
}

class PoultryAnatomy extends StatelessWidget {
  const PoultryAnatomy({super.key, required this.species});
  final String species;

  @override
  Widget build(BuildContext context) {
    final waterfowl = species == 'duck' || species == 'goose';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Text(
              tr('Схема внешнего строения', 'Сыртқы дене құрылысының сызбасы'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            SizedBox(
              width: 260,
              height: 148,
              child: CustomPaint(
                painter: _BirdDiagram(
                  species,
                  Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.center,
              children: [
                Text(tr('1 · Клюв', '1 · Тұмсық')),
                Text(tr('2 · Крыло', '2 · Қанат')),
                Text(
                  waterfowl
                      ? tr('3 · Перепончатая лапа', '3 · Жарғақты табан')
                      : tr('3 · Лапа', '3 · Табан'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _BirdDiagram extends CustomPainter {
  const _BirdDiagram(this.species, this.color);
  final String species;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 260, size.height / 148);
    final aquatic = species == 'duck' || species == 'goose';
    final height = switch (species) {
      'goose' => 32.0,
      'turkey' => 37.0,
      'duck' => 52.0,
      _ => 62.0,
    };
    final body = Paint()..color = color.withValues(alpha: .22);
    final line = Paint()
      ..color = color
      ..strokeWidth = 2;
    final wing = Paint()..color = color.withValues(alpha: .52);
    canvas.drawOval(const Rect.fromLTWH(56, 66, 127, 53), body);
    final neck = Path()
      ..moveTo(145, 75)
      ..quadraticBezierTo(169, 66, 177, height)
      ..quadraticBezierTo(194, height - 8, 196, height + 10)
      ..quadraticBezierTo(187, 81, 173, 101)
      ..close();
    canvas.drawPath(neck, body);
    canvas.drawCircle(Offset(189, height + 4), 2, line);
    canvas.drawPath(
      Path()
        ..moveTo(194, height + 7)
        ..lineTo(aquatic ? 220 : 207, height + 13)
        ..lineTo(195, height + 16)
        ..close(),
      wing,
    );
    canvas.drawOval(const Rect.fromLTWH(84, 77, 69, 27), wing);
    if (species == 'turkey') {
      canvas.drawArc(
        const Rect.fromLTWH(28, 31, 64, 69),
        2.35,
        3.8,
        true,
        wing,
      );
    }
    for (final x in [107.0, 130.0]) {
      canvas.drawLine(Offset(x, 117), Offset(x, 134), line);
      if (aquatic) {
        canvas.drawPath(
          Path()
            ..moveTo(x, 132)
            ..lineTo(x + 13, 137)
            ..lineTo(x - 1, 139)
            ..close(),
          wing,
        );
      } else {
        canvas.drawLine(Offset(x, 134), Offset(x + 12, 136), line);
        canvas.drawLine(Offset(x, 134), Offset(x - 5, 137), line);
      }
    }
    for (final (number, origin, endpoint) in [
      ('1', const Offset(226, 18), Offset(203, height + 11)),
      ('2', const Offset(73, 36), const Offset(103, 84)),
      ('3', const Offset(179, 134), const Offset(140, 135)),
    ]) {
      canvas.drawLine(origin, endpoint, line);
      final text = TextPainter(
        text: TextSpan(
          text: number,
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.drawCircle(origin, 10, line);
      text.paint(canvas, origin - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(_BirdDiagram oldDelegate) =>
      species != oldDelegate.species || color != oldDelegate.color;
}

const poultryCare = {
  'chicken': (
    'Леггорн — яичная порода, корниш — мясная, плимутрок — мясо-яичная. Молодняку дают фазовый корм; несушкам — рацион для кладки. Для инкубации нужны оплодотворённые яйца.',
    'Леггорн — жұмыртқа, корниш — ет, плимутрок — ет-жұмыртқа бағытындағы тұқым. Жас құсқа кезеңдік жем, мекиенге жұмыртқалау рационы қажет. Инкубацияға ұрықтанған жұмыртқа керек.',
  ),
  'turkey': (
    'Бронзовая широкогрудая индейка — мясного направления. Индюшатам нужен стартер для индеек. Молодняк держат в сухом тёплом брудере. При разведении учитывают размер производителей, а инкубацию ведут по режиму для индюшиных яиц.',
    'Кең кеуделі қола күркетауық ет бағытында өсіріледі. Балапандарға күркетауық стартері және құрғақ жылы брудер қажет. Көбейтуде ата-аналық құстардың өлшемін, инкубацияда осы түрге арналған режимді ескеріңіз.',
  ),
  'duck': (
    'Пекинская утка — мясная, индийский бегунок — яичного направления. Уткам нужна вода, чтобы погружать клюв и очищать ноздри. Организуйте дренаж у поилок. Мускусная утка отличается от обычной домашней утки сроком инкубации.',
    'Бейжің үйрегі — ет, үнді жүйрігі — жұмыртқа бағытындағы тұқым. Үйрек тұмсығын батырып, танауын тазалай алатындай су қажет. Суат маңында су ағатын жол жасаңыз. Жұпар үйректің инкубация мерзімі өзгеше.',
  ),
  'goose': (
    'Тулузских гусей разводят на мясо. Гуси используют пастбище, а потребность в добавочном корме зависит от возраста и качества травостоя. Для размножения учитывают сезонность кладки и обеспечивают чистые сухие гнёзда.',
    'Тулуза қаздарын ет үшін өсіреді. Қаздар жайылымды пайдаланады, қосымша жем мөлшері жасына және шөп сапасына байланысты. Көбейтуде жұмыртқалаудың маусымдылығын ескеріп, таза құрғақ ұя дайындаңыз.',
  ),
  'quail': (
    'Японского перепела разводят для яиц и мяса. Используйте корм для перепелов соответствующей фазы. Обустройте безопасный верх вольера, чтобы птицы не травмировались при резком взлёте. Яйца инкубируют в режиме для перепелов.',
    'Жапон бөденесін жұмыртқа мен ет үшін өсіреді. Өсу кезеңіне сай бөдене жемін қолданыңыз. Құс күрт ұшқанда жарақат алмауы үшін қораның төбесін қауіпсіз етіңіз. Жұмыртқаны бөденеге арналған режимде басыңыз.',
  ),
};

const coopWinter = (
  'Поддерживайте сухую подстилку, вентиляцию без прямого сквозняка и доступ к незамерзающей воде. При поддержании кладки у взрослых несушек ориентир — около 14 часов света в сутки. Температуру брудера подбирают по возрасту цыплят и их поведению. Для взрослых птиц учитывают породу, здоровье и акклиматизацию.',
  'Төсенішті құрғақ ұстаңыз, өтпе желсіз желдетіп, қатпаған су беріңіз. Ересек мекиеннің жұмыртқалауын қолдауда тәулігіне шамамен 14 сағат жарық қажет. Брудер температурасын балапан жасына және мінезіне сай баптаңыз. Ересек құста тұқымын, денсаулығын және бейімделуін ескеріңіз.',
);

double rationValue(Object? raw) {
  final value = double.tryParse(raw?.toString().replaceAll(',', '.') ?? '');
  return value != null && value.isFinite && value > 0 ? value : 0;
}

const _headLabel = ('Кур в группе', 'Топтағы тауық саны');
const _feedLabel = (
  'Фактическая норма корма, г/гол./сут.',
  'Нақты жем мөлшері, г/бас/тәулік',
);
const _waterLabel = (
  'Фактическая норма воды, мл/гол./сут.',
  'Нақты су мөлшері, мл/бас/тәулік',
);

class PoultryPage extends StatelessWidget {
  const PoultryPage({
    super.key,
    this.reminder,
    this.openAnimals,
    this.openMarket,
  });
  final NewFarmReminder? reminder;
  final VoidCallback? openAnimals;
  final VoidCallback? openMarket;

  @override
  Widget build(BuildContext context) {
    final store = FarmRecords.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([store, FarmLocale.settings]),
      builder: (context, _) {
        final individual = store
            .rows('animals')
            .where((row) => row['species'] == 'chicken' && animalActive(row))
            .toList();
        final groups = store.rows('poultry_groups');
        final eggs = store.rows('poultry_eggs');
        final now = todayIso();
        final chickenCount = groups.fold<int>(
          individual.length,
          (count, group) => count + (group['heads'] as int),
        );
        final feed =
            individual.fold<double>(
              0,
              (sum, row) => sum + rationValue(row['feedGrams']),
            ) +
            groups.fold<double>(
              0,
              (sum, row) =>
                  sum + rationValue(row['feedGrams']) * (row['heads'] as int),
            );
        final water =
            individual.fold<double>(
              0,
              (sum, row) => sum + rationValue(row['waterMl']),
            ) +
            groups.fold<double>(
              0,
              (sum, row) =>
                  sum + rationValue(row['waterMl']) * (row['heads'] as int),
            );
        final today = eggs
            .where((row) => row['date'] == now)
            .fold<int>(0, (sum, row) => sum + (row['eggs'] as int));
        final month = eggs
            .where(
              (row) => (row['date'] as String).startsWith(now.substring(0, 7)),
            )
            .fold<int>(0, (sum, row) => sum + (row['eggs'] as int));
        final date = DateTime.now();
        final monthDays = DateTime(date.year, date.month + 1, 0).day;
        return NeutralFarmPage(
          title: poultryTitle,
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.egg_outlined),
                title: Text(
                  tr('Куры · $chickenCount гол.', 'Тауық · $chickenCount бас'),
                ),
                subtitle: Text(
                  tr(
                    'Яйца · сегодня $today, за месяц $month',
                    'Жұмыртқа · бүгін $today, осы айда $month',
                  ),
                ),
                onTap: openAnimals,
              ),
            ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(
                        'Расход по введённым нормам',
                        'Енгізілген мөлшер бойынша шығын',
                      ),
                    ),
                    Text(
                      tr(
                        'Корм: ${shortNumber(feed / 1000)} кг/сут. · ${shortNumber(feed * monthDays / 1000)} кг/мес.',
                        'Жем: ${shortNumber(feed / 1000)} кг/тәулік · ${shortNumber(feed * monthDays / 1000)} кг/ай',
                      ),
                    ),
                    Text(
                      tr(
                        'Вода: ${shortNumber(water / 1000)} л/сут. · ${shortNumber(water * monthDays / 1000)} л/мес.',
                        'Су: ${shortNumber(water / 1000)} л/тәулік · ${shortNumber(water * monthDays / 1000)} л/ай',
                      ),
                    ),
                    Text(
                      tr(
                        'Выбирайте норму по возрасту, массе, породе, продуктивности и сезону.',
                        'Мөлшерді жасына, салмағына, тұқымына, өнімділігіне және маусымға қарай таңдаңыз.',
                      ),
                    ),
                    TextButton(
                      onPressed: () => farmNative.invokeMethod<void>(
                        'open',
                        poultryReference,
                      ),
                      child: Text(
                        tr(
                          'Руководство по содержанию несушек',
                          'Мекиенді күтіп-бағу нұсқаулығы',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.group_add_outlined),
                  label: Text(tr('Добавить группу', 'Топ қосу')),
                  onPressed: () => edit(context, 'poultry_groups'),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.egg_outlined),
                  label: Text(tr('Записать яйца', 'Жұмыртқаны жазу')),
                  onPressed: () => edit(context, 'poultry_eggs'),
                ),
              ],
            ),
            if (groups.isNotEmpty)
              Text(
                tr(
                  'Группы учитывайте отдельно от птиц с индивидуальными карточками.',
                  'Топтарды жеке карточкасы бар құстардан бөлек есептеңіз.',
                ),
              ),
            for (final row in groups)
              ListTile(
                title: Text(row['name'] as String),
                subtitle: Text(_groupSubtitle(row)),
                onTap: () => edit(context, 'poultry_groups', row),
              ),
            for (final row in eggs)
              ListTile(
                title: Text('${row['eggs']} ${tr('яиц', 'жұмыртқа')}'),
                subtitle: Text(row['date'] as String),
                onTap: () => edit(context, 'poultry_eggs', row),
              ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.ac_unit_outlined),
                title: Text(
                  tr(
                    'Подготовка курятника к зиме',
                    'Тауық қорасын қысқа дайындау',
                  ),
                ),
                subtitle: Text(tr(coopWinter.$1, coopWinter.$2)),
              ),
            ),
            if (reminder != null)
              OutlinedButton.icon(
                icon: const Icon(Icons.event_available_outlined),
                label: Text(
                  tr(
                    'Запланировать проверку курятника',
                    'Тауық қорасын тексеруді жоспарлау',
                  ),
                ),
                onPressed: () => plan(context),
              ),
            if (openMarket != null)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(
                  tr(
                    'Птицеводство в АгроМаркете',
                    'АгроМаркеттегі құс шаруашылығы',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: openMarket,
              ),
          ],
        );
      },
    );
  }

  String _groupSubtitle(RowData row) {
    final born = DateTime.parse(row['born'] as String);
    final age = DateTime.now().difference(born).inDays;
    return '${row['heads']} ${tr('гол.', 'бас')} · ${row['born']} · $age ${tr('дн.', 'күн')}';
  }

  Future<void> plan(BuildContext context) async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !context.mounted) return;
    await saveFarmAction(context, () async {
      await reminder!(
        tr('Проверка курятника', 'Тауық қорасын тексеру'),
        tr('Курятник', 'Тауық қорасы'),
        date,
      );
      if (context.mounted) {
        farmMessage(
          context,
          tr('Добавлено в план работ', 'Жұмыс жоспарына қосылды'),
        );
      }
    });
  }

  Future<void> edit(
    BuildContext context,
    String collection, [
    RowData? old,
  ]) async {
    final result = await showDialog<RowData>(
      context: context,
      builder: (_) =>
          _PoultryEditor(group: collection == 'poultry_groups', old: old),
    );
    if (result == null || !context.mounted) return;
    final store = FarmRecords.instance;
    await saveFarmAction(
      context,
      () => store.update(
        collection,
        old?['id'] as String? ?? store.id(),
        result['delete'] == true ? null : result,
      ),
    );
  }
}

class _PoultryEditor extends StatefulWidget {
  const _PoultryEditor({required this.group, this.old});
  final bool group;
  final RowData? old;
  @override
  State<_PoultryEditor> createState() => _PoultryEditorState();
}

class _PoultryEditorState extends State<_PoultryEditor> {
  final form = GlobalKey<FormState>();
  late final labels = widget.group
      ? {
          'name': ('Название группы', 'Топ атауы'),
          'born': ('Дата вывода (ГГГГ-ММ-ДД)', 'Шыққан күні (ЖЖЖЖ-АА-КК)'),
          'heads': _headLabel,
          'feedGrams': _feedLabel,
          'waterMl': _waterLabel,
        }
      : {
          'date': ('Дата сбора (ГГГГ-ММ-ДД)', 'Жинаған күні (ЖЖЖЖ-АА-КК)'),
          'eggs': ('Количество яиц', 'Жұмыртқа саны'),
        };
  late final fields = {
    for (final key in labels.keys)
      key: TextEditingController(
        text: widget.old?[key]?.toString() ?? (key == 'date' ? todayIso() : ''),
      ),
  };

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String? validate(String key, String? raw) {
    final value = raw!.trim();
    if (key == 'name' && value.isNotEmpty) return null;
    if (key == 'born' || key == 'date') {
      final parsed = DateTime.tryParse(value);
      if (parsed != null &&
          todayIso(parsed) == value &&
          value.compareTo(todayIso()) <= 0) {
        return null;
      }
      return tr('Укажите корректную дату', 'Дұрыс күнді енгізіңіз');
    }
    if (key == 'heads' || key == 'eggs') {
      final integer = int.tryParse(value);
      if (integer != null &&
          integer >= (key == 'heads' ? 1 : 0) &&
          integer <= 10000000) {
        return null;
      }
    }
    if ((key == 'feedGrams' || key == 'waterMl') &&
        (value.isEmpty || rationValue(value) > 0)) {
      return null;
    }
    return tr('Проверьте значение', 'Мәнін тексеріңіз');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.group
          ? tr('Группа кур', 'Тауық тобы')
          : tr('Сбор яиц', 'Жұмыртқа жинау'),
    ),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in labels.entries)
              TextFormField(
                controller: fields[entry.key],
                decoration: InputDecoration(
                  labelText: tr(entry.value.$1, entry.value.$2),
                ),
                keyboardType: switch (entry.key) {
                  'heads' || 'eggs' => TextInputType.number,
                  'feedGrams' || 'waterMl' =>
                    const TextInputType.numberWithOptions(decimal: true),
                  'born' || 'date' => TextInputType.datetime,
                  _ => TextInputType.text,
                },
                validator: (value) => validate(entry.key, value),
              ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.old != null)
        TextButton(
          onPressed: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: Text(tr('Удалить запись?', 'Жазбаны жою керек пе?')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(tr('Отмена', 'Бас тарту')),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(tr('Удалить', 'Жою')),
                  ),
                ],
              ),
            );
            if (confirmed == true && context.mounted) {
              Navigator.pop(context, <String, dynamic>{'delete': true});
            }
          },
          child: Text(tr('Удалить', 'Жою')),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Отмена', 'Бас тарту')),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          Navigator.pop(context, <String, dynamic>{
            for (final entry in fields.entries)
              entry.key: switch (entry.key) {
                'eggs' || 'heads' => int.parse(entry.value.text.trim()),
                'feedGrams' || 'waterMl' => rationValue(entry.value.text),
                _ => entry.value.text.trim(),
              },
          });
        },
        child: Text(tr('Сохранить', 'Сақтау')),
      ),
    ],
  );
}
