import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'farm_calculators.dart';
import 'farm_chat.dart';
import 'farm_inventory.dart';
import 'farm_library.dart';
import 'farm_livestock.dart';
import 'farm_map.dart';
import 'farm_poultry.dart';
import 'farm_local.dart';
import 'farm_market.dart';
import 'farm_notes.dart';
import 'farm_support.dart';
import 'farm_theme.dart';
import 'farm_tools.dart';
import 'farm_tractor.dart';
import 'farm_video_feed.dart';
import 'farm_weather.dart';
import 'farm_winter.dart';
import 'field_guide.dart';

const farmChannel = MethodChannel('aqyldy/android');
const forest = Color(0xff173e32);
const paper = Color(0xfff6f5ed);

class FarmApp extends StatelessWidget {
  const FarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: FarmLocale.settings,
      builder: (context, prefs, _) => MaterialApp(
        title: 'Ақылды Егін',
        debugShowCheckedModeBanner: false,
        theme: farmTheme(Brightness.light),
        darkTheme: farmTheme(Brightness.dark),
        themeMode: prefs.theme,
        locale: Locale(prefs.kazakh ? 'kk' : 'ru'),
        supportedLocales: const [Locale('ru'), Locale('kk')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(
              MediaQuery.textScalerOf(context)
                  .scale(prefs.scale)
                  .clamp(0.9, 2.0),
            ),
          ),
          child: child!,
        ),
        home: const FarmHome(),
      ),
    );
  }
}

class FarmHome extends StatefulWidget {
  const FarmHome({super.key});

  @override
  State<FarmHome> createState() => _FarmHomeState();
}

const sections = [
  ('Электронный паспорт', 'Участки, культуры и осмотры', Icons.map_outlined),
  ('План работ', 'Полив, осмотры и уборка', Icons.event_note_outlined),
  ('Умное пастбище', 'Решение о сенокосе', Icons.agriculture_outlined),
  ('Подготовка к зиме', 'Чек-лист и запас на сезон', Icons.ac_unit),
  ('Склад', 'Рулоны, масса и места хранения', Icons.warehouse_outlined),
  (
    'Господдержка',
    'Официальные услуги Казахстана',
    Icons.account_balance_outlined,
  ),
];

enum _HomeMenu { events, support, market }

class _FarmHomeState extends State<FarmHome> {
  int tab = 0;
  bool showTools = false;
  int? section;
  bool ready = false;
  bool saving = false;
  String? loadError;
  String? planDate;
  List<Map<String, String>> fields = [];
  List<Map<String, String>> jobs = [];
  List<Map<String, String>> stock = [];
  List<Map<String, String>> supplies = [];
  List<Map<String, String>> notices = [];
  Set<int> winter = {};
  int? forageDays;
  double dailyUse = 0;

  @override
  void initState() {
    super.initState();
    FarmRecords.instance.addListener(_featuresChanged);
    farmNative.setMethodCallHandler((call) async {
      if (call.method == 'animalLink' && mounted) {
        _animalLink(call.arguments as String?);
      }
    });
    _initialize();
  }

  void _featuresChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _initialize() async {
    await Future.wait([
      load(),
      FarmLocale.load(),
      FarmImages.load(),
      _loadFeatures(),
    ]);
    if (!mounted) return;
    FarmWeather.instance.start();
    try {
      final link = await farmNative.invokeMethod<String>('initialLink');
      if (mounted) _animalLink(link);
    } catch (_) {}
  }

  Future<void> _loadFeatures({bool refresh = false}) async {
    try {
      await FarmRecords.instance.load(refresh: refresh);
    } catch (_) {
      if (mounted) {
        message(
          tr(
            'Не удалось загрузить новые разделы.',
            'Жаңа бөлімдерді жүктеу мүмкін болмады.',
          ),
        );
      }
    }
  }

  void _animalLink(String? raw) {
    final link = Uri.tryParse(raw ?? '');
    if (link?.scheme == 'aqyldy' &&
        link?.host == 'video' &&
        link?.pathSegments.length == 1 &&
        RegExp(r'^[0-9a-f]{32}$').hasMatch(link!.pathSegments.single)) {
      push(FarmVideoFeed(initialId: link.pathSegments.single));
      return;
    }
    if (link?.scheme == 'aqyldy' &&
        link?.host == 'animal' &&
        link?.pathSegments.length == 1) {
      push(
        LivestockPage(
          reminder: addReminder,
          initialId: link!.pathSegments.single,
        ),
      );
    }
  }

  @override
  void dispose() {
    farmNative.setMethodCallHandler(null);
    FarmRecords.instance.removeListener(_featuresChanged);
    FarmWeather.instance.stop();
    super.dispose();
  }

