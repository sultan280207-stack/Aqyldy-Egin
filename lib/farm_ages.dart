import 'package:flutter/material.dart';

import 'farm_local.dart';

typedef AnimalStage = ({
  String id,
  String ru,
  String kk,
  String sex,
  int? from,
  int? until,
});

AnimalStage _stage(
  String id,
  String ru,
  String kk,
  String sex, [
  int? from,
  int? until,
]) => (id: id, ru: ru, kk: kk, sex: sex, from: from, until: until);

final animalStages = <String, List<AnimalStage>>{
  'cow': [
    _stage('calf', 'Телёнок', 'Бұзау', '', 0, 6),
    _stage('heifer-calf', 'Тёлочка', 'Ұрғашы бұзау', 'female', 0, 6),
    _stage('bull-calf', 'Бычок', 'Еркек бұзау', 'male', 0, 6),
    _stage(
      'young-cattle',
      'Тёлка / молодая самка КРС',
      'Тайынша',
      'female',
      6,
      12,
    ),
    _stage('heifer', 'Тёлка', 'Қашар', 'female', 12),
    _stage('pregnant', 'Нетель', 'Буаз қашар', 'female'),
    _stage('first-calving', 'Первотёлка', 'Алғаш бұзаулаған сиыр', 'female'),
    _stage('cow', 'Корова', 'Сиыр', 'female'),
    _stage('young-bull', 'Молодой бычок', 'Жас бұқа', 'male', 6, 24),
    _stage('bull', 'Бык', 'Бұқа', 'male', 24),
    _stage('ox', 'Вол', 'Өгіз', 'male'),
  ],
  'horse': [
    _stage('foal', 'Жеребёнок', 'Құлын', '', 0, 6),
    _stage('weanling', 'Жеребёнок старше полугода', 'Жабағы', '', 6, 12),
    _stage('yearling', 'Годовик', 'Тай', '', 12, 24),
    _stage('two', 'Молодая лошадь (от двух лет)', 'Құнан', '', 24, 36),
    _stage('three', 'Молодая лошадь (от трёх лет)', 'Дөнен', '', 36, 48),
    _stage('four', 'Лошадь (от четырёх лет)', 'Бесті', '', 48, 60),
    _stage('filly', 'Молодая кобыла', 'Байтал', 'female'),
    _stage('colt', 'Молодой жеребец', 'Жас айғыр', 'male'),
    _stage('mare', 'Кобыла', 'Бие', 'female', 60),
    _stage('stallion', 'Жеребец', 'Айғыр', 'male', 60),
    _stage('gelding', 'Мерин', 'Піштірілген ат', 'male'),
  ],
  'sheep': [
    _stage('lamb', 'Ягнёнок', 'Қозы', '', 0, 6),
    _stage('young-sheep', 'Молодая овца', 'Тоқты', '', 6, 12),
    _stage('ewe-lamb', 'Ярка', 'Жас ұрғашы қой', 'female', 12),
    _stage(
      'two-tooth',
      'Молодая овца (традиционная категория)',
      'Тұсақ',
      'female',
    ),
    _stage('ewe', 'Овцематка', 'Саулық', 'female'),
    _stage('ram', 'Баран', 'Қошқар', 'male', 12),
    _stage('wether', 'Валух', 'Ісек', 'male'),
  ],
  'goat': [
    _stage('kid', 'Козлёнок', 'Лақ', '', 0, 6),
    _stage('doeling', 'Молодая козочка', 'Шыбыш', 'female', 6, 12),
    _stage('buckling', 'Молодой козлик', 'Жас теке', 'male', 6, 12),
    _stage('doe', 'Коза', 'Ешкі', 'female', 12),
    _stage('buck', 'Козёл', 'Теке', 'male', 12),
    _stage('wether', 'Кастрированный козёл', 'Серке', 'male'),
  ],
  'camel': [
    _stage('calf', 'Верблюжонок', 'Бота', '', 0, 12),
    _stage('yearling', 'Молодой верблюд', 'Тайлақ', '', 12, 24),
    _stage('two', 'Молодой верблюд или верблюдица', 'Құнанша', '', 24, 36),
    _stage('three', 'Молодой верблюд или верблюдица', 'Дөненше', '', 36, 48),
    _stage('young-female', 'Молодая верблюдица', 'Жас ұрғашы түйе', 'female'),
    _stage('female', 'Верблюдица', 'Інген', 'female', 48),
    _stage('male', 'Взрослый верблюд', 'Бура', 'male', 48),
    _stage('castrated', 'Кастрированный верблюд', 'Атан', 'male'),
  ],
  'chicken': [
    _stage('chick', 'Цыплёнок', 'Балапан', '', 0, 2),
    _stage('young-hen', 'Молодая курочка', 'Жас мекиен', 'female', 2, 4),
    _stage('cockerel', 'Молодой петушок', 'Жас әтеш', 'male', 2, 6),
    _stage('pullet', 'Курица-молодка', 'Мекиен', 'female', 4, 6),
    _stage('layer', 'Курица-несушка', 'Жұмыртқалайтын мекиен', 'female'),
    _stage('hen', 'Взрослая курица', 'Тауық', 'female', 6),
    _stage('rooster', 'Петух', 'Әтеш', 'male', 6),
  ],
  'duck': _basic(
    'Утёнок',
    'Үйрек балапаны',
    'Молодая утка',
    'Жас үйрек',
    'Утка',
    'Ұрғашы үйрек',
    'Селезень',
    'Еркек үйрек',
    2,
    6,
  ),
  'goose': _basic(
    'Гусёнок',
    'Қаз балапаны',
    'Молодой гусь',
    'Жас қаз',
    'Гусыня',
    'Ұрғашы қаз',
    'Гусак',
    'Еркек қаз',
    2,
    9,
  ),
  'turkey': _basic(
    'Индюшонок',
    'Күркетауық балапаны',
    'Молодая индейка',
    'Жас күркетауық',
    'Индейка',
    'Ұрғашы күркетауық',
    'Индюк',
    'Еркек күркетауық',
    2,
    8,
  ),
  'quail': _basic(
    'Перепелёнок',
    'Бөдене балапаны',
    'Молодой перепел',
    'Жас бөдене',
    'Самка перепела',
    'Ұрғашы бөдене',
    'Самец перепела',
    'Еркек бөдене',
    1,
    2,
  ),
  'rabbit': _basic(
    'Крольчонок',
    'Қоян көжегі',
    'Молодой кролик',
    'Жас қоян',
    'Крольчиха',
    'Ұрғашы қоян',
    'Кролик-самец',
    'Еркек қоян',
    2,
    6,
  ),
  'pig': _basic(
    'Поросёнок',
    'Торай',
    'Молодая свинья',
    'Жас шошқа',
    'Свинья',
    'Мегежін',
    'Хряк',
    'Қабан',
    2,
    8,
  ),
  'donkey': _basic(
    'Ослёнок',
    'Қодық',
    'Молодой осёл',
    'Жас есек',
    'Ослица',
    'Ұрғашы есек',
    'Осёл',
    'Еркек есек',
    12,
    36,
  ),
};

