import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'farm_livestock.dart';
import 'farm_local.dart';
import 'farm_notes.dart';

const workFields = {
  'name': ('Поле или участок', 'Танап немесе учаске'),
  'width': ('Ширина косилки, м', 'Шапқыш ені, м'),
  'fuelRate': ('Расход дизеля, л/ч', 'Дизель шығыны, л/сағ'),
  'price': ('Тариф работы, ₸/ч', 'Жұмыс тарифі, ₸/сағ'),
};
double trackMeters(List points) {
  var distance = 0.0;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1] as Map, b = points[i] as Map;
    if (b['segment'] != a['segment']) continue;
    final phi1 = amount(a['lat']) * math.pi / 180;
    final phi2 = amount(b['lat']) * math.pi / 180;
    final dl = (amount(b['lon']) - amount(a['lon'])) * math.pi / 180;
    final h =
        math.pow(math.sin((phi2 - phi1) / 2), 2) +
        math.cos(phi1) * math.cos(phi2) * math.pow(math.sin(dl / 2), 2);
    distance += 12742000 * math.asin(math.sqrt(h.clamp(0, 1)));
  }
  return distance;
}

class TractorPage extends StatefulWidget {
  const TractorPage({super.key, required this.reminder});
  final NewFarmReminder reminder;
  @override
  State<TractorPage> createState() => _TractorPageState();
}

class _TractorPageState extends State<TractorPage> with WidgetsBindingObserver {
  final store = FarmRecords.instance;
  RowData? work;
  Timer? clock;
  bool sampling = false, busy = false, takeFix = true;
  String? status;
  bool get active => work?['running'] == true;
  int get seconds {
    final elapsed = (work?['elapsed'] as int? ?? 0);
    final start = DateTime.tryParse(work?['since']?.toString() ?? '');
    return elapsed +
        (active && start != null
            ? math.max(0, DateTime.now().difference(start).inSeconds)
            : 0);
  }

