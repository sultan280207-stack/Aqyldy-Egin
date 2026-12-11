import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'farm_ages.dart';
import 'farm_local.dart';
import 'farm_poultry.dart';

part 'farm_library_content.dart';

typedef Article = ({
  String id,
  String group,
  (String, String) title,
  (String, String) body,
  String? photo,
});
const libraryGroups = {
  'all': ('Все', 'Барлығы'),
  'animals': ('Животные', 'Жануарлар'),
  'poultry': ('Птицеводство', 'Құс шаруашылығы'),
  'trees': ('Деревья', 'Ағаштар'),
  'garden': ('Овощи и садовые культуры', 'Көкөністер мен бақша дақылдары'),
  'forage': ('Травы и корма для животных', 'Мал азықтық шөптер мен жемдер'),
  'plants': ('Полевые культуры', 'Танап дақылдары'),
  'season': ('Календарь', 'Күнтізбе'),
};

const librarySubgroups = {
  'cattle': ('Крупный рогатый скот', 'Ірі қара'),
  'small-stock': ('Овцы и козы', 'Қой мен ешкі'),
  'large-stock': ('Лошади и верблюды', 'Жылқы мен түйе'),
  'birds': ('Домашняя птица', 'Үй құстары'),
  'fruit-trees': ('Плодовые деревья', 'Жеміс ағаштары'),
  'landscape-trees': (
    'Декоративные и другие деревья',
    'Сәндік және басқа ағаштар',
  ),
  'vegetables': ('Овощи', 'Көкөністер'),
  'roots': ('Корнеплоды и клубнеплоды', 'Тамыржемістер мен түйнекжемістер'),
  'greens': ('Зелень', 'Көк шөптер'),
  'berries': ('Ягодные культуры', 'Жидек дақылдары'),
  'grasses': ('Кормовые травы', 'Азықтық шөптер'),
  'grain': ('Злаковые кормовые культуры', 'Азықтық астық дақылдары'),
  'hazards': (
    'Потенциально опасные растения',
    'Қауіпті болуы мүмкін өсімдіктер',
  ),
  'storage': ('Рацион и хранение кормов', 'Рацион және азық сақтау'),
};

String articleSubgroup(Article a) => switch (a.id) {
  'cow' || 'bull' => 'cattle',
  'sheep' || 'ram' || 'goat' => 'small-stock',
  'horse' || 'camel' => 'large-stock',
  'poultry' || 'chicken' || 'turkey' || 'duck' || 'goose' || 'quail' => 'birds',
  'potato' || 'carrot' || 'beet' => 'roots',
  'grass' || 'alfalfa' || 'timothy' || 'clover' || 'brome' => 'grasses',
  'wheat' || 'barley' || 'oats' || 'corn' => 'grain',
  'feeds' || 'bad' || 'avoid' => 'storage',
  _ => guideEntries[a.id]?.subgroup ?? '',
};

String articleCategory(Article a) => switch (articleSubgroup(a)) {
  'roots' => 'garden',
  'grasses' || 'grain' || 'storage' || 'hazards' => 'forage',
  _ => a.group,
};

