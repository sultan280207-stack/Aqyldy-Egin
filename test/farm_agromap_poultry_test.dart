import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:praktika_11/farm_ages.dart';
import 'package:praktika_11/farm_library.dart';
import 'package:praktika_11/farm_local.dart';
import 'package:praktika_11/farm_map.dart';
import 'package:praktika_11/farm_map_geometry.dart';
import 'package:praktika_11/farm_poultry.dart';
import 'package:praktika_11/farm_winter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Map<String, dynamic> document;

  setUp(() {
    document = {
      'animals': [
        {'id': 'existing', 'species': 'cow', 'tag': 'KZ-01'},
      ],
    };
    FarmLocale.settings.value = const FarmPreferences();
    messenger.setMockMethodCallHandler(farmNative, (call) async {
      if (call.method == 'docRead') return jsonEncode(document);
      if (call.method == 'docWrite') {
        document = jsonDecode(
          (call.arguments as List)[1] as String,
        ) as Map<String, dynamic>;
        return true;
      }
      throw MissingPluginException();
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(farmNative, null);
    FarmLocale.settings.value = const FarmPreferences();
  });

  test('Реальная граница Казахстана встроена и замкнута', () async {
    final data = jsonDecode(
      await rootBundle.loadString(
        'assets/farm/kazakhstan-natural-earth.geojson',
      ),
    ) as Map;
    final ring = (data['coordinates'] as List).single as List;
    expect(data['type'], 'Polygon');
    expect(ring, hasLength(greaterThan(100)));
    expect(ring.first, ring.last);
  });

  test('Проекция обратима, расстояние и площадь измеряются в СИ', () {
    const point = Offset(71.45, 51.17);
    expect((mapUnproject(mapProject(point)) - point).distance, lessThan(1e-9));
    const square = [
      Offset(0, 0),
      Offset(.001, 0),
      Offset(.001, .001),
      Offset(0, .001),
    ];
    expect(mapDistance(square.take(2).toList()), closeTo(111.2, .1));
    expect(mapHectares(square), closeTo(1.236, .001));
    expect(mapSimplePolygon(square), isTrue);
    expect(
      mapSimplePolygon([square[0], square[2], square[1], square[3]]),
      isFalse,
    );
  });

  test('Возрастная ветвь совмещает дату, пол и ручной выбор', () {
    final now = DateTime(2026, 12, 8);
    final hen = {'species': 'chicken', 'born': '2026-09-09', 'sex': 'female'};
    expect(recordedStage(hen, now: now)?.id, 'young-hen');
    expect(recordedStage({...hen, 'sex': 'male'}, now: now)?.id, 'cockerel');
    expect(recordedStage({...hen, 'stage': 'layer'}, now: now)?.id, 'layer');
    expect(
      recordedStage({...hen, 'stage': 'rooster'}, now: now)?.id,
      'young-hen',
    );
    expect(
      recordedStage({'species': 'poultry', 'born': '2026-09-09'}, now: now),
      isNull,
    );
  });

  test('План зимовки сравнивает нормы кур и групп с отдельным остатком', () {
    final result = computeWinter(
      animals: [
        {'id': 'hen', 'species': 'chicken', 'feedGrams': '110'},
        {
          'id': 'inactive',
          'species': 'chicken',
          'feedGrams': 110,
          'active': false,
        },
      ],
      poultryGroups: [
        {'heads': 20, 'feedGrams': 120},
      ],
      plan: {'days': 10, 'reserve': 10},
      stock: {'poultry_feed': 20, 'mix': 200},
    );
    expect(result['poultry_feed']!.required, closeTo(27.61, .0001));
    expect(result['poultry_feed']!.missing, closeTo(7.61, .0001));
    expect(result['mix']!.required, 0);
  });

  testWidgets('Узкая карта сохраняет колодец офлайн и меняет язык', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await FarmRecords.instance.load(refresh: true);
    await tester.pumpWidget(const MaterialApp(home: FarmMapPage()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Моё хозяйство на карте'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Колодец'), 110);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Колодец'));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('farm-map-viewport'))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Далее'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Колодец №1');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    await FarmRecords.instance.load(refresh: true);
    expect(
      FarmRecords.instance.rows('map_objects').single['name'],
      'Колодец №1',
    );
    expect(FarmRecords.instance.rows('animals').single['tag'], 'KZ-01');
    FarmLocale.settings.value = const FarmPreferences(kazakh: true);
    await tester.pumpAndSettle();
    expect(find.text('Қазақстанның агрокартасы'), findsOneWidget);
    await tester.tap(find.byTooltip('Белгілер тізімі'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Колодец №1'));
    await tester.pumpAndSettle();
    expect(find.text('Шаруашылық белгісі · Құдық'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Яйца сохраняются и отображаются на двух языках', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await FarmRecords.instance.load(refresh: true);
    await tester.pumpWidget(const MaterialApp(home: PoultryPage()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Записать яйца'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать яйца'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '12');
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(document['poultry_eggs'].single['eggs'], 12);
    await tester.scrollUntilVisible(
      find.text('Яйца · сегодня 12, за месяц 12'),
      -160,
    );
    await tester.pumpAndSettle();
    expect(find.text('Яйца · сегодня 12, за месяц 12'), findsOneWidget);
    FarmLocale.settings.value = const FarmPreferences(kazakh: true);
    await tester.pumpAndSettle();
    expect(find.text('Жұмыртқа · бүгін 12, осы айда 12'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Казахское название стадии находится в русском учебнике', (
    tester,
  ) async {
    await FarmRecords.instance.load(refresh: true);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: FarmLibrary())),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'құлын');
    await tester.pumpAndSettle();
    expect(find.text('Лошади'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
