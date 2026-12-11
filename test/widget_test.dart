import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:praktika_11/farm_app.dart';
import 'package:praktika_11/gemini_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? farm;
  String? key;

  setUp(() {
    farm = null;
    key = null;
    messenger.setMockMethodCallHandler(farmChannel, (call) async {
      switch (call.method) {
        case 'load':
          return farm;
        case 'save':
          farm = call.arguments as String;
          return true;
        case 'aiRead':
          return key;
        case 'aiSave':
          key = call.arguments as String;
          return true;
        case 'aiDelete':
          key = null;
          return true;
      }
      throw MissingPluginException();
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(farmChannel, null));

  testWidgets('Офлайн-учебник фильтрует растения', (tester) async {
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    expect(find.text('Ваше хозяйство'), findsOneWidget);

    await tester.tap(find.text('Учебник'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'люцерна');
    await tester.pumpAndSettle();
    expect(find.text('Люцерна посевная'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'тимофеевка');
    await tester.pumpAndSettle();
    expect(find.text('Тимофеевка луговая'), findsOneWidget);
    expect(find.text('Люцерна посевная'), findsNothing);
    await tester.enterText(find.byType(TextField), 'испорченное сено');
    await tester.pumpAndSettle();
    expect(find.text('Испорченное сено и зерно'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Склад сохраняет рулоны и повторно загружает данные', (
    tester,
  ) async {
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    final tools = find.text('Инструменты хозяйства');
    await tester.scrollUntilVisible(
      tools,
      130,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(tools);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Склад'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Склад'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Склад'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить · Партия сена'));
    await tester.pumpAndSettle();

    final inputs = find.byType(TextFormField);
    for (final (i, value) in ['Партия А', '12', '200', 'Ангар'].indexed) {
      await tester.ensureVisible(inputs.at(i));
      await tester.enterText(inputs.at(i), value);
    }
    await tester.tap(find.text('Сохранить'));
    await tester.pumpAndSettle();
    expect(find.text('Всего сена · 2400 кг'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    expect(find.textContaining('2400 кг сена'), findsOneWidget);
  });

  testWidgets('Настройки ИИ сохраняют, показывают, заменяют и удаляют ключ', (
    tester,
  ) async {
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('ИИ-чат'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Настройки ИИ'));
    await tester.pumpAndSettle();

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).obscureText, isTrue);
    await tester.enterText(field, 'fake-test-key');
    await tester.tap(find.text('Сохранить ключ'));
    await tester.pumpAndSettle();
    expect(key, 'fake-test-key');
    expect(find.text('Ключ сохранён. Проверьте подключение.'), findsOneWidget);

    await tester.tap(find.byTooltip('Показать ключ'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).obscureText, isFalse);
    await tester.enterText(field, 'replacement-test-key');
    await tester.tap(find.text('Сохранить ключ'));
    await tester.pumpAndSettle();
    expect(key, 'replacement-test-key');

    await tester.tap(find.text('Удалить ключ'));
    await tester.pumpAndSettle();
    expect(key, isNull);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
  });

  test('Gemini request includes text and base64-encoded photo', () {
    final message = ChatMessage(
      'user',
      'Что на фото?',
      Uint8List.fromList([255, 216, 255]),
    );
    expect(message.toJson(), {
      'role': 'user',
      'parts': [
        {
          'inlineData': {'mimeType': 'image/jpeg', 'data': '/9j/'},
        },
        {'text': 'Что на фото?'},
      ],
    });
  });
}