const botanical = {
  'wheat': 'Triticum aestivum',
  'barley': 'Hordeum vulgare',
  'oats': 'Avena sativa',
  'corn': 'Zea mays',
  'alfalfa': 'Medicago sativa',
  'sunflower': 'Helianthus annuus',
  'potato': 'Solanum tuberosum',
  'timothy': 'Phleum pratense',
  'clover': 'Trifolium pratense',
  'brome': 'Bromus inermis',
  'poison-hemlock': 'Conium maculatum',
  'water-hemlock': 'Cicuta virosa',
  'jimsonweed': 'Datura stramonium',
};
const plantsLibrary = <Article>[
  (
    id: 'wheat',
    group: 'plants',
    title: ('Пшеница мягкая', 'Жұмсақ бидай'),
    photo: 'wheat',
    body: (
      'Яровые и озимые сорта различаются по срокам посева. Для северной степи учитывайте влагу в посевном слое, спелость почвы и местные рекомендации по сорту. Осматривайте листья и колосья на ржавчину, пятнистости и признаки фузариоза.',
      'Жаздық пен күздік сұрыптардың себу мерзімі әртүрлі. Солтүстік далада тұқым қабатының ылғалын, топырақ күйін және жергілікті сұрып ұсынысын ескеріңіз. Тат, дақ және фузариоз белгілерін іздеп, жапырақ пен масақты қараңыз.',
    ),
  ),
  (
    id: 'barley',
    group: 'plants',
    title: ('Ячмень', 'Арпа'),
    photo: 'barley',
    body: (
      'Выращивают на зерно и корм. Ведите севооборот и наблюдайте за сетчатой пятнистостью и головнёй. Заготавливая на корм цельное растение, учитывайте жёсткие ости и назначение сорта.',
      'Астық және азық үшін өсіріледі. Ауыспалы егіс жүргізіп, торлы дақ пен қаракүйені бақылаңыз. Тұтас өсімдікті азыққа жинағанда қатты қылтық пен сұрып мақсатын ескеріңіз.',
    ),
  ),
  (
    id: 'oats',
    group: 'plants',
    title: ('Овёс', 'Сұлы'),
    photo: 'oats',
    body: (
      'Подходит на зерно и кормовую массу. Срок укоса зависит от требуемого качества и урожая. Осматривайте посев на корончатую ржавчину. При стрессе от засухи перед кормлением целым растением обсудите анализ на нитраты.',
      'Дән мен азықтық массаға жарайды. Шабу мерзімі қажетті сапа мен өнімге байланысты. Егісті тәжді татқа тексеріңіз. Қуаңшылықтан кейін тұтас өсімдікті азыққа берер алдында нитрат талдауын қарастырыңыз.',
    ),
  ),
  (
    id: 'corn',
    group: 'plants',
    title: ('Кукуруза', 'Жүгері'),
    photo: 'corn',
    body: (
      'Выбирайте гибрид по длительности тёплого периода и наличию воды. Для силоса измеряйте влажность всей массы и работайте по технологии хозяйства. Осматривайте початки на плесень и гнили.',
      'Буданды жылы кезең ұзақтығы мен суға қарай таңдаңыз. Сүрлемге бүкіл массаның ылғалын өлшеп, шаруашылық технологиясын ұстаныңыз. Собықты зең мен шірікке тексеріңіз.',
    ),
  ),
  (
    id: 'alfalfa',
    group: 'plants',
    title: ('Люцерна посевная', 'Егістік жоңышқа'),
    photo: 'alfalfa',
    body: (
      'Многолетняя культура для хорошо дренированной почвы. Бутонизация и начало цветения — ориентиры для осмотра перед укосом. При выпасе на сочной люцерне у жвачных повышается риск вздутия.',
      'Суы жақсы кететін топыраққа арналған көпжылдық дақыл. Бүршіктену мен гүлдей бастау — шабу алдындағы бағдар. Күйіс қайыратын малды шырынды жоңышқаға жаю кебу қаупін арттырады.',
    ),
  ),
  (
    id: 'sunflower',
    group: 'plants',
    title: ('Подсолнечник', 'Күнбағыс'),
    photo: 'sunflower',
    body: (
      'Включайте культуру в севооборот. Перед уборкой следите за зрелостью корзинок и влажностью семян. Осматривайте растения на белую гниль, ложную мучнистую росу и заразиху.',
      'Дақылды ауыспалы егіске енгізіңіз. Жинарда себет пісуі мен тұқым ылғалын бақылаңыз. Ақ шірік, жалған ақұнтақ және сұңғыла белгілерін тексеріңіз.',
    ),
  ),
  (
    id: 'potato',
    group: 'plants',
    title: ('Картофель', 'Картоп'),
    photo: 'potato',
    body: (
      'Используйте здоровый посадочный материал, соблюдайте севооборот. Во влажную погоду осматривайте ботву на фитофтороз. Не используйте позеленевшие или сильно проросшие клубни на корм.',
      'Сау тұқымдық материалды пайдаланып, ауыспалы егісті сақтаңыз. Ылғалды ауа райында жапырақты фитофторозға тексеріңіз. Жасылданған не қатты өскіндеген түйнекті азыққа бермеңіз.',
    ),
  ),
  (
    id: 'grass',
    group: 'plants',
    title: ('Кормовые травы', 'Азықтық шөптер'),
    photo: 'grass',
    body: (
      'Тимофеевка и кострец подходят для сенокоса. Тимофеевку чаще выращивают при достаточной влажности; кострец включают в луговые смеси. Проверьте видовой состав, наличие ядовитых растений и состояние поля до выезда.',
      'Атқонақ пен қылтықсыз арпабас шабындыққа жарайды. Атқонаққа жеткілікті ылғал қажет, арпабас шалғын қоспаларына енгізіледі. Шығар алдында түр құрамын, улы өсімдіктер мен танап күйін тексеріңіз.',
    ),
  ),
  (
    id: 'timothy',
    group: 'plants',
    title: ('Тимофеевка луговая', 'Шалғын атқонағы'),
    photo: 'timothy',
    body: (
      'Многолетний злак для влажных лугов и травосмесей. Выход соцветий — ориентир для осмотра перед укосом; измеряйте влажность сена перед прессованием.',
      'Ылғалды шалғындар мен шөп қоспаларына арналған көпжылдық астық тұқымдас. Масақтану — шабу алдындағы бағдар; престемей тұрып шөп ылғалын өлшеңіз.',
    ),
  ),
  (
    id: 'clover',
    group: 'plants',
    title: ('Клевер красный', 'Қызыл беде'),
    photo: 'clover',
    body: (
      'Выращивают в смеси со злаками и заготавливают на сено. Следите за просушкой толстых стеблей, а при выпасе учитывайте риск вздутия.',
      'Астық тұқымдас шөптермен араластырып өсіріп, пішен дайындайды. Қалың сабақтың кебуін бақылаңыз, жайылымда кебу қаупін ескеріңіз.',
    ),
  ),
  (
    id: 'brome',
    group: 'plants',
    title: ('Кострец безостый', 'Қылтықсыз арпабас'),
    photo: 'brome',
    body: (
      'Многолетний злак для пастбища и сенокоса. Осматривайте травостой в начале выметывания метёлок и подбирайте сорт под местные условия.',
      'Жайылым мен шабындыққа арналған көпжылдық шөп. Шашақ шығара бастаған кезде қарап, жергілікті жағдайға сай сұрып таңдаңыз.',
    ),
  ),
];

