import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'farm_local.dart';
import 'farm_map_geometry.dart';
import 'farm_weather.dart' show farmTowns, pickFarmPlace;

const _objects = {
  'boundary': ('Границы хозяйства', 'Шаруашылық шекарасы', Icons.fence),
  'field': ('Земельный участок', 'Жер учаскесі', Icons.grid_on),
  'pasture': ('Пастбище', 'Жайылым', Icons.grass),
  'hayfield': ('Сенокос', 'Шабындық', Icons.landscape_outlined),
  'grazing': ('План выпаса', 'Жаю жоспары', Icons.route),
  'livestock': ('Местоположение скота', 'Малдың орналасқан жері', Icons.pets),
  'well': ('Колодец', 'Құдық', Icons.water_drop_outlined),
  'watering': ('Водопой', 'Суат', Icons.water),
  'farm': ('Ферма', 'Ферма', Icons.agriculture),
  'pen': ('Загон', 'Қаша', Icons.fence_outlined),
  'storage': ('Склад', 'Қойма', Icons.warehouse_outlined),
  'hay': ('Хранилище сена', 'Шөп сақтайтын орын', Icons.inventory_2_outlined),
};
const _areas = {'boundary', 'field', 'pasture', 'hayfield', 'grazing'};
const _soilLayers = {
  'soc': (
    'Органический углерод почвы, 0–5 см',
    'Топырақтағы органикалық көміртек, 0–5 см',
  ),
  'phh2o': (
    'Кислотность почвы (pH), 0–5 см',
    'Топырақ қышқылдығы (pH), 0–5 см',
  ),
};
const _sources = [
  (
    'Публичная кадастровая карта',
    'Ашық кадастрлық карта',
    'https://map.gov4c.kz/egkn/',
  ),
  ('Геопортал НИПД', 'КДҰИ геопорталы', 'https://map.gov.kz/'),
  (
    'Каталог геосервисов НИПД',
    'КДҰИ геосервис каталогы',
    'https://map.gov.kz/services/',
  ),
  (
    'ГИПРОЗЕМ · поиск по кадастровому номеру',
    'ГИПРОЗЕМ · кадастр нөмірімен іздеу',
    'https://portal.giprozem.kz/',
  ),
  (
    'Каталог открытых данных Казахстана',
    'Қазақстанның ашық деректер каталогы',
    'https://data.egov.kz/',
  ),
  (
    'Атлас подземных вод Satbayev University',
    'Satbayev University жерасты сулары атласы',
    'https://science.satbayev.university/en/atlas',
  ),
  (
    'SoilGrids · свойства почвы',
    'SoilGrids · топырақ қасиеттері',
    'https://docs.isric.org/globaldata/soilgrids/',
  ),
  (
    'NASA FIRMS · тепловые аномалии',
    'NASA FIRMS · жылу ауытқулары',
    'https://firms.modaps.eosdis.nasa.gov/map/',
  ),
  (
    'Copernicus · спутниковые данные',
    'Copernicus · жерсерік деректері',
    'https://browser.dataspace.copernicus.eu/',
  ),
  (
    'OpenStreetMap · места и объекты',
    'OpenStreetMap · жерлер мен нысандар',
    'https://www.openstreetmap.org/',
  ),
];

List<Offset> _coordinates(Object? data) => [
  for (final point in data as List)
    Offset((point[0] as num).toDouble(), (point[1] as num).toDouble()),
];

class FarmMapPage extends StatefulWidget {
  const FarmMapPage({super.key});

  @override
  State<FarmMapPage> createState() => _FarmMapPageState();
}

class _FarmMapPageState extends State<FarmMapPage> {
  final store = FarmRecords.instance;
  final boundary = rootBundle
      .loadString('assets/farm/kazakhstan-natural-earth.geojson')
      .then((raw) => _coordinates(jsonDecode(raw)['coordinates'][0]));
  Offset center = mapProject(const Offset(67, 48.6));
  Offset? location, gestureAnchor;
  double zoom = 1, gestureZoom = 1;
  bool satellite = false, borders = true, towns = true, personal = true;
  bool favorites = false, locating = false;
  String? soil;
  String? tool;
  RowData? editing;
  List<Offset> draft = [];