List<AnimalStage> _basic(
  String baby,
  String babyKk,
  String young,
  String youngKk,
  String female,
  String femaleKk,
  String male,
  String maleKk,
  int youngFrom,
  int adultFrom,
) => [
  _stage('baby', baby, babyKk, '', 0, youngFrom),
  _stage('young', young, youngKk, '', youngFrom, adultFrom),
  _stage('female', female, femaleKk, 'female', adultFrom),
  _stage('male', male, maleKk, 'male', adultFrom),
];

String? stageSpecies(Object? species) => switch (species) {
  'cow' || 'bull' => 'cow',
  'sheep' || 'ram' => 'sheep',
  String key when animalStages.containsKey(key) => key,
  _ => null,
};

List<AnimalStage> stagesFor(Object? species) =>
    animalStages[stageSpecies(species)] ?? const [];

AnimalStage? recordedStage(RowData row, {DateTime? now}) {
  final sex =
      row['sex'] ??
      switch (row['species']) {
        'bull' || 'ram' => 'male',
        _ => null,
      };
  final stages = stagesFor(row['species'])
      .where((s) => s.sex.isEmpty || sex == null || sex == s.sex);
  for (final stage in stages) {
    if (row['stage'] == stage.id) return stage;
  }
  final born = DateTime.tryParse(row['born'] as String? ?? '');
  if (born == null) return null;
  final date = now ?? DateTime.now();
  final months =
      (date.year - born.year) * 12 +
      date.month -
      born.month -
      (date.day < born.day ? 1 : 0);
  AnimalStage? best;
  for (final stage in stages) {
    final from = stage.from;
    if (from != null &&
        months >= from &&
        (stage.until == null || months < stage.until!) &&
        (stage.sex.isEmpty || stage.sex == sex)) {
      best = stage;
    }
  }
  return best;
}