  void push(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));
  void livestock() => push(LivestockPage(reminder: addReminder));
  void poultry() => push(
    PoultryPage(
      reminder: addReminder,
      openAnimals: livestock,
      openMarket: () => push(const FarmMarket(poultry: true)),
    ),
  );
  void advancedWinter() => push(
    WinterPlanner(
      stock: feedStock(FarmRecords.instance.rows('inventory'), hay: mass),
      openLivestock: livestock,
      openPoultry: poultry,
    ),
  );
  void inventory() => push(
    InventoryPage(
      legacy: () {
        Navigator.of(context).pop();
        showSection(4);
      },
      openWinter: advancedWinter,
    ),
  );
  void trackWork() => push(TractorPage(reminder: addReminder));
  void weather() => push(const WeatherPage());

  Future<void> addReminder(String title, String location, DateTime date) async {
    if (!await persist(() {
      jobs.add({
        'Название': title,
        'Участок или место': location,
        'date': todayIso(date),
      });
      jobs.sort((a, b) => a['date']!.compareTo(b['date']!));
    })) {
      throw StateError('reminder save failed');
    }
  }

  Future<void> load() async {
    try {
      final raw = await farmChannel.invokeMethod<String>('load');
      if (!mounted) return;
      final data = raw == null
          ? <String, dynamic>{}
          : jsonDecode(raw) as Map<String, dynamic>;
      List<Map<String, String>> rows(String key) => (data[key] as List? ?? [])
          .map((item) => Map<String, String>.from(item as Map))
          .toList();
      setState(() {
        fields = rows('fields');
        jobs = rows('jobs');
        stock = rows('stock');
        supplies = rows('supplies');
        notices = rows('notices');
        winter = (data['winter'] as List? ?? []).cast<int>().toSet();
        forageDays = data['forageDays'] as int?;
        dailyUse = (data['dailyUse'] as num?)?.toDouble() ?? 0;
        ready = true;
        loadError = null;
      });
    } on MissingPluginException {
      if (mounted) setState(() => ready = true);
    } catch (_) {
      if (mounted) {
        setState(
          () => loadError = tr(
            'Не удалось открыть локальные данные.',
            'Жергілікті деректерді ашу мүмкін болмады.',
          ),
        );
      }
    }
  }

  Future<bool> persist(VoidCallback change) async {
    if (saving) return false;
    final beforeFields = List.of(fields);
    final beforeJobs = List.of(jobs);
    final beforeStock = List.of(stock);
    final beforeSupplies = List.of(supplies);
    final beforeNotices = List.of(notices);
    final beforeWinter = Set.of(winter);
    final beforeDays = forageDays;
    final beforeUse = dailyUse;
    setState(() {
      saving = true;
      change();
    });
    try {
      final saved = await farmChannel.invokeMethod<bool>(
        'save',
        jsonEncode({
          'fields': fields,
          'jobs': jobs,
          'stock': stock,
          'supplies': supplies,
          'notices': notices,
          'winter': winter.toList(),
          'forageDays': forageDays,
          'dailyUse': dailyUse,
        }),
      );
      if (saved != true) throw StateError('Storage write failed');
      return true;
    } catch (_) {
      if (mounted) {
        setState(() {
          fields = beforeFields;
          jobs = beforeJobs;
          stock = beforeStock;
          supplies = beforeSupplies;
          notices = beforeNotices;
          winter = beforeWinter;
          forageDays = beforeDays;
          dailyUse = beforeUse;
        });
        message(
          tr(
            'Изменения не сохранились. Повторите попытку.',
            'Өзгерістер сақталмады. Қайталап көріңіз.',
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> open(String url) async {
    try {
      await farmChannel.invokeMethod<void>('open', url);
    } catch (_) {
      if (mounted) {
        message(
          tr('Не удалось открыть ссылку.', 'Сілтемені ашу мүмкін болмады.'),
        );
      }
    }
  }

  void showSection(int i) => setState(() {
    tab = 0;
    section = i;
    if (i != 1) planDate = null;
  });

  void selectTab(int value) => setState(() {
    tab = value;
    section = null;
  });

  @override
  Widget build(BuildContext context) {
    final activeSection = section;
    return PopScope(
      canPop: activeSection == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && section != null) setState(() => section = null);
      },
      child: Scaffold(
        appBar: AppBar(
          leading: activeSection == null
              ? null
              : BackButton(onPressed: () => setState(() => section = null)),
          title: Text(switch (activeSection) {
            5 => tr('Государственная поддержка', 'Мемлекеттік қолдау'),
            final int index => sectionTitle(index),
            null when tab == 3 => tr('События', 'Оқиғалар'),
            null => 'Ақылды Егін',
          }),
          actions: [
            IconButton(
              tooltip: tr('Настройки', 'Баптаулар'),
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => FarmSettings(
                    reloaded: () async {
                      await Future.wait([
                        load(),
                        FarmLocale.load(),
                        _loadFeatures(refresh: true),
                      ]);
                      FarmWeather.instance.stop();
                      await FarmWeather.instance.start();
                    },
                  ),
                ),
              ),
            ),
            TextButton(
              onPressed: () => saveFarmAction(
                context,
                () => FarmLocale.save(
                  FarmLocale.settings.value.copyWith(
                    kazakh: !FarmLocale.kazakh,
                  ),
                ),
              ),
              child: Text(FarmLocale.kazakh ? 'KZ' : 'RU'),
            ),
            PopupMenuButton<_HomeMenu>(
              tooltip: tr('Другие разделы', 'Басқа бөлімдер'),
              onSelected: (value) => switch (value) {
                _HomeMenu.events => selectTab(3),
                _HomeMenu.support => showSection(5),
                _HomeMenu.market => push(const FarmMarket()),
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _HomeMenu.events,
                  child: Text(tr('События', 'Оқиғалар')),
                ),
                PopupMenuItem(
                  value: _HomeMenu.support,
                  child: Text(
                    tr('Государственная поддержка', 'Мемлекеттік қолдау'),
                  ),
                ),
                const PopupMenuItem(
                  value: _HomeMenu.market,
                  child: Text('АгроМаркет'),
                ),
              ],
            ),
          ],
        ),
        body: !ready
            ? Center(
                child: loadError == null
                    ? const CircularProgressIndicator()
                    : TextButton(
                        onPressed: load,
                        child: Text(
                          '$loadError ${tr('Повторить', 'Қайталау')}',
                        ),
                      ),
              )
            : IndexedStack(
                index: tab,
                children: [
                  frame(
                    activeSection == null
                        ? dashboard()
                        : sectionBody(activeSection),
                    key: ValueKey(activeSection),
                  ),
                  const FarmLibrary(),
                  const FarmChat(channel: farmChannel),
                  frame(alerts()),
                ],
              ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab == 3 ? 0 : tab,
          labelBehavior:
              MediaQuery.sizeOf(context).width < 500 &&
                  MediaQuery.textScalerOf(context).scale(12) > 15
              ? NavigationDestinationLabelBehavior.alwaysHide
              : NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (value) {
            if (value == 3) {
              push(const FarmVideoFeed());
            } else {
              selectTab(value);
            }
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home),
              label: tr('Хозяйство', 'Шаруашылық'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              label: tr('Учебник', 'Оқулық'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.auto_awesome_outlined),
              label: tr('ИИ-чат', 'ЖИ-чат'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.play_circle_outline),
              label: tr('АгроВидео', 'Агробейне'),
            ),
          ],
        ),
      ),
    );
  }

  Widget frame(List<Widget> children, {Key? key}) => Center(
    key: key,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 940),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: children,
      ),
    ),
  );

  Widget heading(String value) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(
      value,
      style: Theme.of(context).textTheme.titleLarge
          ?.copyWith(fontWeight: FontWeight.bold),
    ),
  );

  Widget tile(
    IconData icon,
    String title,
    String subtitle, [
    VoidCallback? action,
  ]) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: action == null ? null : const Icon(Icons.chevron_right),
      onTap: action,
    ),
  );

  static const _sectionKk = [
    'Танап паспорты',
    'Жұмыс жоспары',
    'Ақылды жайылым',
    'Қысқа дайындық',
    'Қойма',
    'Мемлекеттік қолдау',
  ];
  static const _descriptionKk = [
    'Учаскелер, дақылдар мен тексерулер',
    'Суару, тексеру және жинау',
    'Шабындықты тексеру',
    'Тізім және маусымдық қор',
    'Орамдар, салмақ және сақтау орындары',
    'Қазақстанның ресми қызметтері',
  ];

  String sectionTitle(int index) => tr(sections[index].$1, _sectionKk[index]);
  String sectionSubtitle(int index) =>
      tr(sections[index].$2, _descriptionKk[index]);
  List<(String, String, IconData, VoidCallback)> routes() => [
    (
      tr('АгроКарта Казахстана', 'Қазақстанның агрокартасы'),
      tr('Карта и отметки хозяйства', 'Карта және шаруашылық белгілері'),
      Icons.map_outlined,
      () => push(const FarmMapPage()),
    ),
    (
      'АгроМаркет',
      tr(
        'Покупка и продажа фермерских товаров',
        'Фермерлік тауарларды сатып алу және сату',
      ),
      Icons.storefront_outlined,
      () => push(const FarmMarket()),
    ),
    (
      tr('АгроВидео', 'Агробейне'),
      tr(
        'Видео и материалы фермеров',
        'Фермерлердің бейнелері мен материалдары',
      ),
      Icons.play_circle_outline,
      () => push(const FarmVideoFeed()),
    ),
    (
      tr('Мой скот', 'Менің малым'),
      tr('Бирки, здоровье и стада', 'Сырғалар, денсаулық және табындар'),
      Icons.pets_outlined,
      livestock,
    ),
    (
      poultryTitle,
      tr(
        'Группы кур, яйца, корм и вода',
        'Тауық топтары, жұмыртқа, жем және су',
      ),
      Icons.egg_outlined,
      poultry,
    ),
    (
      tr('План зимовки', 'Қыстату жоспары'),
      tr('Корма и готовность помещений', 'Азық және қора дайындығы'),
      Icons.ac_unit,
      advancedWinter,
    ),
    (
      tr('Режим тракториста', 'Тракторшы режимі'),
      tr('Маршрут, время и рулоны', 'Бағыт, уақыт және орамдар'),
      Icons.agriculture_outlined,
      trackWork,
    ),
    (
      tr('Склад ресурсов', 'Ресурс қоймасы'),
      tr('Поступления, расход и остатки', 'Кіріс, шығыс және қалдық'),
      Icons.inventory_2_outlined,
      inventory,
    ),
    (
      tr('Калькуляторы', 'Калькуляторлар'),
      tr('Корм, топливо и площадь', 'Азық, жанармай және аудан'),
      Icons.calculate_outlined,
      () => push(const CalculatorsPage()),
    ),
    (
      tr('Заметки и контакты', 'Жазбалар мен байланыстар'),
      tr('Записная книжка фермера', 'Фермердің жазба кітапшасы'),
      Icons.contact_phone_outlined,
      () => push(NotesPage(reminder: addReminder)),
    ),
    (
      tr('Погода', 'Ауа райы'),
      tr('Прогноз и время для укоса', 'Болжам және шабу уақыты'),
      Icons.cloud_outlined,
      weather,
    ),
    (
      tr('Статистика и финансы', 'Статистика және қаржы'),
      tr('Поголовье, выручка и расходы', 'Мал саны, түсім және шығын'),
      Icons.bar_chart,
      () => push(FarmStatistics(fields: fields.length, tasks: jobs.length)),
    ),
  ];

  List<Widget> dashboard() {
    final daily = jobs
        .where((j) => j['date'] == todayIso() && j['done'] != '1')
        .length;
    final animals = FarmRecords.instance
        .rows('animals')
        .where(animalActive)
        .length;
    return [
      for (final item in routes().where(
        (item) => item.$3 == Icons.pets_outlined,
      ))
        tile(item.$3, item.$1, item.$2, item.$4),
      ListenableBuilder(
        listenable: FarmWeather.instance,
        builder: (context, _) {
          final forecast = FarmWeather.instance;
          final temperature =
              (forecast.data['current'] as Map?)?['temperature_2m'] as num?;
          return tile(
            Icons.cloud_outlined,
            tr('Погода', 'Ауа райы'),
            temperature == null
                ? tr('Прогноз и время для укоса', 'Болжам және шабу уақыты')
                : forecast.cached
                ? tr(
                    '${temperature.round()} °C · сохранённый прогноз',
                    '${temperature.round()} °C · сақталған болжам',
                  )
                : '${temperature.round()} °C',
            weather,
          );
        },
      ),
      FarmHero(
        fields: fields.length,
        jobs: jobs.where((r) => r['done'] != '1').length,
        animals: animals,
        hay: feedStock(
          FarmRecords.instance.rows('inventory'),
          hay: mass,
        )['hay']!.toStringAsFixed(0),
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        children: [
          FarmNetworkBadge(open: weather),
          ActionChip(
            avatar: const Icon(Icons.today_outlined, size: 18),
            label: Text(tr('Сегодня: $daily задач', 'Бүгін: $daily тапсырма')),
            onPressed: () {
              planDate = todayIso();
              showSection(1);
            },
          ),
          ActionChip(
            avatar: const Icon(Icons.search, size: 18),
            label: Text(tr('Поиск', 'Іздеу')),
            onPressed: searchApp,
          ),
        ],
      ),
      Semantics(
        expanded: showTools,
        child: Card(
          child: ListTile(
            leading: const Icon(Icons.agriculture_outlined),
            title: Text(tr('Инструменты хозяйства', 'Шаруашылық құралдары')),
            trailing: Icon(showTools ? Icons.expand_less : Icons.expand_more),
            onTap: () => setState(() => showTools = !showTools),
          ),
        ),
      ),
      if (showTools) ...[
        for (final item in routes().where(
          (item) => !const [
            Icons.cloud_outlined,
            Icons.pets_outlined,
            Icons.storefront_outlined,
            Icons.play_circle_outline,
          ].contains(item.$3),
        ))
          tile(item.$3, item.$1, item.$2, item.$4),
        for (var i = 0; i < 5; i++)
          tile(
            sections[i].$3,
            sectionTitle(i),
            sectionSubtitle(i),
            () => showSection(i),
          ),
      ],
    ];
  }

  Future<void> searchApp() async {
    final options = [
      ...routes(),
      for (var i = 0; i < sections.length; i++)
        (
          sectionTitle(i),
          sectionSubtitle(i),
          sections[i].$3,
          () => showSection(i),
        ),
      for (final a in allArticles)
        (
          tr(a.title.$1, a.title.$2),
          tr('Учебник', 'Оқулық'),
          Icons.menu_book_outlined,
          () => push(ArticlePage(article: a)),
        ),
      for (final row in FarmRecords.instance.rows('animals'))
        (
          animalName(row),
          optionName(species, row['species']),
          Icons.pets_outlined,
          () => push(
            AnimalDetails(id: row['id'] as String, reminder: addReminder),
          ),
        ),
    ];
    final go = await showDialog<VoidCallback>(
      context: context,
      builder: (dialog) {
        var query = '';
        return StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: Text(tr('Поиск по хозяйству', 'Шаруашылық бойынша іздеу')),
            content: SizedBox(
              width: 500,
              height: 410,
              child: Column(
                children: [
                  TextField(
                    autofocus: true,
                    onChanged: (v) =>
                        update(() => query = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      labelText: tr(
                        'Раздел, статья или бирка',
                        'Бөлім, мақала немесе сырға',
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final item
                            in options
                                .where(
                                  (r) => '${r.$1} ${r.$2}'
                                      .toLowerCase()
                                      .contains(query),
                                )
                                .take(25))
                          ListTile(
                            leading: Icon(item.$3),
                            title: Text(item.$1),
                            subtitle: Text(item.$2),
                            onTap: () => Navigator.pop(dialog, item.$4),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (mounted) go?.call();
  }

  List<Widget> sectionBody(int i) => switch (i) {
    0 => records(
      fields,
      fieldLabels,
      'Участок',
      (row) =>
          "${row['Культура']} · ${row['Площадь, га']} га\n${row['Состояние']}",
      after: (row, index) => [
        const Divider(),
        tile(
          Icons.history,
          tr('История осмотров', 'Тексеру тарихы'),
          row['history'] ?? tr('Осмотров пока нет', 'Тексерулер әлі жоқ'),
          () async {
            final visit = await form(tr('Новый осмотр', 'Жаңа тексеру'), const [
              'Состояние',
              'Наблюдение',
            ]);
            if (visit == null || !mounted) return;
            final date = MaterialLocalizations.of(context)
                .formatShortDate(DateTime.now());
            final entry =
                "$date · ${visit['Состояние']} · ${visit['Наблюдение']}";
            final old = row['history'];
            await persist(
              () => fields[index] = {
                ...row,
                'Состояние': visit['Состояние']!,
                'history': old == null ? entry : '$entry\n$old',
              },
            );
          },
        ),
      ],
    ),
    1 => plan(),
    2 => pasture(),
    3 => winterPage(),
    4 => [
      OutlinedButton.icon(
        onPressed: inventory,
        icon: const Icon(Icons.warehouse_outlined),
        label: Text(
          tr(
            'Склад ресурсов и история движения',
            'Ресурс қоймасы және қозғалыс тарихы',
          ),
        ),
      ),
      ...records(
        stock,
        stockLabels,
        'Партия сена',
        (row) =>
            "${row['Рулоны']} рул. · ${row['Масса рулона, кг']} кг/рул. · ${row['Место хранения']}",
      ),
      heading(
        tr(
          'Всего сена · ${mass.toStringAsFixed(0)} кг',
          'Барлық шөп · ${mass.toStringAsFixed(0)} кг',
        ),
      ),
      heading(_fieldName('Другие запасы')),
      ...records(
        supplies,
        supplyLabels,
        'Другие запасы',
        (row) =>
            "${row['Количество']} ${row['Единица измерения']} · ${row['Место хранения']}",
      ),
    ],
    _ => [
      FilledButton.tonalIcon(
        onPressed: () => push(const SupportPage()),
        icon: const Icon(Icons.account_balance_outlined),
        label: Text(
          tr('Все программы поддержки', 'Барлық қолдау бағдарламалары'),
        ),
      ),
      heading(tr('Субсидии в Казахстане', 'Қазақстандағы субсидиялар')),
      tile(
        Icons.spa_outlined,
        tr('Приоритетные культуры', 'Басым дақылдар'),
        tr(
          'Описание услуги и подача заявки',
          'Қызмет сипаттамасы және өтінім беру',
        ),
        () => open('https://www.gov.kz/services/3377?lang=ru'),
      ),
      tile(
        Icons.agriculture_outlined,
        tr('Инвестиции в АПК', 'АӨК инвестициялары'),
        tr(
          'Условия возмещения части расходов',
          'Шығынның бір бөлігін өтеу шарттары',
        ),
        () => open('https://www.gov.kz/services/3854?lang=ru'),
      ),
      tile(
        Icons.launch,
        'Gosagro',
        tr('Портал для подачи заявки с ЭЦП', 'ЭЦҚ арқылы өтінім беру порталы'),
        () => open('https://gosagro.kz/'),
      ),
    ],
  };

  static const _fieldTranslations = {
    'Название': 'Атауы',
    'Культура': 'Дақыл',
    'Площадь, га': 'Аудан, га',
    'Состояние': 'Күйі',
    'Местоположение': 'Орналасуы',
    'Наблюдение': 'Бақылау',
    'Рулоны': 'Орам саны',
    'Масса рулона, кг': 'Орам салмағы, кг',
    'Место хранения': 'Сақтау орны',
    'Количество': 'Мөлшері',
    'Единица измерения': 'Өлшем бірлігі',
    'Расход сена в день, кг': 'Күндік шөп шығыны, кг',
    'Дней до конца зимовки': 'Қыстау аяқталғанға дейінгі күн',
    'Участок или место': 'Учаске немесе орын',
    'Участок': 'Учаске',
    'Партия сена': 'Шөп партиясы',
    'Другие запасы': 'Басқа қорлар',
  };
  String _fieldName(String label) =>
      tr(label, _fieldTranslations[label] ?? label);
  static const fieldLabels = [
    'Название',
    'Культура',
    'Площадь, га',
    'Состояние',
    'Местоположение',
  ];
  static const stockLabels = [
    'Название',
    'Рулоны',
    'Масса рулона, кг',
    'Место хранения',
  ];
  static const supplyLabels = [
    'Название',
    'Количество',
    'Единица измерения',
    'Место хранения',
  ];
  static const positiveLabels = {
    'Количество',
    'Площадь, га',
    'Масса рулона, кг',
    'Расход сена в день, кг',
  };
  static const integerLabels = {'Рулоны', 'Дней до конца зимовки'};

  double number(String? text) =>
      double.tryParse((text ?? '').replaceAll(',', '.')) ?? 0;
  double get mass => stock.fold(
    0.0,
    (total, row) =>
        total + number(row['Рулоны']) * number(row['Масса рулона, кг']),
  );

  List<Widget> records(
    List<Map<String, String>> rows,
    List<String> labels,
    String label,
    String Function(Map<String, String>) summary, {
    List<Widget> Function(Map<String, String>, int)? after,
  }) => [
    FilledButton.icon(
      onPressed: saving
          ? null
          : () async {
              final values = await form(
                tr('Добавить запись', 'Жазба қосу'),
                labels,
              );
              if (values != null) await persist(() => rows.add(values));
            },
      icon: const Icon(Icons.add),
      label: Text('${tr('Добавить', 'Қосу')} · ${_fieldName(label)}'),
    ),
    const SizedBox(height: 8),
    if (rows.isEmpty)
      Padding(
        padding: const EdgeInsets.all(12),
        child: Text(
          tr('Здесь появятся ваши записи.', 'Жазбаларыңыз осында көрсетіледі.'),
        ),
      ),
    for (final (index, row) in rows.indexed)
      Card(
        child: ExpansionTile(
          title: Text(row['Название'] ?? _fieldName(label)),
          subtitle: Text(summary(row)),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            for (final field in labels.skip(1))
              ListTile(
                dense: true,
                title: Text(_fieldName(field)),
                subtitle: Text(row[field] ?? ''),
              ),
            ...?after?.call(row, index),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  onPressed: saving
                      ? null
                      : () async {
                          final updates = await form(
                            tr('Изменить запись', 'Жазбаны өзгерту'),
                            labels,
                            row,
                          );
                          if (updates != null) {
                            await persist(
                              () => rows[index] = {...row, ...updates},
                            );
                          }
                        },
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tr('Изменить', 'Өзгерту')),
                ),
                TextButton.icon(
                  onPressed: saving ? null : () => remove(rows, index),
                  icon: const Icon(Icons.delete_outline),
                  label: Text(tr('Удалить', 'Жою')),
                ),
              ],
            ),
          ],
        ),
      ),
  ];

  Future<void> remove(List<Map<String, String>> rows, int index) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr('Удалить запись?', 'Жазбаны жою керек пе?')),
        content: Text(rows[index]['Название'] ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('Отмена', 'Болдырмау')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr('Удалить', 'Жою')),
          ),
        ],
      ),
    );
    if (yes == true && mounted) await persist(() => rows.removeAt(index));
  }

  Future<Map<String, String>?> form(
    String title,
    List<String> labels, [
    Map<String, String>? initial,
  ]) async {
    final formKey = GlobalKey<FormState>();
    final values = <String, String>{};
    return showDialog<Map<String, String>>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final label in labels)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: TextFormField(
                      initialValue: initial?[label],
                      decoration: InputDecoration(labelText: _fieldName(label)),
                      keyboardType:
                          positiveLabels.contains(label) ||
                              integerLabels.contains(label)
                          ? const TextInputType.numberWithOptions(decimal: true)
                          : TextInputType.text,
                      validator: (input) {
                        final value = input?.trim() ?? '';
                        if (value.isEmpty) {
                          return tr('Заполните поле', 'Жолды толтырыңыз');
                        }
                        if (integerLabels.contains(label) &&
                            ((int.tryParse(value) ?? -1) < 0 ||
                                number(value) > 1000000)) {
                          return tr(
                            'Введите целое число от 0 до 1 000 000',
                            '0-ден 1 000 000-ға дейін бүтін сан енгізіңіз',
                          );
                        }
                        if (positiveLabels.contains(label) &&
                            (!number(value).isFinite ||
                                number(value) <= 0 ||
                                number(value) > 100000000)) {
                          return tr(
                            'Введите положительное число до 100 000 000',
                            '100 000 000-ға дейін оң сан енгізіңіз',
                          );
                        }
                        return null;
                      },
                      onSaved: (value) => values[label] = value!.trim(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(tr('Отмена', 'Болдырмау')),
          ),
          FilledButton(
            onPressed: () {
              final current = formKey.currentState!;
              if (current.validate()) {
                current.save();
                Navigator.pop(dialog, values);
              }
            },
            child: Text(tr('Сохранить', 'Сақтау')),
          ),
        ],
      ),
    );
  }

  List<Widget> plan() => [
    OutlinedButton.icon(
      onPressed: poultry,
      icon: const Icon(Icons.egg_outlined),
      label: Text(tr('Работы в курятнике', 'Тауық қорасындағы жұмыстар')),
    ),
    Wrap(
      spacing: 8,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(planDate ?? tr('Календарь', 'Күнтізбе')),
          onPressed: () async {
            final now = DateTime.now();
            final date = await showDatePicker(
              context: context,
              firstDate: DateTime(now.year - 10),
              lastDate: DateTime(now.year + 5),
              initialDate: DateTime.tryParse(planDate ?? '') ?? now,
            );
            if (date != null && mounted) {
              setState(() => planDate = todayIso(date));
            }
          },
        ),
        if (planDate != null)
          TextButton(
            onPressed: () => setState(() => planDate = null),
            child: Text(tr('Все работы', 'Барлық жұмыс')),
          ),
      ],
    ),
    TextButton.icon(
      onPressed: enableReminders,
      icon: const Icon(Icons.notifications_active_outlined),
      label: Text(tr('Разрешить напоминания', 'Еске салуға рұқсат беру')),
    ),
    Text(
      tr(
        'Android напомнит о работах утром в день их выполнения.',
        'Android жұмыс күні таңертең еске салады.',
      ),
    ),
    const SizedBox(height: 8),
    FilledButton.icon(
      onPressed: saving ? null : addJob,
      icon: const Icon(Icons.add),
      label: Text(tr('Запланировать работу', 'Жұмысты жоспарлау')),
    ),
    const SizedBox(height: 8),
    if (jobs.isEmpty)
      Text(
        tr(
          'Запланируйте полив, осмотр или уборку.',
          'Суару, тексеру немесе жинауды жоспарлаңыз.',
        ),
      ),
    if (planDate != null && !jobs.any((job) => job['date'] == planDate))
      Text(tr('На эту дату записей нет.', 'Бұл күнге жазба жоқ.')),
    for (final (index, job) in jobs.indexed.where(
      (item) => planDate == null || item.$2['date'] == planDate,
    ))
      Card(
        child: ListTile(
          leading: Checkbox(
            value: job['done'] == '1',
            onChanged: saving
                ? null
                : (done) => persist(
                    () => jobs[index] = {
                      ...job,
                      'done': done == true ? '1' : '0',
                    },
                  ),
          ),
          title: Text(job['Название']!),
          subtitle: Text("${job['date']} · ${job['Участок или место']}"),
          trailing: IconButton(
            tooltip: tr('Удалить задачу', 'Тапсырманы жою'),
            onPressed: saving ? null : () => remove(jobs, index),
            icon: const Icon(Icons.delete_outline),
          ),
        ),
      ),
  ];

  Future<void> enableReminders() async {
    try {
      final enabled = await farmChannel.invokeMethod<bool>('enableAlerts');
      if (!mounted) return;
      message(
        enabled == true
            ? tr('Напоминания включены.', 'Еске салу қосылды.')
            : tr(
                'Разрешите уведомления в Android и проверьте их доступность снова.',
                'Android хабарламаларына рұқсат беріп, қайта тексеріңіз.',
              ),
      );
    } catch (_) {
      if (mounted) {
        message(
          tr(
            'Не удалось включить напоминания.',
            'Еске салуды қосу мүмкін болмады.',
          ),
        );
      }
    }
  }

  Future<void> addJob() async {
    final now = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
      initialDate: now,
    );
    if (date == null || !mounted) return;
    final values = await form(tr('Новая работа', 'Жаңа жұмыс'), [
      'Название',
      'Участок или место',
    ]);
    if (values == null || !mounted) return;
    await persist(() {
      jobs.add({...values, 'date': date.toIso8601String().split('T').first});
      jobs.sort((a, b) => a['date']!.compareTo(b['date']!));
    });
  }

  List<Widget> pasture() => [
    ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: const GuidePhoto(
        id: 'tractor',
        height: 130,
        width: double.infinity,
      ),
    ),
    const SizedBox(height: 10),
    FilledButton.tonalIcon(
      onPressed: trackWork,
      icon: const Icon(Icons.route),
      label: Text(tr('Записать работу трактора', 'Трактор жұмысын жазу')),
    ),
    heading(tr('Можно ли косить?', 'Шөп шабуға бола ма?')),
    Text(
      tr(
        'Оцените кормовую траву, состояние участка и прогноз перед выездом.',
        'Шығар алдында азықтық шөпті, учаске күйі мен болжамды бағалаңыз.',
      ),
    ),
    const SizedBox(height: 10),
    FilledButton.icon(
      onPressed: assessPasture,
      icon: const Icon(Icons.fact_check_outlined),
      label: Text(tr('Оценить сенокос', 'Шабындықты бағалау')),
    ),
    const SizedBox(height: 12),
    tile(
      Icons.menu_book_outlined,
      tr('Кормовые культуры', 'Азықтық дақылдар'),
      tr(
        'Сроки укоса и особенности выращивания',
        'Шабу мерзімі және өсіру ерекшеліктері',
      ),
      () => setState(() {
        tab = 1;
        section = null;
      }),
    ),
    tile(
      Icons.inventory_2_outlined,
      tr('Поле → валок → рулон', 'Танап → десте → орам'),
      tr(
        'Укосите подтверждённую кормовую траву, дайте ей просохнуть, измерьте влажность и только затем прессуйте.',
        'Азыққа жарамды шөпті шауып, кептіріңіз. Ылғалды өлшегеннен кейін престеңіз.',
      ),
    ),
    tile(
      Icons.visibility_outlined,
      tr('Осмотр перед выездом', 'Шығу алдындағы тексеру'),
      tr(
        'Уберите препятствия, осмотрите склон и грунт. Сверьте настройки и ограничения с инструкцией к технике.',
        'Кедергілерді алып, еңіс пен топырақты тексеріңіз. Баптау мен шектеуді техника нұсқаулығымен салыстырыңыз.',
      ),
    ),
  ];

  Future<void> assessPasture() async {
    final checks = [
      tr(
        'Кормовые виды подтверждены, опасных растений не обнаружено',
        'Азықтық түрлер расталды, қауіпті өсімдіктер анықталмады',
      ),
      tr(
        'Участок осмотрен, препятствия отмечены, грунт выдерживает технику',
        'Учаске қаралды, кедергілер белгіленді, топырақ техниканы көтереді',
      ),
      tr(
        'Прогноз даёт время на просушку',
        'Болжам шөпті кептіруге уақыт береді',
      ),
      tr(
        'Техника и средства измерения влажности готовы',
        'Техника мен ылғал өлшегіш дайын',
      ),
    ];
    final selected = <int>{};
    await showDialog<void>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(tr('Проверка сенокоса', 'Шабындықты тексеру')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (i, label) in checks.indexed)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: selected.contains(i),
                    title: Text(label),
                    onChanged: (value) => update(
                      () =>
                          value == true ? selected.add(i) : selected.remove(i),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  selected.length == checks.length
                      ? tr(
                          'Основные условия отмечены. Перед прессованием проверьте влажность в нескольких местах валка.',
                          'Негізгі шарттар белгіленді. Престеу алдында дестенің бірнеше жерінде ылғалды тексеріңіз.',
                        )
                      : tr(
                          'Отложите выезд, пока не проверите все условия.',
                          'Барлық шартты тексергенге дейін шығуды кейінге қалдырыңыз.',
                        ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: Text(tr('Закрыть', 'Жабу')),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> winterPage() {
    final days = forageDays;
    final requiredMass = (days ?? 0) * dailyUse;
    return [
      FilledButton.tonalIcon(
        onPressed: advancedWinter,
        icon: const Icon(Icons.calculate_outlined),
        label: Text(
          tr('План по поголовью и кормам', 'Мал мен азық бойынша жоспар'),
        ),
      ),
      heading(
        tr(
          'Подготовка · ${winter.length} из ${winterSteps.length}',
          'Дайындық · ${winterSteps.length} ішінен ${winter.length}',
        ),
      ),
      for (final (index, step) in winterSteps.indexed)
        CheckboxListTile(
          value: winter.contains(index),
          title: Text(tr(step, winterStepsKk[index])),
          onChanged: saving
              ? null
              : (value) => persist(
                  () =>
                      value == true ? winter.add(index) : winter.remove(index),
                ),
        ),
      heading(tr('Запас сена', 'Шөп қоры')),
      Text(
        tr(
          'В наличии ${mass.toStringAsFixed(0)} кг.',
          'Қорда ${mass.toStringAsFixed(0)} кг.',
        ),
      ),
      if (days != null)
        Text(
          tr(
                'На $days дн. нужно ${requiredMass.toStringAsFixed(0)} кг. ',
                '$days күнге ${requiredMass.toStringAsFixed(0)} кг қажет. ',
              ) +
              (mass < requiredMass
                  ? tr(
                      'Дефицит ${(requiredMass - mass).ceil()} кг.',
                      '${(requiredMass - mass).ceil()} кг жетіспейді.',
                    )
                  : tr(
                      'Запаса достаточно по заданному расходу.',
                      'Көрсетілген шығынға қор жеткілікті.',
                    )),
        ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: saving
            ? null
            : () async {
                final values = await form(tr('Расчёт на зиму', 'Қысқы есеп'), [
                  'Дней до конца зимовки',
                  'Расход сена в день, кг',
                ]);
                if (values != null) {
                  await persist(() {
                    forageDays = int.parse(values['Дней до конца зимовки']!);
                    dailyUse = number(values['Расход сена в день, кг']);
                  });
                }
              },
        child: Text(tr('Указать расход и срок', 'Шығын мен мерзімді көрсету')),
      ),
    ];
  }

  List<Widget> alerts() {
    final today = DateTime.now().toIso8601String().split('T').first;
    final due = jobs.where(
      (job) => job['done'] != '1' && job['date']!.compareTo(today) <= 0,
    );
    final deficit = (forageDays ?? 0) * dailyUse - mass;
    final resources = FarmRecords.instance.rows('inventory');
    final balances = computeWinter(
      animals: FarmRecords.instance.rows('animals'),
      plan: FarmRecords.instance.settings('winter_plan'),
      stock: feedStock(resources, hay: mass),
      poultryGroups: FarmRecords.instance.rows('poultry_groups'),
    );
    return [
      heading(tr('Срочные события', 'Шұғыл оқиғалар')),
      for (final entry in balances.entries)
        if (entry.value.missing > 0)
          tile(
            Icons.warning_amber_outlined,
            optionName(feeds, entry.key),
            tr(
              'На зимовку не хватает ${shortNumber(entry.value.missing)} кг.',
              'Қыстауға ${shortNumber(entry.value.missing)} кг жетіспейді.',
            ),
            advancedWinter,
          ),
      for (final row in resources)
        if (resourceBalance(row) < amount(row['minimum']) ||
            ((row['expires'] as String? ?? '').isNotEmpty &&
                (row['expires'] as String).compareTo(today) < 0))
          tile(
            Icons.inventory_2_outlined,
            row['name'] as String,
            resourceBalance(row) < amount(row['minimum'])
                ? tr('Остаток ниже минимума', 'Қалдық ең аз деңгейден төмен')
                : tr('Срок годности истёк', 'Жарамдылық мерзімі өтті'),
            inventory,
          ),
      if (deficit > 0)
        tile(
          Icons.warning_amber,
          tr('Дефицит сена', 'Шөп жетіспеушілігі'),
          tr(
            'По плану не хватает ${deficit.ceil()} кг.',
            'Жоспарға ${deficit.ceil()} кг жетіспейді.',
          ),
          () => showSection(3),
        ),
      for (final job in due)
        tile(
          Icons.event_busy_outlined,
          job['Название']!,
          tr("Срок · ${job['date']}", "Мерзім · ${job['date']}"),
          () => showSection(1),
        ),
      FilledButton.icon(
        onPressed: saving ? null : addAlert,
        icon: const Icon(Icons.notification_important_outlined),
        label: Text(tr('Создать срочное уведомление', 'Шұғыл хабарлама жасау')),
      ),
      const SizedBox(height: 10),
      tile(
        Icons.thunderstorm_outlined,
        tr('Казгидромет', 'Қазгидромет'),
        tr(
          'Открыть официальные прогнозы и штормовые предупреждения',
          'Ресми болжамдар мен дауылды ескертулерді ашу',
        ),
        () => open('https://www.kazhydromet.kz/ru'),
      ),
      heading(tr('Журнал уведомлений', 'Хабарламалар журналы')),
      if (notices.isEmpty)
        Text(
          tr(
            'Локальных сообщений пока нет.',
            'Жергілікті хабарламалар әлі жоқ.',
          ),
        ),
      for (final (i, notice) in notices.indexed)
        Card(
          child: ListTile(
            title: Text(notice['Название']!),
            subtitle: Text(notice['date']!),
            onTap: () => postAlert(notice['Название']!),
            trailing: IconButton(
              tooltip: tr('Удалить уведомление', 'Хабарламаны жою'),
              onPressed: saving ? null : () => remove(notices, i),
              icon: const Icon(Icons.delete_outline),
            ),
          ),
        ),
    ];
  }

  Future<void> addAlert() async {
    final values = await form(tr('Срочное уведомление', 'Шұғыл хабарлама'), [
      'Название',
    ]);
    if (values == null || !mounted) return;
    final date = MaterialLocalizations.of(context)
        .formatShortDate(DateTime.now());
    if (await persist(() => notices.insert(0, {...values, 'date': date})) &&
        mounted) {
      await postAlert(values['Название']!);
    }
  }

  Future<void> postAlert(String text) async {
    try {
      final sent = await farmChannel.invokeMethod<bool>('alert', text);
      if (sent != true && mounted) {
        message(
          tr(
            'Разрешите уведомления Android и нажмите на запись, чтобы отправить её снова.',
            'Android хабарламаларына рұқсат беріп, қайта жіберу үшін жазбаны басыңыз.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        message(
          tr(
            'Системное уведомление недоступно.',
            'Жүйелік хабарлама қолжетімсіз.',
          ),
        );
      }
    }
  }
}
