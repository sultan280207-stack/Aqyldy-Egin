import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:praktika_11/farm_local.dart';
import 'package:praktika_11/farm_market.dart';
import 'package:praktika_11/farm_market_store.dart';

void main() {
  test(
    'Filters combine inclusive prices, category and case-insensitive place',
    () {
      const filter = MarketFilters(
        category: 2,
        min: 100,
        max: 200,
        place: 'Қыз',
      );
      final row = {'category': 2, 'price': 100, 'location': 'ҚЫЗЫЛОРДА'};
      expect(filter.matches(row), isTrue);
      expect(filter.matches({...row, 'price': 200}), isTrue);
      expect(filter.matches({...row, 'price': 201}), isFalse);
      expect(filter.matches({...row, 'category': 3}), isFalse);
      expect(filter.matches({...row, 'location': 'Алматы'}), isFalse);
    },
  );

  test('Phone numbers are normalized for dialing and WhatsApp', () {
    expect(marketPhone('8 (701) 234-56-78'), '+77012345678');
    expect(marketPhone('7012345678'), '+77012345678');
    expect(marketPhone('+7 (701) 234-56-78'), '+77012345678');
    expect(marketPhone('not a phone'), isNull);
    expect(marketPhone('123'), isNull);
  });

  testWidgets('A listing with photo, price and contact reopens offline', (
    tester,
  ) async {
    final documents = <String, String>{};
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 1450);
    addTearDown(tester.view.reset);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(farmNative, (call) async {
      switch (call.method) {
        case 'marketGallery':
          return [File('assets/farm/wheat.jpg').readAsBytesSync()];
        case 'photoSave':
          return 'assets/farm/wheat.jpg';
        case 'docRead':
          return documents[call.arguments];
        case 'docWrite':
          final args = call.arguments as List;
          documents[args[0] as String] = args[1] as String;
          return true;
      }
      throw MissingPluginException();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(farmNative, null));

    await tester.pumpWidget(const MaterialApp(home: FarmMarket()));
    await tester.pumpAndSettle();
    expect(find.textContaining('Показаны сохранённые товары'), findsOneWidget);
    await tester.tap(find.text('Продать товар'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Галерея'));
    await tester.pumpAndSettle();
    expect(find.text('Фотографии (1/5)'), findsOneWidget);
    for (final (label, value) in [
      ('Название товара', 'Сено'),
      ('Описание', 'Сухое луговое сено'),
      ('Цена, ₸', '12000'),
      ('Количество', '2'),
      ('Населённый пункт', 'Кызылорда'),
      ('Номер телефона продавца', '8 (701) 234-56-78'),
    ]) {
      await tester.enterText(find.widgetWithText(TextFormField, label), value);
    }
    for (final (label, option) in [
      ('Категория', 'Сено, солома и рулоны'),
      ('Единица измерения', 'рулон'),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(option).last);
      await tester.pumpAndSettle();
    }
    final save = find.text('Сохранить черновик');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    final data = jsonDecode(documents['market_data']!) as Map;
    final row = (data['market_own'] as List).single as Map;
    expect(row['title'], 'Сено');
    expect(row['valid'], isTrue);
    expect(row['description'], 'Сухое луговое сено');
    expect(row['price'], 12000);
    expect(row['phone'], '+77012345678');
    expect(row['photos'], ['assets/farm/wheat.jpg']);
    expect(row['published'], isNull);
    expect(find.text('Черновик'), findsOneWidget);
    await tester.tap(find.text('Сено'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Сено'), findsOneWidget);
    expect(find.text('Фотографии (1/5)'), findsOneWidget);
  });
}