const livestockLibrary = <Article>[
  (
    id: 'cow',
    group: 'animals',
    title: ('Коровы', 'Сиырлар'),
    photo: 'cow',
    body: (
      'Основа рациона — качественный объёмистый корм и доступ к воде. Состав рассчитывают с учётом массы, лактации и упитанности. Меняйте корм постепенно. Контролируйте вымя и копыта; при вздутии, температуре или отказе от корма свяжитесь с ветеринаром.',
      'Рацион негізі — сапалы көлемді азық пен су. Құрамын салмақ, сүт беру және қоңына қарай есептейді. Азықты біртіндеп ауыстырыңыз. Желін мен тұяқты бақылаңыз; кебу, қызу немесе азықтан бас тарту кезінде ветеринарға хабарласыңыз.',
    ),
  ),
  (
    id: 'sheep',
    group: 'animals',
    title: ('Овцы и бараны', 'Қойлар мен қошқарлар'),
    photo: 'sheep',
    body: (
      'Давайте чистый грубый корм, воду и подходящие овцам минеральные добавки. Смеси для других видов могут содержать избыток меди. Контролируйте упитанность, хромоту, паразитов и чистоту мест окота.',
      'Таза ірі азық, су және қойға лайық минерал беріңіз. Басқа түлік қоспасында мыс тым көп болуы мүмкін. Қоңын, ақсауды, паразиттер мен төлдеу орнының тазалығын бақылаңыз.',
    ),
  ),
  (
    id: 'horse',
    group: 'animals',
    title: ('Лошади', 'Жылқылар'),
    photo: 'horse',
    body: (
      'Основа рациона — подходящее чистое сено или пастбище и постоянный доступ к воде. Резкие изменения рациона повышают риск колик. Следите за состоянием зубов, копыт, кондицией и признаками колик.',
      'Рацион негізі — таза жарамды шөп немесе жайылым және тұрақты су. Азықты күрт өзгерту шаншу қаупін арттырады. Тіс, тұяқ, қоң және шаншу белгілерін бақылаңыз.',
    ),
  ),
  (
    id: 'goat',
    group: 'animals',
    title: ('Козы', 'Ешкілер'),
    photo: 'goat',
    body: (
      'Козам дают качественные грубые корма, чистую воду и видоспецифические минералы. Храните корм вне доступа к загрязнению. Проверяйте состояние копыт и упитанность, осматривайте животных на признаки паразитарной нагрузки.',
      'Ешкіге сапалы ірі азық, таза су және түрге сәйкес минерал беріңіз. Азықты ластанудан қорғаңыз. Тұяғын, қоңын және паразит белгілерін бақылаңыз.',
    ),
  ),
  (
    id: 'camel',
    group: 'animals',
    title: ('Верблюды', 'Түйелер'),
    photo: 'camel',
    body: (
      'Рацион зависит от пастбища, упитанности, возраста и нагрузки. Обеспечьте водопой, сухую площадку и укрытие от непогоды. При кожных поражениях, хромоте или отказе от корма нужен осмотр ветеринара.',
      'Рацион жайылымға, қоңына, жасына және жүктемеге тәуелді. Суат, құрғақ алаң және ықтасын болсын. Тері зақымданса, ақсаса немесе азықтан бас тартса, ветеринар қарауы керек.',
    ),
  ),
  (
    id: 'poultry',
    group: 'animals',
    title: ('Домашняя птица', 'Үй құсы'),
    photo: 'poultry',
    body: (
      'Выбирайте полноценный корм по виду и возрасту птицы и держите поилки чистыми. Подстилка должна быть сухой, вентиляция — достаточной. Внезапный падёж, вялость группы и дыхательные симптомы требуют связи с ветеринаром.',
      'Құс түрі мен жасына сай толыққанды жем таңдаңыз, суарғышты таза ұстаңыз. Төсеніш құрғақ, желдету жеткілікті болсын. Кенет қырылу, топтың әлсіреуі немесе тыныс белгілері болса, ветеринарға хабарласыңыз.',
    ),
  ),
];

