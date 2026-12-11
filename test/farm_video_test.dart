import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:praktika_11/farm_app.dart';
import 'package:praktika_11/farm_calculators.dart';
import 'package:praktika_11/farm_library.dart';
import 'package:praktika_11/farm_local.dart';
import 'package:praktika_11/farm_notes.dart';
import 'package:praktika_11/farm_support.dart';
import 'package:praktika_11/farm_weather.dart';
import 'package:praktika_11/farm_winter.dart';
import 'package:praktika_11/farm_video_store.dart';

void main() {
  setUp(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(farmNative, (call) async {
      switch (call.method) {
        case 'network':
          return false;
        case 'load':
        case 'docRead':
        case 'initialLink':
          return null;
      }
      throw MissingPluginException();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(farmNative, null));
    FarmLocale.settings.value = const FarmPreferences();
  });

  test('Поиск учитывает название, описание и обе локализации категории', () {
    final row = {
      'title': 'Посев пшеницы',
      'description': 'Подготовка поля',
      'category': 0,
    };
    expect(videoCategories, hasLength(9));
    expect(matchesVideo(row, 'ПШЕНИЦЫ поля', 0), isTrue);
    expect(matchesVideo(row, 'өсімдік', null), isTrue);
    expect(matchesVideo(row, 'растениеводство', null), isTrue);
    expect(matchesVideo(row, 'поля', 2), isFalse);
  });

  test('Форматы вложений и видео различаются, сигнатура проверяется', () {
    expect(videoMime('video.MOV', isVideo: true), 'video/quicktime');
    expect(videoMime('video.MP4', isVideo: false), isNull);
    expect(videoMime('table.xlsx', isVideo: false), contains('spreadsheet'));
    expect(videoMime('note.exe', isVideo: false), isNull);
    expect(videoFileSignature('test.pdf', '%PDF-1.7'.codeUnits), isTrue);
    expect(videoFileSignature('test.pdf', 'pretend pdf'.codeUnits), isFalse);
  });

  test('Локальное видео и вложение сохраняются отдельно от ленты', () async {
    final directory = await Directory.systemTemp.createTemp('farm-video-test');
    addTearDown(() => directory.delete(recursive: true));
    final source = await File('${directory.path}/import')
        .writeAsString('media');
    String? document;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(farmNative, (call) async {
      switch (call.method) {
        case 'videoDeviceDirectory':
          return directory.path;
        case 'docRead':
          return document;
        case 'docWrite':
          document = (call.arguments as List)[1] as String;
          return true;
      }
      throw MissingPluginException();
    });
    final store = FarmVideoStore.instance;
    await store.local.load(refresh: true);
    final row = await store.saveOnDevice(
      id: '0123456789abcdef0123456789abcdef',
      title: 'Заготовка сена',
      description: 'Памятка во вложении',
      author: 'Айдана',
      category: 4,
      video: VideoImport(source, 'hay.mp4', 'video/mp4', 5),
      attachments: [VideoImport(source, 'notes.txt', 'text/plain', 5)],
    );
    await source.delete();
    await store.local.load(refresh: true);
    expect(store.local.rows('device').single, row);
    expect(store.local.rows('feed'), isEmpty);
    expect(await (await store.cached(row, 0))!.readAsString(), 'media');
    expect(await (await store.download(row, 1)).readAsString(), 'media');
    await store.remove(row);
    expect(store.local.rows('device'), isEmpty);
    expect(await store.cached(row, 0), isNull);
    expect(await store.cached(row, 1), isNull);
  });

  testWidgets('АгроВидео открывается из нижней панели, а АгроМаркет из меню', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('АгроВидео'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('АгроВидео'), findsOneWidget);
    expect(
      find.text('Нет интернета. Доступны сохранённые материалы.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Добавить видео'));
    await tester.pumpAndSettle();
    expect(find.text('Новое видео'), findsOneWidget);
    expect(find.text('Сохранить на устройстве'), findsOneWidget);
    expect(find.text('Опубликовать для всех'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Мой скот'), findsOneWidget);
    await tester.tap(find.byTooltip('Другие разделы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('АгроМаркет'));
    await tester.pumpAndSettle();
    expect(find.text('Продать товар'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Существующие экраны открываются из главной навигации офлайн', (
    tester,
  ) async {
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();

    final tools = find.text('Инструменты хозяйства');
    await tester.scrollUntilVisible(
      tools,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(tools);
    await tester.pumpAndSettle();

    Future<void> open(String label) async {
      final scroll = find.byType(Scrollable).first;
      tester.state<ScrollableState>(scroll).position.jumpTo(0);
      await tester.pumpAndSettle();
      final target = find.text(label);
      await tester.scrollUntilVisible(target, 100, scrollable: scroll);
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    for (final (label, screen) in [
      ('План зимовки', WinterPlanner),
      ('Калькуляторы', CalculatorsPage),
      ('Заметки и контакты', NotesPage),
      ('Погода', WeatherPage),
    ]) {
      await open(label);
      expect(find.byType(screen), findsOneWidget);
      if (screen == WeatherPage) expect(find.text('GPS'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byTooltip('Другие разделы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Государственная поддержка'));
    await tester.pumpAndSettle();
    expect(find.text('Субсидии в Казахстане'), findsOneWidget);
    await tester.tap(find.text('Все программы поддержки'));
    await tester.pumpAndSettle();
    expect(find.byType(SupportPage), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Другие разделы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('События'));
    await tester.pumpAndSettle();
    expect(find.text('Журнал уведомлений'), findsOneWidget);
    await tester.tap(find.text('Учебник'));
    await tester.pumpAndSettle();
    expect(find.byType(FarmLibrary), findsOneWidget);
    expect(find.text('Животные'), findsOneWidget);
    await tester.tap(find.text('Календарь'));
    await tester.pumpAndSettle();
    expect(find.text('Весна'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Офлайн-учебник ищет на двух языках и показывает изображения', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Учебник'));
    await tester.pumpAndSettle();
    for (final (category, subsection) in [
      ('Животные', 'Крупный рогатый скот'),
      ('Овощи и садовые культуры', 'Ягодные культуры'),
      ('Травы и корма для животных', 'Потенциально опасные растения'),
    ]) {
      await tester.tap(find.widgetWithText(ChoiceChip, category));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, subsection), findsOneWidget);
    }
    await tester.tap(find.text('Деревья'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, 'Плодовые деревья'), findsOneWidget);

    final search = find.byType(TextField);
    await tester.enterText(search, 'Алма ағашы');
    await tester.pumpAndSettle();
    final apple = find.text('Яблоня');
    await tester.ensureVisible(apple);
    await tester.tap(apple);
    await tester.pumpAndSettle();
    expect(find.byType(ArticlePage), findsOneWidget);
    expect(find.text('Алма ағашы'), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    FarmLocale.settings.value = FarmLocale.settings.value.copyWith(
      kazakh: true,
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Ағаштар'), findsOneWidget);
    await tester.enterText(search, 'Корова');
    await tester.pumpAndSettle();
    final cow = find.text('Сиырлар');
    await tester.ensureVisible(cow);
    await tester.tap(cow);
    await tester.pumpAndSettle();
    final anatomy = find.byKey(const ValueKey('animal-anatomy'));
    await tester.scrollUntilVisible(
      anatomy,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    final diagram = tester.widget<Image>(anatomy);
    expect(
      (diagram.image as AssetImage).assetName,
      'assets/farm/anatomy-cow.jpg',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  test('Карточки используют существующие локальные файлы', () {
    final credits = jsonDecode(
      File('assets/farm/credits.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final articles = allArticles;
    expect(articles.map((a) => a.id).toSet().length, articles.length);
    for (final article in articles.where((a) => a.photo != null)) {
      final credit = credits[article.photo] as Map;
      final file = File('assets/farm/${credit['asset']}');
      expect(file.lengthSync(), greaterThan(100), reason: article.id);
    }
    for (final id in animalAnatomy) {
      expect(
        File('assets/farm/anatomy-$id.jpg').lengthSync(),
        greaterThan(100),
      );
    }
  });

  testWidgets('Главный экран и меню помещаются при крупном тексте', (
    tester,
  ) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 660);
    FarmLocale.settings.value = const FarmPreferences(kazakh: true, scale: 1.8);
    await tester.pumpWidget(const FarmApp());
    await tester.pumpAndSettle();
    expect(find.text('Менің малым'), findsOneWidget);
    expect(find.text('Ауа райы'), findsOneWidget);
    await tester.tap(find.byTooltip('Басқа бөлімдер'));
    await tester.pumpAndSettle();
    expect(find.text('Мемлекеттік қолдау'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
