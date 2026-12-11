import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const farmNative = MethodChannel('aqyldy/android');

class FarmLocale {
  static final settings = ValueNotifier(const FarmPreferences());
  static bool get kazakh => settings.value.kazakh;
  static String t(String ru, String kk) => kazakh ? kk : ru;

  static Future<void> load() async {
    try {
      final raw = await farmNative.invokeMethod<String>('docRead', 'settings');
      if (raw != null) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        settings.value = FarmPreferences(
          kazakh: data['kk'] == true,
          theme: ThemeMode.values.byName(data['theme'] as String? ?? 'light'),
          scale: (data['scale'] as num? ?? 1).toDouble().clamp(0.9, 1.4),
        );
      }
    } catch (_) {}
  }

  static Future<void> save(FarmPreferences next) async {
    final old = settings.value;
    settings.value = next;
    try {
      final ok = await farmNative.invokeMethod<bool>('docWrite', [
        'settings',
        jsonEncode({
          'kk': next.kazakh,
          'theme': next.theme.name,
          'scale': next.scale,
        }),
      ]);
      if (ok != true) throw StateError('settings');
    } on MissingPluginException {
      // Widget tests and non-Android previews can switch language in memory.
    } catch (_) {
      settings.value = old;
      rethrow;
    }
  }
}

String tr(String ru, String kk) => FarmLocale.t(ru, kk);
double amount(Object? value) =>
    double.tryParse((value ?? '').toString().replaceAll(',', '.')) ?? 0;
String shortNumber(num value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
String todayIso([DateTime? date]) =>
    (date ?? DateTime.now()).toIso8601String().split('T').first;
typedef RowData = Map<String, dynamic>;

class FarmRecords extends ChangeNotifier {
  FarmRecords._(this._document);
  static final instance = FarmRecords._('farm_features');
  static final market = FarmRecords._('market_data');
  static final videos = FarmRecords._('video_data');
  final String _document;
  Map<String, dynamic> _data = {};
  bool loaded = false;
  Future<void>? _pendingWrite;

  Future<void> load({bool refresh = false}) async {
    if (loaded && !refresh) return;
    try {
      final raw = await farmNative.invokeMethod<String>('docRead', _document);
      _data = raw == null
          ? {}
          : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } on MissingPluginException {
      // Keep Flutter widget previews independent of Android.
    }
    loaded = true;
    notifyListeners();
  }

  List<RowData> rows(String collection) => [
    for (final row in _data[collection] as List? ?? [])
      Map<String, dynamic>.from(row as Map),
  ];

  RowData settings(String id) =>
      Map<String, dynamic>.from(_data[id] as Map? ?? {});
  String id() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<void> update(String collection, String id, RowData? row) {
    return _mutate((next) {
      final list = List<dynamic>.from(next[collection] as List? ?? []);
      final index = list.indexWhere((item) => item['id'] == id);
      if (row == null) {
        if (index >= 0) list.removeAt(index);
      } else if (index >= 0) {
        list[index] = {...row, 'id': id};
      } else {
        list.insert(0, {...row, 'id': id});
      }
      next[collection] = list;
    });
  }

  Future<void> replace(String key, RowData value) =>
      _mutate((next) => next[key] = value);

  Future<void> replaceList(String key, List<RowData> rows) =>
      _mutate((next) => next[key] = rows);

  Future<void> finishTractor(RowData work) => _mutate((next) {
    final id = work['id'];
    final history = List<dynamic>.from(next['tractor_history'] as List? ?? []);
    if (history.any((row) => row['id'] == id)) return;
    next['tractor_history'] = [work, ...history];
    next.remove('tractor_active');
    final bales = amount(work['bales']);
    final weight = amount(work['baleWeight']);
    if (bales > 0 && weight > 0) {
      next['inventory'] = [
        {
          'id': 'harvest-$id',
          'category': 'hay',
          'name': work['name'],
          'unit': 'kg',
          'location': work['location'],
          'storagePoint': work['storagePoint'],
          'bales': bales,
          'baleWeight': weight,
          'moves': [
            {'qty': bales * weight, 'kind': 'in', 'date': work['date']},
          ],
        },
        ...next['inventory'] as List? ?? [],
      ];
    }
  });

  Future<void> _mutate(void Function(RowData next) change) {
    Future<void> apply() async {
      final next = <String, dynamic>{..._data};
      change(next);
      final ok = await farmNative.invokeMethod<bool>('docWrite', [
        _document,
        jsonEncode(next),
      ]);
      if (ok != true) throw StateError('storage');
      _data = next;
      notifyListeners();
    }

    final operation = _pendingWrite?.then((_) => apply()) ?? apply();
    final barrier = operation.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _pendingWrite = barrier;
    barrier.then((_) {
      if (identical(_pendingWrite, barrier)) _pendingWrite = null;
    });
    return operation;
  }
}

class FarmPreferences {
  const FarmPreferences({
    this.kazakh = false,
    this.theme = ThemeMode.light,
    this.scale = 1,
  });
  final bool kazakh;
  final ThemeMode theme;
  final double scale;

  FarmPreferences copyWith({bool? kazakh, ThemeMode? theme, double? scale}) =>
      FarmPreferences(
        kazakh: kazakh ?? this.kazakh,
        theme: theme ?? this.theme,
        scale: scale ?? this.scale,
      );
}

Future<String?> pickFarmPhoto(String source) async {
  final bytes = await farmNative.invokeMethod<Uint8List>(source);
  if (bytes == null) return null;
  return farmNative.invokeMethod<String>('photoSave', bytes);
}

class LocalFarmPhoto extends StatelessWidget {
  const LocalFarmPhoto({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.file(
    File(path),
    width: width,
    height: height,
    fit: fit,
    cacheWidth: width != null && width!.isFinite ? (width! * 2).round() : 900,
    errorBuilder: (_, _, _) =>
        const Center(child: Icon(Icons.broken_image_outlined)),
  );
}

void farmMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> saveFarmAction(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (_) {
    if (context.mounted) {
      farmMessage(
        context,
        tr('Не удалось сохранить данные.', 'Деректерді сақтау мүмкін болмады.'),
      );
    }
  }
}

Future<String?> farmPhotoSource(BuildContext context) =>
    showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr('Камера', 'Камера')),
              onTap: () => Navigator.pop(sheet, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Галерея', 'Галерея')),
              onTap: () => Navigator.pop(sheet, 'photo'),
            ),
          ],
        ),
      ),
    );

Future<String?> farmPhotoMenu(BuildContext context) async {
  final source = await farmPhotoSource(context);
  if (source == null || !context.mounted) return null;
  try {
    return await pickFarmPhoto(source);
  } catch (_) {
    if (context.mounted) {
      farmMessage(
        context,
        tr('Не удалось загрузить фото.', 'Суретті жүктеу мүмкін болмады.'),
      );
    }
    return null;
  }
}