const animalAnatomy = {
  'cow',
  'bull',
  'sheep',
  'ram',
  'goat',
  'horse',
  'camel',
  'poultry',
};

const feedingLibrary = <Article>[
  (
    id: 'feeds',
    group: 'feed',
    title: (
      'Виды кормов и сезонный рацион',
      'Азық түрлері және маусымдық рацион',
    ),
    photo: 'field',
    body: (
      'Различают грубые корма (сено, солома), сочные (пастбищная трава, силос), концентраты (зерно, комбикорм) и минеральные добавки. Вид, возраст, продуктивность и масса влияют на рацион. Летом переходите на свежую траву постепенно. Зимой регулярно проверяйте воду, упитанность и остаток кормов.',
      'Ірі азыққа шөп пен сабан, шырындыға жайылым шөбі мен сүрлем, құнарлыға астық пен құрама жем жатады. Рационға түрі, жасы, өнімділігі және салмағы әсер етеді. Жазда көк шөпке біртіндеп ауыстырыңыз. Қыста су, қоң және қалдықты бақылаңыз.',
    ),
  ),
  (
    id: 'bad',
    group: 'feed',
    title: ('Испорченное сено и зерно', 'Бүлінген шөп пен астық'),
    photo: null,
    body: (
      'Признаки порчи: затхлый запах, видимая плесень, слёживание, необычное нагревание, влажность и следы вредителей. Отделите подозрительную партию и уточните её пригодность у специалиста. Заготовленное сено храните сухим, при вентиляции и с защитой от осадков.',
      'Бүліну белгілері: сасық иіс, зең, үймеленіп қатып қалу, әдеттен тыс қызу, ылғал және зиянкес іздері. Күмәнді партияны бөліп, жарамдылығын маманмен тексеріңіз. Шөпті құрғақ, желдетілетін, жауыннан қорғалған жерде сақтаңыз.',
    ),
  ),
  (
    id: 'avoid',
    group: 'feed',
    title: ('Какие корма исключить', 'Қандай азықты бермеу керек'),
    photo: null,
    body: (
      'Исключите заплесневелые корма, неизвестные растения, заплесневелые отходы и загрязнённое зерно. Для овец проверяйте содержание меди; лошадей держите отдельно от кормов для других видов. Кормовые добавки и нормы согласуйте с профильным специалистом.',
      'Зеңдеген азықты, белгісіз өсімдікті, бүлінген қалдық пен ластанған астықты бермеңіз. Қой жеміндегі мысты тексеріңіз; жылқыны басқа түлік жемінен бөлек ұстаңыз. Қоспа мен норманы маманмен келісіңіз.',
    ),
  ),
];

