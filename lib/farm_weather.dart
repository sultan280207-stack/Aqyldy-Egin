import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'farm_local.dart';
import 'farm_livestock.dart' show NeutralFarmPage;

Future<dynamic> weatherJson(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 7);
  try {
    return await (() async {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      return jsonDecode(await response.transform(utf8.decoder).join());
    })().timeout(const Duration(seconds: 12));
  } finally {
    client.close(force: true);
  }
}

const farmTowns = <(String, String, double, double)>[
  ('Астана', 'Астана', 51.17, 71.45),
  ('Алматы', 'Алматы', 43.24, 76.89),
  ('Шымкент', 'Шымкент', 42.32, 69.59),
  ('Кызылорда', 'Қызылорда', 44.85, 65.51),
  ('Туркестан', 'Түркістан', 43.30, 68.25),
  ('Тараз', 'Тараз', 42.90, 71.37),
  ('Павлодар', 'Павлодар', 52.28, 76.96),
  ('Караганда', 'Қарағанды', 49.80, 73.10),
  ('Костанай', 'Қостанай', 53.22, 63.63),
  ('Петропавловск', 'Петропавл', 54.88, 69.16),
  ('Кокшетау', 'Көкшетау', 53.28, 69.40),
  ('Усть-Каменогорск', 'Өскемен', 49.95, 82.62),
  ('Семей', 'Семей', 50.41, 80.23),
  ('Талдыкорган', 'Талдықорған', 45.02, 78.37),
  ('Актобе', 'Ақтөбе', 50.28, 57.21),
  ('Атырау', 'Атырау', 47.10, 51.92),
  ('Уральск', 'Орал', 51.23, 51.39),
  ('Актау', 'Ақтау', 43.65, 51.16),
  ('Жезказган', 'Жезқазған', 47.78, 67.71),
];

class FarmWeather extends ChangeNotifier {
  FarmWeather._();
  static final instance = FarmWeather._();
  RowData data = {}, place = {};
  Timer? _timer;
  bool loading = false, cached = true;
  bool? connected;
  int _generation = 0;
  Future<void> start() async {
    if (_timer != null) return;
    final generation = ++_generation;
    try {
      final raw = await farmNative.invokeMethod<String>('docRead', 'weather');
      if (generation != _generation) return;
      final cache = raw == null ? {} : jsonDecode(raw) as Map;
      data = RowData.from(cache['data'] as Map? ?? {});
      place = RowData.from(cache['place'] as Map? ?? {});
      cached = true;
    } on MissingPluginException {
      return;
    } catch (_) {}
    if (generation != _generation) return;
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
    await refresh(force: true);
  }