String stageTitle(AnimalStage stage) => tr(stage.ru, stage.kk);
String get stageHeading => tr('Возрастные категории', 'Жас ерекшеліктері');

const _terminology = 'https://e-history.kz/kz/seo-materials/show/29130';
const _livestockTerms =
    'https://baitursynuly-corp.kz/uploads/documents/20230822161050803.pdf#page=25';
const hyLineGuide =
    'https://www.hyline.com/filesimages/Hy-Line-Products/Hy-Line-Product-PDFs/Brown/Brown%20Max/MAX%20ALT%20STD%20ENG.pdf';
const _vet = 'https://www.merckvetmanual.com/';
const poultryReference =
    'https://extension.umn.edu/agriculture/animals-and-livestock/poultry/raising-chickens-for-eggs';

class AnimalAgeGuide extends StatelessWidget {
  const AnimalAgeGuide({super.key, required this.species, required this.name});
  final String species;
  final (String, String) name;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FarmLocale.settings,
    builder: (context, _) {
      final stages = stagesFor(species);
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(stageHeading, style: Theme.of(context).textTheme.titleLarge),
              for (final sex in ['', 'female', 'male'])
                if (stages.any((s) => s.sex == sex)) ...[
                  const SizedBox(height: 8),
                  Text(switch (sex) {
                    'female' => tr('Самки', 'Ұрғашылар'),
                    'male' => tr('Самцы', 'Еркектер'),
                    _ => tr('Общие этапы', 'Ортақ кезеңдер'),
                  }),
                  Wrap(
                    spacing: 5,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final (index, stage)
                          in stages
                              .where((s) => s.sex == sex && !_optional(s))
                              .indexed) ...[
                        if (index > 0)
                          const Icon(Icons.arrow_forward, size: 14),
                        ActionChip(
                          label: Text(stageTitle(stage)),
                          onPressed: () => open(context, stage),
                        ),
                      ],
                    ],
                  ),
                ],
              if (stages.any(_optional)) ...[
                const SizedBox(height: 8),
                Text(
                  tr(
                    'По физиологическому состоянию',
                    'Физиологиялық күйіне қарай',
                  ),
                ),
                Wrap(
                  spacing: 5,
                  children: [
                    for (final stage in stages.where(_optional))
                      ActionChip(
                        label: Text(stageTitle(stage)),
                        onPressed: () => open(context, stage),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      );
    },
  );

  bool _optional(AnimalStage stage) => {
    'ox',
    'gelding',
    'wether',
    'castrated',
    'layer',
    'two-tooth',
    'filly',
    'colt',
    'young-female',
  }.contains(stage.id);

  void open(BuildContext context, AnimalStage stage) => Navigator.of(context)
      .push<void>(
        MaterialPageRoute(builder: (_) => _AgeCard(species, name, stage)),
      );
}

class _AgeCard extends StatelessWidget {
  const _AgeCard(this.species, this.name, this.stage);
  final String species;
  final (String, String) name;
  final AnimalStage stage;