final months = <(String, String, String, String)>[
  (
    'Январь',
    'Қаңтар',
    'Проверьте ночные укрытия, водопой и остатки кормов. На севере и востоке подготовьте план на мороз и метель.',
    'Түнгі қора, суат және азық қалдығын тексеріңіз. Солтүстік пен шығыста аяз бен боранға жоспар құрыңыз.',
  ),
  (
    'Февраль',
    'Ақпан',
    'Оцените расход кормов, вентиляцию и сухость подстилки. Уточните план окота или отёла с ветеринаром.',
    'Азық шығынын, желдету мен төсеніштің құрғақтығын бағалаңыз. Төлдеу жоспарын ветеринармен нақтылаңыз.',
  ),
  (
    'Март',
    'Наурыз',
    'Проверьте семена, подстилку и технику. На юге отслеживайте прогрев почвы, на севере — сход снега и талые воды.',
    'Тұқым, төсеніш және техниканы тексеріңіз. Оңтүстікте топырақ жылуын, солтүстікте қар еруі мен еріген суды бақылаңыз.',
  ),
  (
    'Апрель',
    'Сәуір',
    'Готовьте почву при физической спелости. Проверьте ограждения, пастбищные источники воды и состояние техники.',
    'Топырақ өңдеуге жетілгенде дайындаңыз. Қоршау, жайылым суаты және техника күйін тексеріңіз.',
  ),
  (
    'Май',
    'Мамыр',
    'Срок ярового сева уточняйте по зоне и влаге. Переводите животных на пастбище постепенно и учитывайте возвратные заморозки.',
    'Жаздық егіс мерзімін өңір мен ылғалға қарай анықтаңыз. Малға жайылымға біртіндеп көшіп, қайталама үсікті ескеріңіз.',
  ),
  (
    'Июнь',
    'Маусым',
    'Проверяйте видовой состав сенокоса, подготавливайте косилку и пресс. Планируйте полив по влажности почвы.',
    'Шабындықтың түр құрамын тексеріп, шапқыш пен престі дайындаңыз. Суаруды топырақ ылғалына қарай жоспарлаңыз.',
  ),
  (
    'Июль',
    'Шілде',
    'Учитывайте жару и суховеи, обеспечьте воду и тень. Планируйте укос по прогнозу, измеряйте влажность в валках перед прессованием.',
    'Аптап пен аңызақты ескеріп, су мен көлеңке жасаңыз. Болжамға сай шабыңыз, престеу алдында десте ылғалын өлшеңіз.',
  ),
  (
    'Август',
    'Тамыз',
    'Проверяйте зрелость зерновых, готовьте склад к приёмке. Учитывайте угрозу осадков и пожароопасность в сухой степи.',
    'Дәнді дақылдардың пісуін тексеріп, қойманы қабылдауға дайындаңыз. Құрғақ далада жауын мен өрт қаупін ескеріңіз.',
  ),
  (
    'Сентябрь',
    'Қыркүйек',
    'Убирайте созревшие культуры по фактической влажности. Взвесьте и запишите собранные партии.',
    'Піскен дақылды нақты ылғалға қарай жинаңыз. Партияны өлшеп, есепке алыңыз.',
  ),
  (
    'Октябрь',
    'Қазан',
    'Посчитайте запасы и зимний резерв, осмотрите крыши и водопой. Учитывайте ранний заморозок на севере.',
    'Азық қоры мен қысқы резервті есептеп, шатыр мен суатты тексеріңіз. Солтүстіктегі ерте үсікті ескеріңіз.',
  ),
  (
    'Ноябрь',
    'Қараша',
    'Готовьте помещения и технику к снегу. Проверьте доступ к складу при непогоде и защиту труб.',
    'Қора мен техниканы қарға дайындаңыз. Ауа райы нашарлағанда қоймаға жол мен құбыр қорғанысын тексеріңіз.',
  ),
  (
    'Декабрь',
    'Желтоқсан',
    'Проверьте доступ к воде, упитанность и вентиляцию. Сопоставьте фактический расход с зимним планом.',
    'Су, малдың қоңы мен желдетуді тексеріңіз. Нақты шығынды қысқы жоспармен салыстырыңыз.',
  ),
];
List<Article> get allArticles => [
  ...plantsLibrary,
  ...livestockLibrary,
  for (final item in poultryNames.entries)
    (
      id: item.key,
      group: 'poultry',
      title: item.value,
      body: poultryCare[item.key]!,
      photo: item.key == 'chicken' ? 'poultry' : null,
    ),
  (
    id: 'rabbit',
    group: 'animals',
    title: ('Кролик', 'Үй қояны'),
    body: ('', ''),
    photo: null,
  ),
  (
    id: 'pig',
    group: 'animals',
    title: ('Свинья', 'Шошқа'),
    body: ('', ''),
    photo: null,
  ),
  (
    id: 'donkey',
    group: 'animals',
    title: ('Осёл', 'Есек'),
    body: ('', ''),
    photo: null,
  ),
  ...feedingLibrary,
  for (final entry in guideEntries.entries)
    if (entry.value.title != null) entry.value.article(entry.key),
  for (final (id, ru, kk, tipsRu, tipsKk) in const [
    (
      'winter',
      'Зима',
      'Қыс',
      'Готовьте тёплые сухие помещения, контролируйте запасы, водопой и состояние животных.',
      'Жылы құрғақ қора дайындап, азық, суат және малдың күйін бақылаңыз.',
    ),
    (
      'spring',
      'Весна',
      'Көктем',
      'Готовьте почву и технику, уточняйте сроки сева по зоне и постепенно переводите стадо на пастбище.',
      'Топырақ пен техниканы дайындап, өңірге қарай себу мерзімін анықтаңыз және малды жайылымға біртіндеп ауыстырыңыз.',
    ),
    (
      'summer',
      'Лето',
      'Жаз',
      'Осматривайте пастбища, планируйте полив и укос, следите за просушкой перед прессованием. Обеспечьте воду и тень.',
      'Жайылымды қарап, суару мен шабуды жоспарлаңыз, престеу алдында кептіруді бақылаңыз. Су мен көлеңке жасаңыз.',
    ),
    (
      'autumn',
      'Осень',
      'Күз',
      'Убирайте урожай, проверяйте хранение кормов, готовьте помещения и технику к морозам.',
      'Өнімді жинап, азық сақталуын тексеріңіз, қора мен техниканы аязға дайындаңыз.',
    ),
  ])
    (
      id: id,
      group: 'season',
      title: (ru, kk),
      body: (tipsRu, tipsKk),
      photo: null,
    ),
  for (final (i, m) in months.indexed)
    (
      id: 'month-${i + 1}',
      group: 'season',
      title: (m.$1, m.$2),
      body: (m.$3, m.$4),
      photo: null,
    ),
];