  void stop() {
    _generation++;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> choose(RowData row) async {
    if (loading) return;
    place = row;
    cached = true;
    await store();
    await refresh(force: true);
  }

  Future<void> store() async {
    try {
      await farmNative.invokeMethod<bool>('docWrite', [
        'weather',
        jsonEncode({'data': data, 'place': place}),
      ]);
    } catch (_) {}
  }

  Future<void> refresh({bool force = false}) async {
    if (loading) return;
    loading = true;
    final before = connected;
    try {
      try {
        connected = await farmNative.invokeMethod<bool>('network');
      } catch (_) {}
      if (connected == false) {
        cached = true;
        return;
      }
      if (place.isEmpty) return;
      final updated = DateTime.tryParse(data['updated']?.toString() ?? '');
      if (!force &&
          before == connected &&
          !cached &&
          updated != null &&
          DateTime.now().difference(updated).inMinutes < 15) {
        return;
      }
      notifyListeners();
      final payload = await weatherJson(
        Uri.https('api.open-meteo.com', '/v1/forecast', {
          'latitude': place['lat'].toString(),
          'longitude': place['lon'].toString(),
          'timezone': 'auto',
          'forecast_days': '7',
          'current': 'temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,wind_direction_10m,surface_pressure',
          'daily': 'temperature_2m_max,temperature_2m_min,precipitation_probability_max,precipitation_sum,wind_gusts_10m_max,weather_code,sunrise,sunset',
        }),
      ) as Map;
      if (payload['current'] is! Map || payload['daily'] is! Map) {
        throw const FormatException('Forecast');
      }
      data = {
        ...RowData.from(payload),
        'name': place['name'],
        'nameKk': place['nameKk'],
        'updated': DateTime.now().toIso8601String(),
      };
      cached = false;
      await store();
    } catch (_) {
      cached = true;
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}

class WeatherPage extends StatefulWidget {
  const WeatherPage({super.key});
  @override
  State<WeatherPage> createState() => _WeatherPageState();
}

class _WeatherPageState extends State<WeatherPage> {
  final service = FarmWeather.instance;
  bool finding = false;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: service,
    builder: (context, _) {
      final data = service.data,
          now = data['current'] as Map? ?? {},
          daily = data['daily'] as Map? ?? {};
      dynamic at(String key, [int i = 0]) {
        final val = daily[key];
        return val is List && i < val.length ? val[i] : null;
      }

      String day(String key, [int i = 0]) => at(key, i)?.toString() ?? '—';
      String time(String key) => day(key).split('T').last;
      final update = DateTime.tryParse(data['updated']?.toString() ?? '');
      final mat = MaterialLocalizations.of(context);
      final count = (daily['time'] as List? ?? []).length;
      final dry = [
        for (var i = 0; i + 1 < count; i++)
          if (List.generate(2, (j) => i + j).every(
            (d) =>
                (at('precipitation_probability_max', d) as num? ?? 100) < 30 &&
                (at('wind_gusts_10m_max', d) as num? ?? 100) < 40,
          ))
            day('time', i),
      ];
      final risks = <String>[
        for (var i = 0; i < count; i++) ...[
          if ((at('precipitation_probability_max', i) as num? ?? 0) >= 60)
            tr(
              "${day('time', i)} · Возможен дождь при заготовке.",
              "${day('time', i)} · Шөп жинау кезінде жауын ықтимал.",
            ),
          if ((at('temperature_2m_min', i) as num? ?? 99) <= 0)
            tr(
              "${day('time', i)} · Риск заморозка.",
              "${day('time', i)} · Үсік қаупі.",
            ),
          if ((at('wind_gusts_10m_max', i) as num? ?? 0) >= 55)
            tr(
              "${day('time', i)} · Сильные порывы.",
              "${day('time', i)} · Қатты жел.",
            ),
          if ([71, 73, 75, 77, 85, 86].contains(at('weather_code', i)) &&
              (at('wind_gusts_10m_max', i) as num? ?? 0) >= 45)
            tr(
              "${day('time', i)} · Возможны снег и метель. Сверьтесь с Казгидрометом.",
              "${day('time', i)} · Қар мен боран болуы мүмкін. Қазгидрометті тексеріңіз.",
            ),
        ],
        if (count >= 7 &&
            List.generate(
              count,
              (i) => i,
            ).every((i) => (at('precipitation_sum', i) as num? ?? 99) < 1) &&
            List.generate(count, (i) => i)
                    .where(
                      (i) => (at('temperature_2m_max', i) as num? ?? 0) >= 30,
                    )
                    .length >=
                3)
          tr(
            'Жаркая сухая неделя: контролируйте влажность почвы и водопой.',
            'Ыстық құрғақ апта: топырақ ылғалы мен суатты бақылаңыз.',
          ),
      ];
      final direction = now['wind_direction_10m'];
      final wind = direction is num
          ? tr(
              [
                'С',
                'СВ',
                'В',
                'ЮВ',
                'Ю',
                'ЮЗ',
                'З',
                'СЗ',
              ][(direction / 45).round() % 8],
              [
                'С',
                'СШ',
                'Ш',
                'ОШ',
                'О',
                'ОБ',
                'Б',
                'СБ',
              ][(direction / 45).round() % 8],
            )
          : '—';
      return NeutralFarmPage(
        title: tr('Погода', 'Ауа райы'),
        actions: [
          IconButton(
            tooltip: tr('Обновить', 'Жаңарту'),
            icon: const Icon(Icons.refresh),
            onPressed: service.loading
                ? null
                : () => service.refresh(force: true),
          ),
        ],
        children: [
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: finding || service.loading ? null : gps,
                icon: const Icon(Icons.my_location),
                label: const Text('GPS'),
              ),
              OutlinedButton.icon(
                onPressed: finding || service.loading ? null : choose,
                icon: const Icon(Icons.search),
                label: Text(
                  tr('Выбрать населённый пункт', 'Елді мекенді таңдау'),
                ),
              ),
            ],
          ),
          if (finding || service.loading) const LinearProgressIndicator(),
          if (data.isEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                service.place.isEmpty
                    ? tr(
                        'Выберите населённый пункт или определите его по GPS.',
                        'Елді мекенді таңдаңыз немесе GPS арқылы анықтаңыз.',
                      )
                    : tr(
                        'Прогноз пока не получен. Проверьте интернет.',
                        'Болжам әлі алынған жоқ. Интернетті тексеріңіз.',
                      ),
              ),
            ),
          if (data.isNotEmpty) ...[
            if (service.cached)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.cloud_off_outlined),
                  title: Text(
                    tr(
                      'Сохранённый прогноз может быть устаревшим.',
                      'Сақталған болжам ескіруі мүмкін.',
                    ),
                  ),
                  subtitle: service.place['name'] != data['name']
                      ? Text(
                          tr(
                            "Ожидаем прогноз для: ${service.place['name']}",
                            "Болжам күтілуде: ${service.place['name']}",
                          ),
                        )
                      : null,
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(
                        data['name'].toString(),
                        (data['nameKk'] ?? data['name']).toString(),
                      ),
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      "${now['temperature_2m'] ?? '—'} °C",
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    Text(
                      tr(
                        "Ощущается: ${now['apparent_temperature'] ?? '—'} °C · Влажность: ${now['relative_humidity_2m'] ?? '—'}%",
                        "Сезіледі: ${now['apparent_temperature'] ?? '—'} °C · Ылғал: ${now['relative_humidity_2m'] ?? '—'}%",
                      ),
                    ),
                    Text(
                      tr(
                        "Ветер: ${now['wind_speed_10m'] ?? '—'} км/ч · $wind · Давление: ${now['surface_pressure'] ?? '—'} гПа",
                        "Жел: ${now['wind_speed_10m'] ?? '—'} км/сағ · $wind · Қысым: ${now['surface_pressure'] ?? '—'} гПа",
                      ),
                    ),
                    Text(
                      tr(
                        "Восход: ${time('sunrise')} · Закат: ${time('sunset')} · Осадки: ${day('precipitation_probability_max')}%",
                        "Күн шығуы: ${time('sunrise')} · Батуы: ${time('sunset')} · Жауын: ${day('precipitation_probability_max')}%",
                      ),
                    ),
                    if (update != null)
                      Text(
                        '${tr('Обновлено: ', 'Жаңартылды: ')}${mat.formatShortDate(update)} ${mat.formatTimeOfDay(TimeOfDay.fromDateTime(update))}',
                      ),
                  ],
                ),
              ),
            ),
            Text(
              tr('Прогноз на 7 дней', '7 күндік болжам'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            for (var i = 0; i < count; i++)
              ListTile(
                leading: Icon(
                  (at('precipitation_probability_max', i) as num? ?? 0) >= 50
                      ? Icons.water_drop_outlined
                      : Icons.wb_sunny_outlined,
                ),
                title: Text(
                  "${day('time', i)} · ${day('temperature_2m_min', i)}…${day('temperature_2m_max', i)} °C",
                ),
                subtitle: Text(
                  tr(
                    "Осадки ${day('precipitation_probability_max', i)}% · Порывы ${day('wind_gusts_10m_max', i)} км/ч",
                    "Жауын ${day('precipitation_probability_max', i)}% · Екпін ${day('wind_gusts_10m_max', i)} км/сағ",
                  ),
                ),
              ),
            Text(
              tr('Для полевых работ', 'Дала жұмыстарына'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ListTile(
              leading: const Icon(Icons.agriculture_outlined),
              title: Text(
                dry.isEmpty
                    ? tr(
                        'Двух подряд сухих дней для просушки по прогнозу нет.',
                        'Болжамда кептіруге қатарынан екі құрғақ күн жоқ.',
                      )
                    : tr(
                        'Возможное окно укоса: с ${dry.first}. Проверьте влажность перед прессованием.',
                        'Ықтимал шөп шабу уақыты: ${dry.first} бастап. Престеу алдында ылғалды тексеріңіз.',
                      ),
              ),
            ),
            for (final r in risks)
              ListTile(
                leading: const Icon(Icons.warning_amber),
                title: Text(r),
              ),
            Text(
              tr(
                'На выпасе обеспечьте воду и укрытие. При жаре выбирайте прохладные часы.',
                'Жайылымда су мен ықтасын болсын. Аптапта салқын сағаттарды таңдаңыз.',
              ),
            ),
          ],
          const Divider(),
          Text(
            tr(
              'Прогноз Open-Meteo. Оценки ориентировочные.',
              'Open-Meteo болжамы. Бағалар бағдарлық.',
            ),
          ),
        ],
      );
    },
  );

  Future<void> choose() async {
    final location = await pickFarmPlace(context);
    if (location != null && mounted) await service.choose(location);
  }

  Future<void> gps() async {
    setState(() => finding = true);
    try {
      final point = await farmNative.invokeMapMethod<String, dynamic>(
        'gps',
        false,
      );
      if (point == null) throw StateError('gps');
      final lat = amount(point['lat']), lon = amount(point['lon']);
      double d((String, String, double, double) t) =>
          (lat - t.$3) * (lat - t.$3) + (lon - t.$4) * (lon - t.$4) * .46;
      final nearest = farmTowns.reduce((a, b) => d(a) < d(b) ? a : b);
      if (!mounted) return;
      final town = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(tr('Ближайший город из списка', 'Тізімдегі жақын қала')),
          content: Text(
            tr(
              'Запросить прогноз для ${nearest.$1}? В Open-Meteo уйдут только координаты города.',
              '${nearest.$2} үшін болжам сұрау керек пе? Open-Meteo қызметіне тек қала координаттары жіберіледі.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(tr('Выбрать другой', 'Басқасын таңдау')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(tr('Показать прогноз', 'Болжамды көрсету')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (town == true) await service.choose(_location(nearest));
      if (town == false) await choose();
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr(
            'Местоположение недоступно. Выберите город вручную.',
            'Орналасқан жер анықталмады. Қаланы қолмен таңдаңыз.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => finding = false);
    }
  }
}

RowData _location((String, String, double, double) t) => {
  'name': t.$1,
  'nameKk': t.$2,
  'lat': t.$3,
  'lon': t.$4,
};

Future<RowData?> pickFarmPlace(BuildContext context) =>
    showDialog<RowData>(context: context, builder: (_) => const _TownDialog());

class _TownDialog extends StatefulWidget {
  const _TownDialog();
  @override
  State<_TownDialog> createState() => _TownDialogState();
}

class _TownDialogState extends State<_TownDialog> {
  String query = '';
  List<RowData>? online;
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final items =
        online ??
        [
          for (final t in farmTowns)
            if ('${t.$1} ${t.$2}'.toLowerCase().contains(query.toLowerCase()))
              _location(t),
        ];
    return AlertDialog(
      title: Text(tr('Место в Казахстане', 'Қазақстандағы жер')),
      scrollable: true,
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              onChanged: (v) => setState(() {
                query = v.trim();
                online = null;
              }),
              onSubmitted: (_) => search(),
              decoration: InputDecoration(
                labelText: tr(
                  'Область, район или поселение',
                  'Облыс, аудан немесе елді мекен',
                ),
                suffixIcon: IconButton(
                  tooltip: tr('Искать онлайн', 'Онлайн іздеу'),
                  onPressed: busy ? null : search,
                  icon: const Icon(Icons.search),
                ),
              ),
            ),
            if (busy) const LinearProgressIndicator(),
            if (online != null)
              Text(
                tr(
                  'Open-Meteo · GeoNames · ${items.length}',
                  'Open-Meteo · GeoNames · ${items.length}',
                ),
              ),
            SizedBox(
              height: 210,
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (c, i) => ListTile(
                  title: Text(
                    tr(
                      items[i]['name'].toString(),
                      (items[i]['nameKk'] ?? items[i]['name']).toString(),
                    ),
                  ),
                  onTap: () => Navigator.pop(context, items[i]),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Закрыть', 'Жабу')),
        ),
      ],
    );
  }

  Future<void> search() async {
    if (query.length < 2 || busy) return;
    final requested = query;
    setState(() => busy = true);
    try {
      final data = await weatherJson(
        Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
          'name': requested,
          'language': FarmLocale.kazakh ? 'kk' : 'ru',
          'countryCode': 'KZ',
          'count': '20',
        }),
      ) as Map;
      if (!mounted || query != requested) return;
      setState(
        () => online = [
          for (final r
              in (data['results'] as List? ?? []).whereType<Map>().where(
                (r) => r['country_code'] == 'KZ',
              ))
            {
              'name': [
                r['name'],
                r['admin2'],
                r['admin1'],
              ].whereType<String>().toSet().join(', '),
              'lat': r['latitude'],
              'lon': r['longitude'],
            },
        ],
      );
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr('Онлайн-поиск недоступен.', 'Онлайн іздеу қолжетімсіз.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