  (String, String)? get breedExample => species == 'chicken'
      ? switch (stage.id) {
          'chick' => (
            '1 неделя: 70–76 г массы, 12–15 г корма и 18–30 мл воды в сутки.',
            '1 апта: салмағы 70–76 г, тәулігіне 12–15 г жем және 18–30 мл су.',
          ),
          'young-hen' => (
            '10 недель: 845–916 г массы, 56–67 г корма и 84–135 мл воды в сутки.',
            '10 апта: салмағы 845–916 г, тәулігіне 56–67 г жем және 84–135 мл су.',
          ),
          'pullet' => (
            '17 недель: 1393–1509 г массы, 72–89 г корма и 108–177 мл воды в сутки.',
            '17 апта: салмағы 1393–1509 г, тәулігіне 72–89 г жем және 108–177 мл су.',
          ),
          'layer' || 'hen' => (
            'В 70 недель целевая масса — около 2 кг. Расход корма и воды уточняют по фазе кладки и условиям.',
            '70 аптада мақсатты салмақ — шамамен 2 кг. Жем мен су шығынын жұмыртқалау кезеңі мен жағдайға қарай нақтылайды.',
          ),
          _ => null,
        }
      : null;

  String get development => switch (stage.id) {
    'calf' || 'heifer-calf' || 'bull-calf' || 'foal' || 'lamb' || 'kid' => tr(
      'У новорождённого отслеживают первые кормления, активность, прибавку массы и переносимость перехода на твёрдый корм.',
      'Жаңа туған төлдің алғашқы азықтануын, белсенділігін, салмақ қосуын және қатты азыққа бейімделуін бақылайды.',
    ),
    'pregnant' => tr(
      'Самка КРС стельна и ещё не телилась.',
      'Бұл — әлі бұзауламаған буаз қашар.',
    ),
    'first-calving' => tr(
      'Корова после первого отёла. Следите за аппетитом, восстановлением и выменем.',
      'Алғаш бұзаулаған сиырдың тәбетін, қалпына келуін және желінін бақылаңыз.',
    ),
    'cow' => tr(
      'Категорию подтверждают по истории отёлов.',
      'Санат бұзаулау тарихымен расталады.',
    ),
    'layer' => tr(
      'Фактическая яйцекладка определяет категорию. Записывайте число яиц и изменения аппетита.',
      'Санат жұмыртқалау дерегіне негізделеді. Жұмыртқа санын және тәбет өзгерісін жазыңыз.',
    ),
    'ox' || 'gelding' || 'wether' || 'castrated' => tr(
      'Категория определяется по факту кастрации. Фиксируйте состояние тела и изменения массы.',
      'Санат піштірілгеніне байланысты. Қоңдылығы мен салмақ өзгерісін тіркеңіз.',
    ),
    'chick' => tr(
      'Цыплёнку нужен корм для его возраста и тёплая зона с возможностью уйти от обогревателя.',
      'Балапанға жасына сай жем және жылытқыштан алыстауға болатын жылы аймақ қажет.',
    ),
    _ => tr(
      'Сравнивайте динамику массы с кривой роста породы. Для допуска к размножению учитывают зрелость и состояние тела.',
      'Салмақ өзгерісін тұқымның өсу қисығымен салыстырыңыз. Шағылыстыруда жетілуі мен қоңдылығын ескеріңіз.',
    ),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: FarmLocale.settings,
    builder: (context, _) {
      final age = switch ((stage.from, stage.until)) {
        (final int from, final int until) => tr(
          'От $from до $until мес.',
          '$from айдан $until айға дейін',
        ),
        (final int from, null) => tr(
          'От $from мес., ориентир',
          '$from айдан бастап, шамамен',
        ),
        _ => tr(
          'Определяется по развитию или физиологическому состоянию',
          'Дамуына немесе физиологиялық күйіне қарай анықталады',
        ),
      };
      final bird = const {
        'chicken',
        'duck',
        'goose',
        'turkey',
        'quail',
      }.contains(species);
      final grazing = const {
        'cow',
        'sheep',
        'goat',
        'camel',
        'horse',
        'donkey',
      }.contains(species);
      return Scaffold(
        appBar: AppBar(title: Text(stageTitle(stage))),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${stage.ru} · ${stage.kk}',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(tr(name.$1, name.$2)),
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined),
              title: Text(age),
              subtitle: Text(switch (stage.sex) {
                'female' => tr('Самка', 'Ұрғашы'),
                'male' => tr('Самец', 'Еркек'),
                _ => tr('Любой пол', 'Екі жыныс та'),
              }),
            ),
            Text(development),
            if (breedExample case final example?) ...[
              Card(
                child: ListTile(
                  title: const Text('Hy-Line Brown Max'),
                  subtitle: Text(tr(example.$1, example.$2)),
                  onTap: () =>
                      farmNative.invokeMethod<void>('open', hyLineGuide),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              tr('Масса, корм и вода', 'Салмақ, азық пен су'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              tr(
                'Ориентируйтесь на таблицы для породы и фактическую массу. Суточную норму уточняют по стадии роста, продуктивности, температуре и физиологическому состоянию.',
                'Тұқым кестесі мен нақты салмаққа сүйеніңіз. Тәуліктік мөлшер өсу кезеңіне, өнімділікке, температураға және физиологиялық күйге байланысты.',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              tr('Корма и опасные растения', 'Азық және қауіпті өсімдіктер'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              bird
                  ? tr(
                      'Используйте полнорационный корм для вида и возраста. Убирайте заплесневелый корм и исключайте доступ к дурману.',
                      'Құс түрі мен жасына сай толыққұнды жем беріңіз. Көгерген жемді алып тастап, сасық меңдуанаға жолатпаңыз.',
                    )
                  : grazing
                  ? tr(
                      'Вводите пастбищную траву и сено постепенно с учётом возраста. Исключите болиголов и вех ядовитый.',
                      'Жайылым шөбі мен пішенді жасын ескеріп біртіндеп енгізіңіз. Убалдырған мен улы сутамырға жолатпаңыз.',
                    )
                  : tr(
                      'Подбирайте рацион для вида и возраста. Исключите заплесневелый корм и доступ к неизвестным растениям.',
                      'Түрі мен жасына сай рацион таңдаңыз. Көгерген азықты алып тастап, белгісіз өсімдіктерге жолатпаңыз.',
                    ),
            ),
            const SizedBox(height: 12),
            Text(
              tr('Содержание и профилактика', 'Күтіп-бағу және алдын алу'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              tr(
                'Зимой следите за сухостью подстилки, вентиляцией и замерзанием воды. Летом обеспечьте тень и регулярно проверяйте поилки. Фиксируйте изменения аппетита, дыхания и стула. Согласуйте профилактику с ветеринаром.',
                'Қыста төсеніштің құрғақтығын, желдетуді және судың қатуын бақылаңыз. Жазда көлеңке жасап, суаттарды тексеріңіз. Тәбет, тыныс және нәжіс өзгерістерін тіркеңіз. Алдын алуды ветеринармен келісіңіз.',
              ),
            ),
            if (const {
              'horse',
              'cow',
              'sheep',
              'goat',
              'camel',
            }.contains(species))
              TextButton(
                onPressed: () => farmNative.invokeMethod<void>(
                  'open',
                  species == 'horse' ? _terminology : _livestockTerms,
                ),
                child: Text(
                  tr(
                    'Источник традиционных названий',
                    'Дәстүрлі атаулар дереккөзі',
                  ),
                ),
              ),
            TextButton(
              onPressed: () => farmNative.invokeMethod<void>(
                'open',
                bird ? poultryReference : _vet,
              ),
              child: Text(tr('Справочный источник', 'Анықтамалық дереккөз')),
            ),
          ],
        ),
      );
    },
  );
}