class FarmImages {
  static final credits = ValueNotifier<RowData>({});
  static Future<void> load() async {
    try {
      credits.value = Map<String, dynamic>.from(
        jsonDecode(await rootBundle.loadString('assets/farm/credits.json'))
            as Map,
      );
    } catch (_) {}
  }
}

class GuidePhoto extends StatelessWidget {
  const GuidePhoto({super.key, required this.id, this.width, this.height});
  final String? id;
  final double? width, height;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: FarmImages.credits,
    builder: (context, credits, _) {
      final asset = (credits[id] as Map?)?['asset'] as String?;
      final scale = MediaQuery.devicePixelRatioOf(context);
      if (asset == null) {
        return SizedBox(
          width: width,
          height: height,
          child: ColoredBox(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Center(
              child: Icon(
                id == 'tractor'
                    ? Icons.agriculture_outlined
                    : Icons.grass_outlined,
                size: 32,
              ),
            ),
          ),
        );
      }
      return Image.asset(
        'assets/farm/$asset',
        width: width,
        height: height,
        fit: BoxFit.cover,
        cacheWidth: width != null && width!.isFinite
            ? (width! * scale).round().clamp(1, 180)
            : 720,
        errorBuilder: (_, _, _) =>
            const Center(child: Icon(Icons.image_outlined)),
      );
    },
  );
}

class FarmLibrary extends StatefulWidget {
  const FarmLibrary({super.key});
  @override
  State<FarmLibrary> createState() => _FarmLibraryState();
}

