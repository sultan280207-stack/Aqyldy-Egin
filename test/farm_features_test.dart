import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:praktika_11/farm_app.dart';
import 'package:praktika_11/farm_calculators.dart';
import 'package:praktika_11/farm_inventory.dart';
import 'package:praktika_11/farm_local.dart';
import 'package:praktika_11/farm_tractor.dart';
import 'package:praktika_11/farm_weather.dart';
import 'package:praktika_11/farm_winter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final docs = <String, String>{};
  setUp(() {
    docs.clear();
    FarmLocale.settings.value = const FarmPreferences();
    messenger.setMockMethodCallHandler(farmNative, (call) async {
      switch (call.method) {
        case 'load':
        case 'initialLink':
          return null;
        case 'docRead':
          return docs[call.arguments];
        case 'docWrite':
          final args = call.arguments as List;
          docs[args[0] as String] = args[1] as String;
          return true;
        case 'network':
          return false;
      }
      throw MissingPluginException();
    });
  });
  tearDown(() {
    FarmWeather.instance.stop();
    messenger.setMockMethodCallHandler(farmNative, null);
  });

  test('Потребность учитывает возраст, отдельную норму, резерв и остатки', () {
    final balance = computeWinter(
      animals: [
        {'id': 'cow1', 'species': 'cow', 'age': '0.5'},
        {'id': 'cow2', 'species': 'cow', 'age': '2'},
        {'id': 'cow3', 'species': 'cow', 'active': false},
      ],
      plan: {
        'days': 30,
        'reserve': 20,
        'norms': {
          'cow': {'hay': 4, 'grain': 1},
          'cow:young': {'hay': 2},
          'cow2': {'grain': 2},
        },
        'prices': {'hay': 30},
      },
      stock: {'hay': 100},
    );
    expect(balance['hay']!.required, closeTo(216, 1e-6));
    expect(balance['hay']!.missing, closeTo(116, 1e-6));
    expect(balance['hay']!.cost, closeTo(3480, 1e-6));
    expect(balance['grain']!.required, closeTo(108, 1e-6));
  });

  test('Повторное завершение тракторной работы не дублирует рулоны', () async {
    final repo = FarmRecords.instance;
    await repo.load(refresh: true);
    final work = {
      'id': 'tractor-1',
      'name': 'Танап',
      'date': todayIso(),
      'bales': 8,
      'baleWeight': 200,
      'location': 'Қойма',
    };
    await repo.finishTractor(work);
    await repo.finishTractor(work);
    await repo.load(refresh: true);
    expect(repo.rows('tractor_history'), hasLength(1));
    expect(resourceBalance(repo.rows('inventory').single), 1600);
    expect(feedStock(repo.rows('inventory'), hay: 400)['hay'], 2000);
  });

  test('Маршрут исключает прыжок между паузой и возобновлением', () {
    final length = trackMeters([
      {'lat': 44.0, 'lon': 65.0, 'segment': 1},
      {'lat': 44.0, 'lon': 65.001, 'segment': 1},
      {'lat': 45.0, 'lon': 65.0, 'segment': 2},
    ]);
    expect(length, inInclusiveRange(78, 83));
  });

  test('Все 13 формул имеют отдельный тип', () {
    expect(calculators.map((c) => c.id).toSet(), hasLength(13));
    expect(
      calculators.firstWhere((c) => c.id == 'winter').run([12, 30, 8, 20]),
      3456,
    );
    expect(calculators.firstWhere((c) => c.id == 'seed').run([3, 130]), 390);
    expect(
      calculators.firstWhere((c) => c.id == 'time').run([3, 0]).isNaN,
      isTrue,
    );
  });

  testWidgets('RU/KZ меняет вкладку и сохраняет язык после перезапуска', (
    tester,
  ) async {
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('RU'));
    await tester.pumpAndSettle();
    expect(find.text('Шаруашылық'), findsOneWidget);
    expect(find.text('Менің малым'), findsOneWidget);
    expect(jsonDecode(docs['settings']!)['kk'], isTrue);
    await tester.pumpWidget(const SizedBox());
    FarmLocale.settings.value = const FarmPreferences();
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    expect(find.text('Шаруашылық'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    FarmLocale.settings.value = const FarmPreferences();
  });

  testWidgets('Можно создать животное офлайн только по виду и бирке', (
    tester,
  ) async {
    await FarmRecords.instance.load(refresh: true);
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Мой скот'));
    await tester.tap(find.text('Мой скот'));
    await tester.pumpAndSettle();
    expect(find.text('В хозяйстве: 0'), findsOneWidget);
    await tester.tap(find.byTooltip('Добавить животное'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Вид животного *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Корова').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('animal-tag')), 'KZ-071');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Сохранить'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Сохранить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('В хозяйстве: 1'), findsOneWidget);
    expect(find.text('KZ-071'), findsOneWidget);
    await FarmRecords.instance.load(refresh: true);
    expect(FarmRecords.instance.rows('animals').single['tag'], 'KZ-071');
    await tester.pumpWidget(const SizedBox());
  });

  test('Погода в офлайне сохраняет последний прогноз и время', () async {
    docs['weather'] = jsonEncode({
      'place': {'name': 'Алматы', 'lat': 43.24, 'lon': 76.89},
      'data': {
        'name': 'Алматы',
        'updated': '2026-11-25T12:00:00',
        'current': {'temperature_2m': 3},
        'daily': {'time': List.generate(7, (i) => 'date-$i')},
      },
    });
    await FarmWeather.instance.start();
    final forecast = FarmWeather.instance;
    expect(forecast.connected, isFalse);
    expect(forecast.cached, isTrue);
    expect(forecast.data['current']['temperature_2m'], 3);
    expect(forecast.data['daily']['time'], hasLength(7));
  });
}