  String get title => tr('АгроКарта Казахстана', 'Қазақстанның агрокартасы');

  void openSource(String url) =>
      saveFarmAction(context, () => farmNative.invokeMethod<void>('open', url));

  void sources() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: .78,
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              tr(
                'Участки, подземные воды и другие данные доступны на сайтах поставщиков. Условия повторной публикации зависят от набора данных.',
                'Учаскелер, жерасты сулары және басқа деректер жеткізушілердің сайттарында бар. Қайта жариялау шарттары деректер жиынына байланысты.',
              ),
            ),
            for (final (ru, kk, url) in _sources)
              ListTile(
                title: Text(tr(ru, kk)),
                trailing: const Icon(Icons.open_in_new),
                onTap: () => openSource(url),
              ),
          ],
        ),
      ),
    ),
  );

  Future<void> gps() async {
    setState(() => locating = true);
    try {
      final fix = await farmNative.invokeMapMethod<String, dynamic>(
        'gps',
        true,
      );
      if (fix == null) throw StateError('gps');
      if (!mounted) return;
      setState(() {
        location = Offset(
          (fix['lon'] as num).toDouble(),
          (fix['lat'] as num).toDouble(),
        );
        center = mapProject(location!);
        zoom = 350;
      });
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr(
            'Местоположение недоступно. Проверьте разрешение и настройки геолокации.',
            'Орналасқан жер анықталмады. Рұқсат пен геолокация параметрлерін тексеріңіз.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => locating = false);
    }
  }

  Future<void> search() async {
    final selected = await pickFarmPlace(context);
    if (mounted && selected != null) {
      setState(() {
        center = mapProject(
          Offset(
            (selected['lon'] as num).toDouble(),
            (selected['lat'] as num).toDouble(),
          ),
        );
        zoom = 12;
        towns = true;
      });
    }
  }

  void layers() => showModalBottomSheet<void>(
    context: context,
    builder: (_) => StatefulBuilder(
      builder: (context, refresh) {
        void change(VoidCallback edit) {
          setState(edit);
          refresh(() {});
        }

        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              SwitchListTile(
                title: Text(
                  tr(
                    'Спутник · NASA Blue Marble',
                    'Жерсерік · NASA Blue Marble',
                  ),
                ),
                value: satellite,
                onChanged: (value) => change(() => satellite = value),
              ),
              SwitchListTile(
                title: Text(
                  tr(
                    'Граница страны · Natural Earth',
                    'Ел шекарасы · Natural Earth',
                  ),
                ),
                value: borders,
                onChanged: (value) => change(() => borders = value),
              ),
              SwitchListTile(
                title: Text(tr('Крупные города', 'Ірі қалалар')),
                value: towns,
                onChanged: (value) => change(() => towns = value),
              ),
              SwitchListTile(
                title: Text(
                  tr('Мои объекты · фиолетовые', 'Менің нысандарым · күлгін'),
                ),
                value: personal,
                onChanged: (value) => change(() => personal = value),
              ),
              for (final entry in _soilLayers.entries)
                SwitchListTile(
                  title: Text(tr(entry.value.$1, entry.value.$2)),
                  subtitle: const Text('ISRIC SoilGrids · CC BY 4.0'),
                  value: soil == entry.key,
                  onChanged: (value) =>
                      change(() => soil = value ? entry.key : null),
                ),
              if (soil case final layer?)
                ListTile(
                  leading: const Icon(Icons.legend_toggle),
                  title: Text(
                    tr(
                      'Легенда выбранной почвенной карты',
                      'Таңдалған топырақ картасының шартты белгілері',
                    ),
                  ),
                  onTap: () => openSource(_soilUrl(layer, legend: true)),
                ),
              ListTile(
                title: Text(
                  tr(
                    'Официальные и тематические источники',
                    'Ресми және тақырыптық дереккөздер',
                  ),
                ),
                trailing: const Icon(Icons.open_in_new),
                onTap: () {
                  Navigator.pop(context);
                  sources();
                },
              ),
            ],
          ),
        );
      },
    ),
  );

  void start(String mode, [RowData? row]) => setState(() {
    editing = row;
    tool = mode;
    draft = [];
    if (_objects.containsKey(mode)) {
      personal = true;
      favorites = false;
    }
  });

  void stop() => setState(() {
    editing = null;
    tool = null;
    draft = [];
  });

  void chooseTool() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: .8,
      child: SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(tr('Измерить расстояние', 'Қашықтықты өлшеу')),
              leading: const Icon(Icons.straighten),
              onTap: () {
                Navigator.pop(context);
                start('distance');
              },
            ),
            ListTile(
              title: Text(tr('Измерить площадь', 'Ауданды өлшеу')),
              leading: const Icon(Icons.square_foot),
              onTap: () {
                Navigator.pop(context);
                start('area');
              },
            ),
            for (final entry in _objects.entries)
              ListTile(
                title: Text(tr(entry.value.$1, entry.value.$2)),
                leading: Icon(entry.value.$3),
                onTap: () {
                  Navigator.pop(context);
                  start(entry.key);
                },
              ),
          ],
        ),
      ),
    ),
  );

  Future<void> edit(String kind, List<Offset> points, [RowData? old]) async {
    final result = await showDialog<RowData>(
      context: context,
      builder: (_) => _MapObjectEditor(kind: kind, old: old),
    );
    if (!mounted || result == null) return;
    await saveFarmAction(context, () async {
      await store.update('map_objects', old?['id'] as String? ?? store.id(), {
        ...?old,
        ...result,
        'kind': kind,
        'updated': todayIso(),
        'points': [
          for (final p in points) [p.dx, p.dy],
        ],
      });
      if (mounted && tool != null) stop();
    });
  }

  Future<void> delete(RowData row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Удалить отметку?', 'Белгіні жою керек пе?')),
        content: Text(row['name'] as String),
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
    if (!mounted || confirmed != true) return;
    await saveFarmAction(
      context,
      () => store.update('map_objects', row['id'] as String, null),
    );
  }

  void details(RowData row) {
    final kind = row['kind'] as String;
    final label = _objects[kind]!;
    final points = _coordinates(row['points']);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              row['name'] as String,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(
              '${tr('Отметка хозяйства', 'Шаруашылық белгісі')} · ${tr(label.$1, label.$2)}',
            ),
            Text('${tr('Обновлено', 'Жаңартылды')} ${row['updated']}'),
            if (_areas.contains(kind))
              Text('${shortNumber(mapHectares(points))} ${tr('га', 'га')}'),
            if (points.length == 1)
              Text(
                '${points.first.dy.toStringAsFixed(6)}, ${points.first.dx.toStringAsFixed(6)}',
              ),
            if (row['notes'] case final String notes when notes.isNotEmpty)
              Text(notes),
            if (row['photo'] case final String path)
              LocalFarmPhoto(path: path, height: 150),
            Wrap(
              children: [
                IconButton(
                  tooltip: tr('Избранное', 'Таңдаулы'),
                  icon: Icon(
                    row['favorite'] == true ? Icons.star : Icons.star_border,
                  ),
                  onPressed: () {
                    Navigator.pop(context);
                    saveFarmAction(
                      this.context,
                      () => store.update('map_objects', row['id'] as String, {
                        ...row,
                        'favorite': row['favorite'] != true,
                      }),
                    );
                  },
                ),
                IconButton(
                  tooltip: tr('Изменить описание', 'Сипаттаманы өзгерту'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () {
                    Navigator.pop(context);
                    edit(kind, points, row);
                  },
                ),
                IconButton(
                  tooltip: tr('Перерисовать на карте', 'Картада қайта сызу'),
                  icon: const Icon(Icons.edit_location_alt_outlined),
                  onPressed: () {
                    Navigator.pop(context);
                    start(kind, row);
                  },
                ),
                IconButton(
                  tooltip: tr('Удалить', 'Жою'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    Navigator.pop(context);
                    delete(row);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void tap(Offset position, Offset origin, double scale, List<RowData> rows) {
    final point = mapUnproject((position - origin) / scale);
    if (tool != null) {
      if (point.dx.abs() > 180 || point.dy.abs() > 85.05) return;
      setState(
        () => draft = _objects.containsKey(tool) && !_areas.contains(tool)
            ? [point]
            : [...draft, point],
      );
      return;
    }
    for (final row in rows) {
      final screen = _coordinates(row['points'])
          .map((p) => origin + mapProject(p) * scale)
          .toList();
      final path = Path()..addPolygon(screen, true);
      if (screen.any((p) => (p - position).distance <= 20) ||
          path.contains(position)) {
        details(row);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, FarmLocale.settings]),
    builder: (context, _) {
      final rows = personal
          ? store
                .rows('map_objects')
                .where(
                  (r) =>
                      (!favorites || r['favorite'] == true) &&
                      r['id'] != editing?['id'],
                )
                .toList()
          : <RowData>[];
      final area = tool == 'area' || _areas.contains(tool);
      final ready = area
          ? mapSimplePolygon(draft)
          : draft.length >= (tool == 'distance' ? 2 : 1);
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            IconButton(
              tooltip: tr('Поиск по карте', 'Картадан іздеу'),
              onPressed: search,
              icon: const Icon(Icons.search),
            ),
            IconButton(
              tooltip: tr('Слои и легенда', 'Қабаттар мен шартты белгілер'),
              onPressed: layers,
              icon: const Icon(Icons.layers_outlined),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, limits) {
                    final size = limits.biggest;
                    final midpoint = size.center(Offset.zero);
                    final base = math.min(size.width * 7.6, size.height * 12);
                    final scale = base * zoom;
                    final origin = midpoint - center * scale;
                    Offset screen(Offset point) =>
                        origin + mapProject(point) * scale;
                    final mapLocation = location;
                    return GestureDetector(
                      key: const ValueKey('farm-map-viewport'),
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (event) =>
                          tap(event.localPosition, origin, scale, rows),
                      onScaleStart: (event) {
                        gestureZoom = zoom;
                        gestureAnchor =
                            (event.localFocalPoint - origin) / scale;
                      },
                      onScaleUpdate: (event) => setState(() {
                        zoom = (gestureZoom * event.scale).clamp(.65, 12000);
                        final focus =
                            gestureAnchor! -
                            (event.localFocalPoint - midpoint) / (base * zoom);
                        center = Offset(
                          focus.dx.clamp(0, 1),
                          focus.dy.clamp(0, 1),
                        );
                      }),
                      child: ClipRect(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            const ColoredBox(color: Color(0xffdce9e1)),
                            if (satellite) ..._tiles(size, origin, scale),
                            if (soil case final layer?)
                              _soilOverlay(layer, origin, scale),
                            IgnorePointer(
                              child: FutureBuilder<List<Offset>>(
                                future: boundary,
                                builder: (context, snapshot) => CustomPaint(
                                  painter: _MapPainter(
                                    border: borders
                                        ? (snapshot.data ?? [])
                                              .map(screen)
                                              .toList()
                                        : [],
                                    plots: [
                                      for (final row in rows)
                                        _coordinates(row['points'])
                                            .map(screen)
                                            .toList(),
                                    ],
                                    draft: draft.map(screen).toList(),
                                    closed: area,
                                    raster: satellite || soil != null,
                                  ),
                                ),
                              ),
                            ),
                            if (towns)
                              for (final (ru, kk, lat, lon) in farmTowns)
                                if (size.contains(screen(Offset(lon, lat))))
                                  Positioned(
                                    left: screen(Offset(lon, lat)).dx,
                                    top: screen(Offset(lon, lat)).dy,
                                    child: IgnorePointer(
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: .82,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            3,
                                          ),
                                        ),
                                        child: Text(
                                          '• ${tr(ru, kk)}',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            color: Color(0xff173a21),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                            if (mapLocation != null &&
                                size.contains(screen(mapLocation)))
                              Positioned(
                                left: screen(mapLocation).dx - 8,
                                top: screen(mapLocation).dy - 8,
                                child: const IgnorePointer(
                                  child: Icon(
                                    Icons.my_location,
                                    color: Colors.blue,
                                    size: 16,
                                  ),
                                ),
                              ),
                            Positioned(
                              bottom: 8,
                              left: 8,
                              child: IgnorePointer(
                                child: Material(
                                  color: Theme.of(context).colorScheme.surface,
                                  child: Padding(
                                    padding: const EdgeInsets.all(4),
                                    child: Text(
                                      'Natural Earth 1:110m${satellite ? ' · NASA GIBS' : ''}'
                                      '${soil != null ? '\nISRIC SoilGrids · CC BY 4.0' : ''}\n'
                                      '≈ ${shortNumber(mapDistance([mapUnproject(center), mapUnproject(center + Offset(70 / scale, 0))]) / 1000)} ${tr('км', 'км')}',
                                      style: const TextStyle(fontSize: 10),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              right: 8,
                              bottom: 8,
                              child: Column(
                                children: [
                                  IconButton.filledTonal(
                                    tooltip: tr(
                                      'Моё местоположение',
                                      'Менің орналасқан жерім',
                                    ),
                                    onPressed: locating ? null : gps,
                                    icon: const Icon(Icons.my_location),
                                  ),
                                  IconButton.filledTonal(
                                    tooltip: tr('Увеличить', 'Үлкейту'),
                                    onPressed: () => setState(
                                      () => zoom = (zoom * 2).clamp(.65, 12000),
                                    ),
                                    icon: const Icon(Icons.add),
                                  ),
                                  IconButton.filledTonal(
                                    tooltip: tr('Уменьшить', 'Кішірейту'),
                                    onPressed: () => setState(
                                      () => zoom = (zoom / 2).clamp(.65, 12000),
                                    ),
                                    icon: const Icon(Icons.remove),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: tool == null
                    ? Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        children: [
                          TextButton.icon(
                            onPressed: chooseTool,
                            icon: const Icon(Icons.add_location_alt_outlined),
                            label: Text(
                              tr(
                                'Моё хозяйство на карте',
                                'Картадағы шаруашылығым',
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: tr('Избранное', 'Таңдаулы'),
                            onPressed: () => setState(() {
                              favorites = !favorites;
                              personal = true;
                            }),
                            icon: Icon(
                              favorites ? Icons.star : Icons.star_outline,
                            ),
                          ),
                          IconButton(
                            tooltip: tr('Список отметок', 'Белгілер тізімі'),
                            onPressed: () => listObjects(rows),
                            icon: const Icon(Icons.list),
                          ),
                        ],
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            draft.isEmpty
                                ? tr(
                                    'Нажмите на карту, чтобы добавить точку',
                                    'Нүкте қосу үшін картаны басыңыз',
                                  )
                                : area
                                ? '${shortNumber(mapHectares(draft))} га · ${draft.length}'
                                : tool == 'distance'
                                ? '${shortNumber(mapDistance(draft) / 1000)} км'
                                : '${draft.first.dy.toStringAsFixed(6)}, ${draft.first.dx.toStringAsFixed(6)}',
                          ),
                          if (area && draft.length >= 3 && !ready)
                            Text(
                              tr(
                                'Проверьте порядок точек и пересечения границ',
                                'Нүктелер ретін және шекара қиылыстарын тексеріңіз',
                              ),
                            ),
                          Wrap(
                            children: [
                              IconButton(
                                tooltip: tr('Отмена', 'Бас тарту'),
                                onPressed: stop,
                                icon: const Icon(Icons.close),
                              ),
                              IconButton(
                                tooltip: tr(
                                  'Убрать последнюю точку',
                                  'Соңғы нүктені өшіру',
                                ),
                                onPressed: draft.isEmpty
                                    ? null
                                    : () => setState(
                                        () => draft = draft.sublist(
                                          0,
                                          draft.length - 1,
                                        ),
                                      ),
                                icon: const Icon(Icons.undo),
                              ),
                              if (_objects.containsKey(tool))
                                FilledButton(
                                  onPressed: ready
                                      ? () => edit(tool!, draft, editing)
                                      : null,
                                  child: Text(tr('Далее', 'Келесі')),
                                ),
                            ],
                          ),
                        ],
                      ),
              ),
            ],
          ),
        ),
      );
    },
  );

  void listObjects(List<RowData> rows) => showModalBottomSheet<void>(
    context: context,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          if (rows.isEmpty)
            ListTile(title: Text(tr('Отметок нет', 'Белгілер жоқ'))),
          for (final row in rows)
            ListTile(
              title: Text(row['name'] as String),
              leading: Icon(_objects[row['kind']]!.$3),
              onTap: () {
                Navigator.pop(context);
                final point = _coordinates(row['points']).first;
                setState(() => center = mapProject(point));
                details(row);
              },
            ),
        ],
      ),
    ),
  );
}

List<Widget> _tiles(Size size, Offset origin, double scale) {
  final z = (math.log(scale / 256) / math.ln2).floor().clamp(0, 8);
  final count = 1 << z;
  final side = scale / count;
  final left = math.max(0, (-origin.dx / side).floor());
  final top = math.max(0, (-origin.dy / side).floor());
  final right = math.min(count - 1, ((size.width - origin.dx) / side).floor());
  final bottom = math.min(
    count - 1,
    ((size.height - origin.dy) / side).floor(),
  );
  return [
    for (var y = top; y <= bottom; y++)
      for (var x = left; x <= right; x++)
        Positioned(
          key: ValueKey((z, x, y)),
          left: origin.dx + x * side,
          top: origin.dy + y * side,
          width: side + .5,
          height: side + .5,
          child: IgnorePointer(
            child: Image.network(
              'https://gibs.earthdata.nasa.gov/wmts/epsg3857/best/BlueMarble_NextGeneration/default/GoogleMapsCompatible_Level8/$z/$y/$x.jpeg',
              fit: BoxFit.fill,
              filterQuality: FilterQuality.low,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
  ];
}

final _soilTopLeft = mapProject(const Offset(44, 57));
final _soilBottomRight = mapProject(const Offset(90, 39));

String _soilUrl(String layer, {bool legend = false}) {
  const world = 40075016.68557849;
  final name = '${layer}_0-5cm_mean';
  final extent = [
    (_soilTopLeft.dx - .5) * world,
    (.5 - _soilBottomRight.dy) * world,
    (_soilBottomRight.dx - .5) * world,
    (.5 - _soilTopLeft.dy) * world,
  ];
  return Uri.https('maps.isric.org', '/mapserv/$layer', {
    'SERVICE': 'WMS',
    'VERSION': '1.3.0',
    'FORMAT': 'image/png',
    if (legend) ...{
      'REQUEST': 'GetLegendGraphic',
      'LAYER': name,
    } else ...{
      'REQUEST': 'GetMap',
      'LAYERS': name,
      'CRS': 'EPSG:3857',
      'STYLES': '',
      'BBOX': extent.join(','),
      'WIDTH': '1024',
      'HEIGHT': '620',
      'TRANSPARENT': 'TRUE',
    },
  }).toString();
}

Widget _soilOverlay(String layer, Offset origin, double scale) {
  final topLeft = origin + _soilTopLeft * scale;
  final size = (_soilBottomRight - _soilTopLeft) * scale;
  return Positioned(
    left: topLeft.dx,
    top: topLeft.dy,
    width: size.dx,
    height: size.dy,
    child: IgnorePointer(
      child: Opacity(
        opacity: .76,
        child: Image.network(
          _soilUrl(layer),
          fit: BoxFit.fill,
          errorBuilder: (_, _, _) => const SizedBox.shrink(),
        ),
      ),
    ),
  );
}

class _MapPainter extends CustomPainter {
  const _MapPainter({
    required this.border,
    required this.plots,
    required this.draft,
    required this.closed,
    required this.raster,
  });
  final List<Offset> border, draft;
  final List<List<Offset>> plots;
  final bool closed, raster;

  @override
  void paint(Canvas canvas, Size size) {
    void shape(
      List<Offset> points,
      Color color,
      bool closed, {
      bool fill = true,
      bool vertices = true,
    }) {
      if (points.isEmpty) return;
      final path = Path()..addPolygon(points, closed);
      if (closed && fill) {
        canvas.drawPath(path, Paint()..color = color.withValues(alpha: .20));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      if (vertices) {
        for (final position in points) {
          canvas.drawCircle(
            position,
            points.length == 1 ? 7 : 3.5,
            Paint()..color = color,
          );
        }
      }
    }

    shape(
      border,
      raster ? Colors.white : const Color(0xff367244),
      true,
      fill: !raster,
      vertices: false,
    );
    for (final plot in plots) {
      shape(plot, const Color(0xff6928a0), plot.length >= 3);
    }
    shape(draft, const Color(0xffb7530a), closed && draft.length >= 3);
  }

  @override
  bool shouldRepaint(_MapPainter oldDelegate) => true;
}

class _MapObjectEditor extends StatefulWidget {
  const _MapObjectEditor({required this.kind, this.old});
  final String kind;
  final RowData? old;
  @override
  State<_MapObjectEditor> createState() => _MapObjectEditorState();
}

class _MapObjectEditorState extends State<_MapObjectEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.old?['name'] as String?);
  late final notes = TextEditingController(
    text: widget.old?['notes'] as String?,
  );
  late String? photo = widget.old?['photo'] as String?;
  bool picking = false;

  @override
  void dispose() {
    name.dispose();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = _objects[widget.kind]!;
    return AlertDialog(
      title: Text(tr(label.$1, label.$2)),
      content: SingleChildScrollView(
        child: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: name,
                maxLength: 100,
                decoration: InputDecoration(labelText: tr('Название', 'Атауы')),
                validator: (value) => value!.trim().isEmpty
                    ? tr('Введите название', 'Атауын енгізіңіз')
                    : null,
              ),
              TextField(
                controller: notes,
                maxLines: 3,
                maxLength: 2000,
                decoration: InputDecoration(
                  labelText: tr('Заметки', 'Жазбалар'),
                ),
              ),
              if (photo != null) LocalFarmPhoto(path: photo!, height: 96),
              TextButton.icon(
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(tr('Фото', 'Сурет')),
                onPressed: picking
                    ? null
                    : () async {
                        setState(() => picking = true);
                        final chosen = await farmPhotoMenu(context);
                        if (mounted) {
                          setState(() {
                            photo = chosen ?? photo;
                            picking = false;
                          });
                        }
                      },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('Отмена', 'Бас тарту')),
        ),
        FilledButton(
          onPressed: picking
              ? null
              : () {
                  if (form.currentState!.validate()) {
                    Navigator.pop(context, <String, dynamic>{
                      'name': name.text.trim(),
                      'notes': notes.text.trim(),
                      'photo': photo,
                    });
                  }
                },
          child: Text(tr('Сохранить', 'Сақтау')),
        ),
      ],
    );
  }
}