class _FarmLibraryState extends State<FarmLibrary> {
  final store = FarmRecords.instance;
  String search = '', section = 'all', subgroup = '';
  bool favorites = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, FarmLocale.settings]),
    builder: (context, _) {
      final starred = (store.settings('library')['favorites'] as List? ?? [])
          .cast<String>()
          .toSet();
      final query = search.trim().toLowerCase();
      final catalog = allArticles;
      final subgroups = {
        for (final article in catalog)
          if (articleCategory(article) == section &&
              articleSubgroup(article).isNotEmpty)
            articleSubgroup(article),
      };
      final articles = catalog.where((a) {
        if (favorites && !starred.contains(a.id)) return false;
        if (query.isNotEmpty) {
          return [
            a.title.$1,
            a.title.$2,
            ...?guideEntries[a.id]?.titleAliases,
            for (final stage in stagesFor(a.id)) ...[stage.ru, stage.kk],
            botanical[a.id] ?? '',
          ].any((name) => name.toLowerCase().contains(query));
        }
        return (section == 'all' || articleCategory(a) == section) &&
            (subgroup.isEmpty || articleSubgroup(a) == subgroup);
      }).toList();
      final rows = <(String?, Article?)>[
        if (section == 'all' || query.isNotEmpty || subgroup.isNotEmpty)
          for (final article in articles) (null, article)
        else ...[
          for (final group in subgroups)
            if (articles.any((a) => articleSubgroup(a) == group)) ...[
              (group, null),
              for (final article in articles.where(
                (a) => articleSubgroup(a) == group,
              ))
                (null, article),
            ],
          for (final article in articles.where(
            (a) => articleSubgroup(a).isEmpty,
          ))
            (null, article),
        ],
      ];
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('Учебник хозяйства', 'Шаруашылық оқулығы'),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        onChanged: (v) => setState(() => search = v),
                        decoration: InputDecoration(
                          labelText: tr(
                            'Найти материал по названию',
                            'Материалды атауы бойынша іздеу',
                          ),
                          prefixIcon: const Icon(Icons.search),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final e in libraryGroups.entries)
                            if (query.isEmpty || e.key != 'poultry')
                              ChoiceChip(
                                label: Text(tr(e.value.$1, e.value.$2)),
                                selected: section == e.key,
                                onSelected: (_) => setState(() {
                                  section = e.key;
                                  subgroup = '';
                                }),
                              ),
                          FilterChip(
                            label: Text(tr('Избранное', 'Таңдаулы')),
                            selected: favorites,
                            onSelected: (v) => setState(() => favorites = v),
                          ),
                        ],
                      ),
                      if (subgroups.isNotEmpty && query.isEmpty)
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final key in subgroups)
                              FilterChip(
                                label: Text(
                                  tr(
                                    librarySubgroups[key]!.$1,
                                    librarySubgroups[key]!.$2,
                                  ),
                                ),
                                selected: subgroup == key,
                                onSelected: (selected) => setState(
                                  () => subgroup = selected ? key : '',
                                ),
                              ),
                          ],
                        ),
                      if (articles.isEmpty)
                        Text(
                          tr('Материалы не найдены.', 'Материал табылмады.'),
                        ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.builder(
                  itemCount: rows.length,
                  itemBuilder: (context, i) {
                    final (group, article) = rows[i];
                    if (group != null) {
                      final label = librarySubgroups[group]!;
                      return Padding(
                        padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                        child: Text(
                          tr(label.$1, label.$2),
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      );
                    }
                    final a = article!;
                    final category = libraryGroups[articleCategory(a)]!;
                    return Card(
                      child: ListTile(
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: GuidePhoto(id: a.photo, width: 54, height: 54),
                        ),
                        title: Text(tr(a.title.$1, a.title.$2)),
                        subtitle: Text(
                          botanical[a.id] ?? tr(category.$1, category.$2),
                        ),
                        trailing: Icon(
                          starred.contains(a.id)
                              ? Icons.star
                              : Icons.chevron_right,
                        ),
                        onTap: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ArticlePage(article: a),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class ArticlePage extends StatelessWidget {
  const ArticlePage({super.key, required this.article});
  final Article article;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      FarmRecords.instance,
      FarmLocale.settings,
      FarmImages.credits,
    ]),
    builder: (context, _) {
      final store = FarmRecords.instance;
      final starred = (store.settings('library')['favorites'] as List? ?? [])
          .cast<String>()
          .toSet();
      final credit = FarmImages.credits.value[article.photo] as Map?;
      final entry = guideEntries[article.id];
      final guideSource =
          entry?.source ??
          (article.group == 'poultry' ? poultryReference : null) ??
          switch (articleCategory(article)) {
            'animals' ||
            'forage' => 'https://extension.umn.edu/animals-and-livestock',
            'season' => 'https://www.kazhydromet.kz/ru/',
            _ => 'https://extension.umn.edu/crop-production',
          };
      return Scaffold(
        appBar: AppBar(
          title: Text(tr(article.title.$1, article.title.$2)),
          actions: [
            IconButton(
              tooltip: tr('Избранное', 'Таңдаулы'),
              icon: Icon(
                starred.contains(article.id) ? Icons.star : Icons.star_border,
              ),
              onPressed: () => saveFarmAction(context, () {
                if (!starred.remove(article.id)) {
                  starred.add(article.id);
                }
                return store.replace('library', {
                  'favorites': starred.toList(),
                });
              }),
            ),
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (credit != null && credit['generated'] == true) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: GuidePhoto(
                      id: article.photo,
                      width: double.infinity,
                      height: 200,
                    ),
                  ),
                  Text(
                    tr('Иллюстрация, созданная ИИ', 'ЖИ жасаған иллюстрация'),
                  ),
                  const SizedBox(height: 12),
                ] else if (credit != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: GuidePhoto(
                      id: article.photo,
                      width: double.infinity,
                      height: 230,
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        farmNative.invokeMethod<void>('open', credit['url']),
                    child: Text("${credit['author']} · ${credit['license']}"),
                  ),
                  if (credit['modified'] == true)
                    Text(
                      tr(
                        'Снимок уменьшен для офлайн-учебника.',
                        'Сурет офлайн оқулық үшін кішірейтілді.',
                      ),
                    ),
                  if ((credit['licenseUrl'] as String? ?? '').startsWith(
                    'https://',
                  ))
                    TextButton(
                      onPressed: () => farmNative.invokeMethod<void>(
                        'open',
                        credit['licenseUrl'],
                      ),
                      child: Text(
                        tr('Лицензия фотографии', 'Фотосурет лицензиясы'),
                      ),
                    ),
                ],
                if (article.group == 'trees')
                  Text(
                    FarmLocale.kazakh ? article.title.$1 : article.title.$2,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                if (articleSubgroup(article) == 'hazards') ...[
                  Text(
                    botanical[article.id]!,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'Для определения растения обратитесь к специалисту.',
                      'Өсімдіктің түрін анықтау үшін маманға жүгініңіз.',
                    ),
                  ),
                ],
                if (article.body.$1.isNotEmpty)
                  Text(
                    tr(article.body.$1, article.body.$2),
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(height: 1.5),
                  ),
                if (article.group == 'poultry' && article.id != 'chicken') ...[
                  PoultryReferencePhoto(species: article.id),
                  PoultryAnatomy(species: article.id),
                ],
                if (article.group == 'trees' ||
                    article.group == 'garden' ||
                    article.id == 'potato')
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      tr(
                        'Сроки в Казахстане зависят от региона, заморозков и сорта. Ориентируйтесь на местный прогноз и состояние почвы.',
                        'Қазақстанда мерзім өңірге, үсікке және сұрыпқа байланысты. Жергілікті болжам мен топырақ күйін ескеріңіз.',
                      ),
                    ),
                  ),
                if (animalAnatomy.contains(article.id) ||
                    article.id == 'chicken')
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.asset(
                        'assets/farm/anatomy-${article.id == 'chicken' ? 'poultry' : article.id}.jpg',
                        key: const ValueKey('animal-anatomy'),
                        width: double.infinity,
                        fit: BoxFit.contain,
                        semanticLabel: tr(
                          'Схема внешнего строения',
                          'Сыртқы дене құрылысының сызбасы',
                        ),
                      ),
                    ),
                  ),
                if (entry != null)
                  for (final (heading, body) in entry.sections)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr(heading.$1, heading.$2),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tr(body.$1, body.$2),
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(height: 1.45),
                          ),
                        ],
                      ),
                    ),
                if (stagesFor(article.id).isNotEmpty)
                  AnimalAgeGuide(
                    species: stageSpecies(article.id)!,
                    name: article.title,
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () =>
                        farmNative.invokeMethod<void>('open', guideSource),
                    icon: const Icon(Icons.open_in_new),
                    label: Text(
                      tr('Справочные материалы', 'Анықтамалық материалдар'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