  List get points => work?['points'] as List? ?? [];
  int segment = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final previous = store.settings('tractor_active');
    if (previous.isNotEmpty) {
      final next = (previous['points'] as List? ?? []);
      segment = next.isEmpty ? 0 : (next.last['segment'] as int? ?? 0) + 1;
      work = {
        ...previous,
        'running': false,
        'elapsed': previous['lastElapsed'] ?? previous['elapsed'] ?? 0,
      };
    }
    clock = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !active) return;
      setState(() {});
      if (takeFix) _sample();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    clock?.cancel();
    if (active) unawaited(_closeTracking());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (active) unawaited(_closeTracking());
    }
  }

  Future<void> _closeTracking() async {
    final paused = {
      ...?work,
      'running': false,
      'elapsed': seconds,
      'lastElapsed': seconds,
    };
    segment++;
    work = paused;
    try {
      await store.replace('tractor_active', paused);
    } catch (_) {}
  }

  Future<void> _sample() async {
    if (sampling || !active) return;
    sampling = true;
    final currentSegment = segment;
    final current = work?['id'];
    try {
      final point = await farmNative.invokeMapMethod<String, dynamic>(
        'gps',
        true,
      );
      if (!mounted ||
          !active ||
          work?['id'] != current ||
          segment != currentSegment ||
          point == null) {
        return;
      }
      if (amount(point['accuracy']) > 25) {
        setState(() => status = tr('Слабый сигнал GPS', 'GPS сигналы әлсіз'));
        return;
      }
      final candidate = {
        ...point,
        'segment': segment,
        'time': DateTime.now().toIso8601String(),
      };
      final last = points.isEmpty ? null : points.last as Map;
      if (last != null && last['segment'] == segment) {
        final delta = trackMeters([last, candidate]);
        if (delta < 4 || delta > 250) {
          if (delta > 250) segment++;
          return;
        }
      }
      setState(() {
        status = null;
        work = {
          ...work!,
          'points': [...points, candidate],
          'lastElapsed': seconds,
        };
      });
      await store.replace('tractor_active', work!);
    } catch (error) {
      if (mounted && active) {
        if (error.toString().contains('permission')) takeFix = false;
        setState(
          () => status = takeFix
              ? tr(
                  'Ожидаем координаты GPS. Время работы учитывается.',
                  'GPS координаттарын күтеміз. Жұмыс уақыты есептелуде.',
                )
              : tr(
                  'Для маршрута разрешите точное местоположение. Время работы учитывается.',
                  'Бағыт үшін дәл орынды рұқсат етіңіз. Жұмыс уақыты есептелуде.',
                ),
        );
      }
    } finally {
      sampling = false;
    }
  }

  Future<void> _begin() async {
    final row = await farmEditor(
      context,
      title: tr('Новая работа', 'Жаңа жұмыс'),
      fields: workFields,
      requiredKeys: {'name', 'width'},
      numericKeys: {'width', 'fuelRate', 'price'},
    );
    if (row == null || !mounted) return;
    if (amount(row['width']) <= 0) {
      farmMessage(
        context,
        tr('Укажите ширину больше нуля.', 'Нөлден үлкен енді енгізіңіз.'),
      );
      return;
    }
    final next = {
      ...row,
      'id': store.id(),
      'elapsed': 0,
      'points': <RowData>[],
      'running': true,
      'since': DateTime.now().toIso8601String(),
    };
    await saveFarmAction(context, () async {
      await store.replace('tractor_active', next);
      if (!mounted) return;
      setState(() {
        work = next;
        takeFix = true;
        segment = 0;
      });
      await _sample();
    });
  }

  Future<void> _toggle() async {
    if (busy || work == null) return;
    if (active) {
      await _closeTracking();
      if (mounted) setState(() {});
    } else {
      final next = {
        ...work!,
        'running': true,
        'since': DateTime.now().toIso8601String(),
      };
      await saveFarmAction(context, () async {
        await store.replace('tractor_active', next);
        if (!mounted) return;
        setState(() {
          work = next;
          takeFix = true;
          status = null;
        });
        await _sample();
      });
    }
  }

  Future<void> _finish() async {
    if (busy || work == null) return;
    if (active) await _closeTracking();
    if (!mounted) return;
    setState(() {});
    final row = await farmEditor(
      context,
      title: tr('Завершение работы', 'Жұмысты аяқтау'),
      fields: const {
        'bales': ('Сделано рулонов', 'Дайын орамдар'),
        'baleWeight': ('Средний вес рулона, кг', 'Орамның орташа салмағы, кг'),
        'location': ('Место хранения', 'Сақтау орны'),
        'actualFuel': (
          'Фактический расход дизеля, л',
          'Нақты дизель шығыны, л',
        ),
      },
      numericKeys: {'bales', 'baleWeight', 'actualFuel'},
    );
    if (row == null || !mounted) return;
    final b = amount(row['bales']);
    final w = amount(row['baleWeight']);
    if (b.roundToDouble() != b ||
        (b > 0 && (w <= 0 || (row['location'] as String).isEmpty))) {
      farmMessage(
        context,
        tr(
          'Укажите целое число рулонов, их вес и место хранения.',
          'Орам санын бүтін көрсетіп, салмағы мен сақтау орнын енгізіңіз.',
        ),
      );
      return;
    }
    final archive = {
      ...work!,
      ...row,
      'date': todayIso(),
      'elapsed': seconds,
      'meters': trackMeters(points),
      'bales': b,
      'baleWeight': w,
    };
    setState(() => busy = true);
    await saveFarmAction(context, () async {
      await store.finishTractor(archive);
      if (mounted) {
        setState(() => work = null);
        farmMessage(
          context,
          b > 0
              ? tr(
                  'Работа сохранена, рулоны на складе.',
                  'Жұмыс сақталды, орамдар қоймаға қосылды.',
                )
              : tr('Работа сохранена.', 'Жұмыс сақталды.'),
        );
      }
    });
    if (mounted) setState(() => busy = false);
  }

  Future<void> _markStorage() async {
    if (sampling || busy || work == null) return;
    setState(() {
      busy = true;
      sampling = true;
    });
    try {
      final point = await farmNative.invokeMapMethod<String, dynamic>(
        'gps',
        true,
      );
      if (!mounted || work == null) return;
      if (point == null || amount(point['accuracy']) > 50) {
        throw StateError('GPS');
      }
      final marked = {
        ...work!,
        'storagePoint': {'lat': point['lat'], 'lon': point['lon']},
      };
      await store.replace('tractor_active', marked);
      if (mounted) setState(() => work = marked);
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr(
            'Не удалось отметить склад. Проверьте точность GPS.',
            'Сақтау орнын белгілеу мүмкін болмады. GPS дәлдігін тексеріңіз.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          sampling = false;
        });
      }
    }
  }

  Future<void> _service() async {
    final row = await farmEditor(
      context,
      title: tr('Обслуживание техники', 'Техникаға қызмет көрсету'),
      fields: const {
        'name': (
          'Трактор или навесное оборудование',
          'Трактор немесе аспалы жабдық',
        ),
        'notes': ('Работа: масло, фильтр, ремонт', 'Жұмыс: май, сүзгі, жөндеу'),
        'next': ('Следующее обслуживание', 'Келесі қызмет көрсету'),
      },
      requiredKeys: {'name', 'notes'},
      dateKeys: {'next'},
    );
    if (row == null || !mounted) return;
    await saveFarmAction(context, () async {
      await store.update('maintenance', store.id(), {
        ...row,
        'date': todayIso(),
      });
      final next = DateTime.tryParse(row['next'] as String);
      if (next != null && !next.isBefore(DateUtils.dateOnly(DateTime.now()))) {
        await widget.reminder(
          tr(
            "Обслуживание: ${row['notes']}",
            "Қызмет көрсету: ${row['notes']}",
          ),
          row['name'] as String,
          next,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final meters = trackMeters(points);
      final local = work;
      return NeutralFarmPage(
        title: tr('Режим тракториста', 'Тракторшы режимі'),
        children: [
          if (local == null)
            FilledButton.icon(
              onPressed: _begin,
              icon: const Icon(Icons.play_arrow),
              label: Text(tr('Начать работу', 'Жұмысты бастау')),
            )
          else ...[
            Card(
              child: ListTile(
                title: Text(local['name'] as String),
                subtitle: Text(
                  tr(
                    'Время: ${Duration(seconds: seconds).toString().split('.').first} · Путь: ${shortNumber(meters / 1000)} км\n'
                        'Площадь проходов: ${shortNumber(meters * amount(local['width']) / 10000)} га · Дизель: ${shortNumber(seconds * amount(local['fuelRate']) / 3600)} л',
                    'Уақыт: ${Duration(seconds: seconds).toString().split('.').first} · Жол: ${shortNumber(meters / 1000)} км\n'
                        'Өту ауданы: ${shortNumber(meters * amount(local['width']) / 10000)} га · Дизель: ${shortNumber(seconds * amount(local['fuelRate']) / 3600)} л',
                  ),
                ),
              ),
            ),
            if (status != null) Text(status!),
            if (points.isNotEmpty) _route(context, points),
            if (local['storagePoint'] case final Map point)
              ListTile(
                leading: const Icon(Icons.place_outlined),
                title: Text(
                  tr('Место хранения рулонов', 'Орамдарды сақтау орны'),
                ),
                subtitle: Text("${point['lat']}, ${point['lon']}"),
              ),
            Wrap(
              spacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: busy ? null : _toggle,
                  icon: Icon(active ? Icons.pause : Icons.play_arrow),
                  label: Text(
                    active
                        ? tr('Пауза', 'Үзіліс')
                        : tr('Продолжить', 'Жалғастыру'),
                  ),
                ),
                FilledButton.icon(
                  onPressed: busy ? null : _finish,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: Text(tr('Завершить', 'Аяқтау')),
                ),
                OutlinedButton.icon(
                  onPressed: busy ? null : _markStorage,
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: Text(
                    tr('Отметить склад GPS', 'Қойманы GPS арқылы белгілеу'),
                  ),
                ),
              ],
            ),
          ],
          Text(
            tr(
              'Держите экран работы открытым. Площадь проходов оценочная: длина маршрута × ширина косилки. Перекрытия не вычитаются.',
              'Жұмыс экранын ашық ұстаңыз. Өту ауданы шамамен: бағыт ұзындығы × шапқыш ені. Қайталанған жерлер шегерілмейді.',
            ),
          ),
          const Divider(height: 32),
          Text(
            tr('История участков', 'Учаскелер тарихы'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          for (final r in store.rows('tractor_history'))
            Card(
              child: ExpansionTile(
                title: Text(r['name'] as String),
                subtitle: Text(
                  "${r['date']} · ${shortNumber(amount(r['meters']) * amount(r['width']) / 10000)} га",
                ),
                children: [
                  if ((r['points'] as List? ?? []).isNotEmpty)
                    _route(context, r['points'] as List),
                  ListTile(
                    title: Text(
                      tr("Рулоны: ${r['bales']}", "Орам: ${r['bales']}"),
                    ),
                    subtitle: Text(
                      tr(
                        "Место: ${r['location']} · Работа: ${shortNumber(amount(r['elapsed']) * amount(r['price']) / 3600)} ₸",
                        "Орны: ${r['location']} · Жұмыс: ${shortNumber(amount(r['elapsed']) * amount(r['price']) / 3600)} ₸",
                      ),
                    ),
                  ),
                  ListTile(
                    title: Text(tr('Дизель', 'Дизель')),
                    subtitle: Text(
                      '${shortNumber((r['actualFuel'] as String? ?? '').isNotEmpty ? amount(r['actualFuel']) : amount(r['elapsed']) * amount(r['fuelRate']) / 3600)} л',
                    ),
                  ),
                  if (r['storagePoint'] case final Map point)
                    ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(
                        tr('Место хранения рулонов', 'Орамдарды сақтау орны'),
                      ),
                      subtitle: Text("${point['lat']}, ${point['lon']}"),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _service,
            icon: const Icon(Icons.build_outlined),
            label: Text(tr('Записать обслуживание', 'Қызмет көрсетуді жазу')),
          ),
          for (final r in store.rows('maintenance'))
            ListTile(
              title: Text(r['name'] as String),
              subtitle: Text(
                "${r['date']} · ${r['notes']}${(r['next'] as String).isEmpty ? '' : ' · ${r['next']}'}",
              ),
            ),
        ],
      );
    },
  );

  Widget _route(BuildContext context, List points) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: SizedBox(
          height: 200,
          width: double.infinity,
          child: CustomPaint(
            painter: _RoutePaint(points, Theme.of(context).colorScheme.primary),
          ),
        ),
      ),
    ),
  );
}

class _RoutePaint extends CustomPainter {
  const _RoutePaint(this.points, this.color);
  final List points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty || size.width < 24) return;
    final longitudes = points.map((p) => amount(p['lon'])).toList();
    final latitudes = points.map((p) => amount(p['lat'])).toList();
    final minX = longitudes.reduce(math.min),
        maxX = longitudes.reduce(math.max);
    final minY = latitudes.reduce(math.min), maxY = latitudes.reduce(math.max);
    final cos = math.cos((minY + maxY) * math.pi / 360).abs();
    final dx = (maxX - minX) * cos, dy = maxY - minY;
    final zoom = math.min(
      (size.width - 24) / math.max(dx, 0.00001),
      (size.height - 24) / math.max(dy, 0.00001),
    );
    final path = Path();
    Offset position(int i) => Offset(
      size.width / 2 + (longitudes[i] - (minX + maxX) / 2) * cos * zoom,
      size.height / 2 - (latitudes[i] - (minY + maxY) / 2) * zoom,
    );
    for (final (i, p) in points.indexed) {
      final offset = position(i);
      if (i == 0 || p['segment'] != points[i - 1]['segment']) {
        path.moveTo(offset.dx, offset.dy);
      } else {
        path.lineTo(offset.dx, offset.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: .30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(position(points.length - 1), 5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _RoutePaint old) =>
      old.points != points || old.color != color;
}
