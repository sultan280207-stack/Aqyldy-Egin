import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'farm_chat.dart';
import 'farm_ages.dart';
import 'farm_local.dart';
import 'farm_poultry.dart';

const species = <String, (String, String)>{
  'cow': ('Корова', 'Сиыр'),
  'bull': ('Бык', 'Бұқа'),
  'sheep': ('Овца', 'Қой'),
  'ram': ('Баран', 'Қошқар'),
  'horse': ('Лошадь', 'Жылқы'),
  'goat': ('Коза', 'Ешкі'),
  'camel': ('Верблюд', 'Түйе'),
  'poultry': ('Домашняя птица', 'Үй құсы'),
  ...poultryNames,
  'rabbit': ('Кролик', 'Үй қояны'),
  'pig': ('Свинья', 'Шошқа'),
  'donkey': ('Осёл', 'Есек'),
  'other': ('Другие', 'Басқа'),
};
const animalSex = {'female': ('Самка', 'Ұрғашы'), 'male': ('Самец', 'Еркек')};
const animalHealth = {
  'well': ('Без замечаний', 'Ескертусіз'),
  'observe': ('Под наблюдением', 'Бақылауда'),
  'sick': ('Болеет', 'Ауырып тұр'),
};
const animalEvents = {
  'weight': ('Взвешивание', 'Өлшеу'),
  'illness': ('Заболевание', 'Ауру'),
  'vaccine': ('Вакцинация', 'Вакцинация'),
  'offspring': ('Потомство', 'Төл'),
  'purchase': ('Покупка', 'Сатып алу'),
  'sale': ('Продажа', 'Сату'),
  'exit': ('Выбытие', 'Шығару'),
  'return': ('Возврат в стадо', 'Табынға қайтару'),
  'visit': ('Ветеринарный осмотр', 'Ветеринарлық тексеру'),
};

String optionName(Map<String, (String, String)> options, Object? key) {
  final value = options[key];
  return value == null ? '—' : tr(value.$1, value.$2);
}

bool animalActive(RowData row) => row['active'] != false;
String animalName(RowData row) => [
  row['name'],
  row['tag'],
].where((item) => item is String && item.isNotEmpty).join(' · ');
List<String> rowPhotos(RowData row) =>
    (row['photos'] as List? ?? []).whereType<String>().toList();
double? animalAge(RowData row) {
  final birth = DateTime.tryParse(row['born'] as String? ?? '');
  if (birth != null) return DateTime.now().difference(birth).inDays / 365.2425;
  final recorded = double.tryParse(
    row['age']?.toString().replaceAll(',', '.') ?? '',
  );
  if (recorded == null) return null;
  final date = DateTime.tryParse(row['ageAt'] as String? ?? '');
  return recorded +
      (date == null ? 0 : DateTime.now().difference(date).inDays / 365.2425);
}

typedef NewFarmReminder = Future<void> Function(
  String title,
  String location,
  DateTime date,
);

class LivestockPage extends StatefulWidget {
  const LivestockPage({super.key, required this.reminder, this.initialId});
  final NewFarmReminder reminder;
  final String? initialId;

  @override
  State<LivestockPage> createState() => _LivestockPageState();
}

class _LivestockPageState extends State<LivestockPage> {
  final store = FarmRecords.instance;
  String search = '';
  String? type, sex, health, age, herd;
  bool archived = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialId case final id?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final matches = store.rows('animals').where((r) => r['id'] == id);
        if (matches.isEmpty) {
          farmMessage(
            context,
            tr(
              'Карточка на этом устройстве не найдена.',
              'Бұл құрылғыда карточка табылмады.',
            ),
          );
        } else {
          _details(matches.first);
        }
      });
    }
  }

  void _details(RowData row) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) =>
          AnimalDetails(id: row['id'] as String, reminder: widget.reminder),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, FarmLocale.settings]),
    builder: (context, _) {
      final all = store.rows('animals');
      final groups =
          all
              .map((r) => r['herd'] as String? ?? '')
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList()
            ..sort();
      final found = all.where((r) {
        final years = animalAge(r);
        return (archived || animalActive(r)) &&
            (type == null || type == r['species']) &&
            (sex == null || sex == r['sex']) &&
            (health == null || health == r['health']) &&
            (herd == null || herd == r['herd']) &&
            (age == null ||
                (age == 'young'
                    ? years != null && years < 1
                    : years != null && years >= 1)) &&
            animalName(r).toLowerCase().contains(search.trim().toLowerCase());
      }).toList();
      return NeutralFarmPage(
        title: tr('Мой скот', 'Менің малым'),
        actions: [
          IconButton(
            tooltip: tr('Считать QR карточки', 'Карточканың QR кодын оқу'),
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: _scan,
          ),
          IconButton(
            tooltip: tr('Добавить животное', 'Мал қосу'),
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => openAnimalEditor(context),
          ),
        ],
        children: [
          Text(
            tr(
              'В хозяйстве: ${all.where(animalActive).length}',
              'Шаруашылықта: ${all.where(animalActive).length}',
            ),
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => search = v),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: tr('Бирка или кличка', 'Сырға немесе аты'),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _filter(tr('Вид', 'Түрі'), type, species, (v) => type = v),
              _filter(tr('Пол', 'Жынысы'), sex, animalSex, (v) => sex = v),
              _filter(
                tr('Здоровье', 'Денсаулық'),
                health,
                animalHealth,
                (v) => health = v,
              ),
              _filter(tr('Возраст', 'Жасы'), age, const {
                'young': ('До 1 года', '1 жасқа дейін'),
                'adult': ('От 1 года', '1 жастан бастап'),
              }, (v) => age = v),
              if (groups.isNotEmpty)
                _filter(
                  tr('Стадо', 'Табын'),
                  groups.contains(herd) ? herd : null,
                  {for (final s in groups) s: (s, s)},
                  (v) => herd = v,
                ),
              FilterChip(
                label: Text(tr('Выбывшие', 'Шығарылған')),
                selected: archived,
                onSelected: (v) => setState(() => archived = v),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (found.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Column(
                children: [
                  const Icon(Icons.pets_outlined, size: 52),
                  const SizedBox(height: 12),
                  Text(
                    all.isEmpty
                        ? tr(
                            'Здесь будут карточки вашего поголовья.',
                            'Мал карточкалары осында сақталады.',
                          )
                        : tr(
                            'По указанным фильтрам записей нет.',
                            'Сүзгілер бойынша жазба жоқ.',
                          ),
                  ),
                  if (all.isEmpty)
                    TextButton.icon(
                      onPressed: () => openAnimalEditor(context),
                      icon: const Icon(Icons.add),
                      label: Text(tr('Добавить животное', 'Мал қосу')),
                    ),
                ],
              ),
            ),
          for (final r in found)
            Card(
              child: ListTile(
                onTap: () => _details(r),
                leading: rowPhotos(r).isEmpty
                    ? const CircleAvatar(child: Icon(Icons.pets_outlined))
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: LocalFarmPhoto(
                          path: rowPhotos(r).first,
                          width: 56,
                          height: 56,
                        ),
                      ),
                title: Text(animalName(r)),
                subtitle: Text(
                  [
                    optionName(species, r['species']),
                    if (r['herd'] case final String h when h.isNotEmpty) h,
                    if (!animalActive(r)) tr('Выбыло', 'Шығарылған'),
                  ].join(' · '),
                ),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
        ],
      );
    },
  );

  Widget _filter(
    String label,
    String? selected,
    Map<String, (String, String)> values,
    ValueChanged<String?> change,
  ) => PopupMenuButton<String>(
    tooltip: label,
    onSelected: (v) => setState(() => change(v.isEmpty ? null : v)),
    itemBuilder: (_) => [
      PopupMenuItem(value: '', child: Text(tr('Все', 'Барлығы'))),
      for (final key in values.keys)
        PopupMenuItem(value: key, child: Text(optionName(values, key))),
    ],
    child: Chip(
      label: Text(selected == null ? label : optionName(values, selected)),
      avatar: const Icon(Icons.filter_list, size: 16),
    ),
  );

  Future<void> _scan() async {
    final source = await farmPhotoSource(context);
    if (source == null || !mounted) return;
    try {
      final bytes = await farmNative.invokeMethod<Uint8List>(source);
      if (bytes == null || !mounted) return;
      final text = await farmNative.invokeMethod<String>(
        'decodeAnimalQr',
        bytes,
      );
      if (!mounted) return;
      final id = Uri.tryParse(text ?? '')?.pathSegments.firstOrNull;
      final row = store
          .rows('animals')
          .where((row) => row['id'] == id)
          .firstOrNull;
      if (row != null) {
        _details(row);
      } else {
        farmMessage(
          context,
          tr(
            'Карточка QR не найдена. Снимите код целиком на светлом фоне.',
            'QR карточкасы табылмады. Кодты жарық фонда толық түсіріңіз.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr('Не удалось считать QR.', 'QR кодын оқу мүмкін болмады.'),
        );
      }
    }
  }
}

class NeutralFarmPage extends StatelessWidget {
  const NeutralFarmPage({
    super.key,
    required this.title,
    required this.children,
    this.actions,
    this.eager = false,
  });
  final String title;
  final List<Widget> children;
  final List<Widget>? actions;
  final bool eager;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title), actions: actions),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: eager
            ? SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 34),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 34),
                children: children,
              ),
      ),
    ),
  );
}

Future<void> openAnimalEditor(BuildContext context, [RowData? animal]) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _AnimalEditor(animal: animal)),
    );

class _AnimalEditor extends StatefulWidget {
  const _AnimalEditor({this.animal});
  final RowData? animal;
  @override
  State<_AnimalEditor> createState() => _AnimalEditorState();
}

class _AnimalEditorState extends State<_AnimalEditor> {
  static const fields = {
    'tag': ('Номер бирки', 'Сырға нөмірі'),
    'name': ('Кличка', 'Аты'),
    'breed': ('Порода', 'Тұқымы'),
    'herd': ('Стадо или группа', 'Табын немесе топ'),
    'born': ('Дата рождения', 'Туған күні'),
    'age': ('Возраст, лет', 'Жасы, жыл'),
    'weight': ('Вес, кг', 'Салмағы, кг'),
    'bought': ('Дата покупки', 'Сатып алған күні'),
    'price': ('Цена покупки, ₸', 'Сатып алу бағасы, ₸'),
    'notes': ('Заметки', 'Жазбалар'),
    'feedGrams': ('Корм для кур, г/гол./сут.', 'Тауық жемі, г/бас/тәулік'),
    'waterMl': ('Вода для кур, мл/гол./сут.', 'Тауық суы, мл/бас/тәулік'),
  };
  final _form = GlobalKey<FormState>();
  late final fieldsInput = {
    for (final key in fields.keys)
      key: TextEditingController(text: widget.animal?[key]?.toString() ?? ''),
  };
  late final photos = rowPhotos(widget.animal ?? {});
  late String? type = widget.animal?['species'] as String?;
  late String? sex = widget.animal?['sex'] as String?;
  late String? health = widget.animal?['health'] as String?;
  late String? stage = widget.animal?['stage'] as String?;
  bool saving = false;

  @override
  void dispose() {
    for (final controller in fieldsInput.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (!_form.currentState!.validate() || saving) return;
    setState(() => saving = true);
    final store = FarmRecords.instance;
    final old = widget.animal;
    final id = old?['id'] as String? ?? store.id();
    final data = {
      for (final e in fieldsInput.entries) e.key: e.value.text.trim(),
    };
    final history = List.of(old?['events'] as List? ?? []);
    if (data['weight']!.isNotEmpty && old?['weight'] != data['weight']) {
      history.insert(0, {
        'type': 'weight',
        'date': todayIso(),
        'notes': data['weight'],
      });
    }
    if (old == null && data['bought']!.isNotEmpty) {
      history.add({
        'type': 'purchase',
        'date': data['bought'],
        'notes': data['price'],
      });
    }
    await saveFarmAction(context, () async {
      await store.update('animals', id, {
        ...?old,
        ...data,
        'species': type,
        'sex': sex,
        'health': health,
        'stage': stage,
        'photos': photos,
        'events': history,
        'ageAt': old != null && old['age'] == data['age']
            ? old['ageAt']
            : todayIso(),
      });
      if (mounted) Navigator.pop(context);
    });
    if (mounted) setState(() => saving = false);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: NeutralFarmPage(
      eager: true,
      title: widget.animal == null
          ? tr('Новое животное', 'Жаңа мал')
          : tr('Изменить карточку', 'Карточканы өзгерту'),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final photo in photos)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: LocalFarmPhoto(path: photo, width: 104, height: 104),
                  ),
                  Positioned(
                    right: 0,
                    top: 0,
                    child: IconButton.filledTonal(
                      tooltip: tr('Убрать фото', 'Суретті алып тастау'),
                      onPressed: () => setState(() => photos.remove(photo)),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ),
                ],
              ),
            if (photos.length < 12)
              OutlinedButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        final photo = await farmPhotoMenu(context);
                        if (photo != null && mounted) {
                          setState(() => photos.add(photo));
                        }
                      },
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(tr('Добавить фото', 'Сурет қосу')),
              ),
          ],
        ),
        const SizedBox(height: 12),
        _choice(tr('Вид животного *', 'Мал түрі *'), type, species, (v) {
          type = v;
          stage = null;
        }, required: true),
        const SizedBox(height: 10),
        for (final (key, labels) in fields.entries.map((e) => (e.key, e.value)))
          if (!['feedGrams', 'waterMl'].contains(key) || type == 'chicken')
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextFormField(
                key: ValueKey('animal-$key'),
                controller: fieldsInput[key],
                maxLines: key == 'notes' ? 3 : 1,
                onChanged: key == 'born' ? (_) => setState(() {}) : null,
                keyboardType:
                    [
                      'age',
                      'price',
                      'weight',
                      'feedGrams',
                      'waterMl',
                    ].contains(key)
                    ? const TextInputType.numberWithOptions(decimal: true)
                    : null,
                decoration: InputDecoration(
                  labelText:
                      '${tr(labels.$1, labels.$2)}${key == 'tag' ? ' *' : ''}',
                  suffixIcon: ['born', 'bought'].contains(key)
                      ? IconButton(
                          icon: const Icon(Icons.calendar_today_outlined),
                          onPressed: () async {
                            final selected = await showDatePicker(
                              context: context,
                              firstDate: DateTime(1970),
                              lastDate: DateTime.now(),
                            );
                            if (selected != null && mounted) {
                              setState(
                                () =>
                                    fieldsInput[key]!.text = todayIso(selected),
                              );
                            }
                          },
                        )
                      : null,
                ),
                validator: (text) {
                  final value = text?.trim() ?? '';
                  if (key == 'tag') {
                    if (value.isEmpty) {
                      return tr(
                        'Укажите номер бирки',
                        'Сырға нөмірін көрсетіңіз',
                      );
                    }
                    final duplicate = FarmRecords.instance
                        .rows('animals')
                        .any(
                          (row) =>
                              row['id'] != widget.animal?['id'] &&
                              (row['tag'] as String? ?? '').toLowerCase() ==
                                  value.toLowerCase(),
                        );
                    if (duplicate) {
                      return tr(
                        'Этот номер уже записан',
                        'Бұл нөмір тіркелген',
                      );
                    }
                  }
                  if (value.isEmpty) return null;
                  if (['born', 'bought'].contains(key)) {
                    final date = DateTime.tryParse(value);
                    if (date == null ||
                        todayIso(date) != value ||
                        date.isAfter(DateTime.now())) {
                      return tr(
                        'Введите дату ГГГГ-ММ-ДД',
                        'Күнді ЖЖЖЖ-АА-КК түрінде енгізіңіз',
                      );
                    }
                  }
                  if ([
                    'age',
                    'price',
                    'weight',
                    'feedGrams',
                    'waterMl',
                  ].contains(key)) {
                    final n = double.tryParse(value.replaceAll(',', '.'));
                    if (n == null || !n.isFinite || n < 0) {
                      return tr(
                        'Введите число от нуля',
                        'Нөлден басталатын сан енгізіңіз',
                      );
                    }
                  }
                  return null;
                },
              ),
            ),
        _choice(tr('Пол', 'Жынысы'), sex, animalSex, (v) {
          sex = v;
          stage = null;
        }),
        if (stagesFor(type).isNotEmpty) ...[
          const SizedBox(height: 10),
          _choice(
            tr('Возрастная категория вручную', 'Жас санатын қолмен таңдау'),
            stage,
            {
              for (final s in stagesFor(type))
                if (sex == null || s.sex.isEmpty || s.sex == sex)
                  s.id: (s.ru, s.kk),
            },
            (v) => stage = v,
          ),
          if (recordedStage({
                'species': type,
                'sex': sex,
                'born': fieldsInput['born']!.text,
              })
              case final suggestion?)
            Text(
              '${tr('По дате рождения', 'Туған күні бойынша')} · ${stageTitle(suggestion)}',
            ),
        ],
        const SizedBox(height: 10),
        _choice(
          tr('Здоровье', 'Денсаулық'),
          health,
          animalHealth,
          (v) => health = v,
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(tr('Сохранить', 'Сақтау')),
        ),
      ],
    ),
  );

  Widget _choice(
    String title,
    String? value,
    Map<String, (String, String)> options,
    ValueChanged<String?> change, {
    bool required = false,
  }) => DropdownButtonFormField<String>(
    key: ValueKey((title, options.containsKey(value) ? value : null)),
    initialValue: options.containsKey(value) ? value : null,
    isExpanded: true,
    decoration: InputDecoration(labelText: title),
    items: [
      if (!required) const DropdownMenuItem(value: '', child: Text('—')),
      for (final key in options.keys)
        DropdownMenuItem(value: key, child: Text(optionName(options, key))),
    ],
    onChanged: (v) => change(v == '' ? null : v),
    validator: (v) =>
        required && v == null ? tr('Выберите вид', 'Түрін таңдаңыз') : null,
  );
}

class AnimalDetails extends StatelessWidget {
  const AnimalDetails({super.key, required this.id, required this.reminder});
  final String id;
  final NewFarmReminder reminder;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([FarmRecords.instance, FarmLocale.settings]),
    builder: (context, _) {
      final matching = FarmRecords.instance
          .rows('animals')
          .where((r) => r['id'] == id);
      if (matching.isEmpty) {
        return NeutralFarmPage(
          title: tr('Карточка животного', 'Мал карточкасы'),
          children: const [],
        );
      }
      final data = matching.first;
      final photos = rowPhotos(data);
      final events = (data['events'] as List? ?? [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
      return NeutralFarmPage(
        title: animalName(data),
        actions: [
          IconButton(
            tooltip: tr('Редактировать', 'Өңдеу'),
            onPressed: () => openAnimalEditor(context, data),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: tr('Удалить', 'Жою'),
            onPressed: () => _delete(context, data),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
        children: [
          if (photos.isNotEmpty)
            SizedBox(
              height: 200,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: photos.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) => ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: LocalFarmPhoto(
                    path: photos[i],
                    width: 244,
                    height: 200,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    optionName(species, data['species']),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  if (!animalActive(data))
                    Text(tr('Выбыло из стада', 'Табыннан шығарылды')),
                  if (recordedStage(data) case final stage?)
                    Text(
                      '${tr('Возрастная категория', 'Жас санаты')} · ${stageTitle(stage)}',
                    ),
                  for (final key in [
                    'tag',
                    'breed',
                    'herd',
                    'born',
                    'weight',
                    'bought',
                    'price',
                    'notes',
                  ])
                    if (data[key] case final String text when text.isNotEmpty)
                      Text(
                        '${tr(_AnimalEditorState.fields[key]!.$1, _AnimalEditorState.fields[key]!.$2)} · $text',
                      ),
                  if (animalAge(data) case final age?)
                    Text(
                      tr(
                        'Возраст: ${shortNumber(age)} лет',
                        'Жасы: ${shortNumber(age)} жыл',
                      ),
                    ),
                  if (data['sex'] != null)
                    Text(optionName(animalSex, data['sex'])),
                  if (data['health'] != null)
                    Text(optionName(animalHealth, data['health'])),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 5,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _ask(context, data),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(tr('Спросить ИИ', 'ЖИ-ден сұрау')),
              ),
              OutlinedButton.icon(
                onPressed: () => _qr(context),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('QR'),
              ),
              OutlinedButton.icon(
                onPressed: () => _reminder(context, data),
                icon: const Icon(Icons.event_available_outlined),
                label: Text(tr('Напомнить об осмотре', 'Тексеруді еске салу')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('История', 'Тарихы')),
            trailing: IconButton(
              onPressed: () => _addEvent(context, data, events),
              icon: const Icon(Icons.add_circle_outline),
              tooltip: tr('Добавить событие', 'Оқиға қосу'),
            ),
          ),
          if (events.isEmpty)
            Text(tr('Событий пока нет.', 'Оқиғалар әлі жоқ.')),
          for (final event in events)
            Card(
              child: ListTile(
                title: Text(optionName(animalEvents, event['type'])),
                subtitle: Text("${event['date']} · ${event['notes']}"),
              ),
            ),
        ],
      );
    },
  );

  Future<void> _delete(BuildContext context, RowData data) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Удалить карточку?', 'Карточканы жою керек пе?')),
        content: Text(animalName(data)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(tr('Отмена', 'Болдырмау')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Удалить', 'Жою')),
          ),
        ],
      ),
    );
    if (yes == true && context.mounted) {
      await saveFarmAction(context, () async {
        await FarmRecords.instance.update('animals', id, null);
        if (context.mounted) Navigator.pop(context);
      });
    }
  }

  void _qr(BuildContext context) => showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(tr('QR карточки', 'Карточканың QR коды')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ColoredBox(
            color: Colors.white,
            child: QrImageView(
              data: 'aqyldy://animal/$id',
              size: 208,
              backgroundColor: Colors.white,
            ),
          ),
          Text(
            tr(
              'Открывает карточку на устройстве, где она сохранена.',
              'Карточка сақталған құрылғыда ашылады.',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: Text(tr('Закрыть', 'Жабу')),
        ),
      ],
    ),
  );

  Future<void> _reminder(BuildContext context, RowData data) async {
    final type = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final t in ['visit', 'vaccine'])
              ListTile(
                title: Text(optionName(animalEvents, t)),
                onTap: () => Navigator.pop(sheet, t),
              ),
          ],
        ),
      ),
    );
    if (type == null || !context.mounted) return;
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: DateUtils.dateOnly(now),
      lastDate: DateTime(now.year + 5),
      initialDate: now,
    );
    if (date != null && context.mounted) {
      await saveFarmAction(context, () async {
        await reminder(optionName(animalEvents, type), animalName(data), date);
        if (context.mounted) {
          farmMessage(
            context,
            tr(
              'Напоминание добавлено в план работ.',
              'Еске салғыш жұмыс жоспарына қосылды.',
            ),
          );
        }
      });
    }
  }

  Future<void> _ask(BuildContext context, RowData row) async {
    final consent = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(
          tr(
            'Передать данные в Gemini?',
            'Деректерді Gemini қызметіне жібересіз бе?',
          ),
        ),
        content: Text(
          tr(
            'В черновик будут добавлены вид, возраст, вес, состояние здоровья и первое фото, если оно есть. Данные отправятся после нажатия «Отправить».',
            'Нобайға түрі, жасы, салмағы, денсаулық күйі және бірінші сурет қосылады. Деректер «Жіберу» түймесін басқанда жіберіледі.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d),
            child: Text(tr('Отмена', 'Болдырмау')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(tr('Согласен', 'Келісемін')),
          ),
        ],
      ),
    );
    if (consent != true || !context.mounted) return;
    final photos = rowPhotos(row);
    final photo = photos.isEmpty
        ? null
        : await File(photos.first)
              .readAsBytes()
              .catchError((Object _) => Uint8List(0));
    if (!context.mounted) return;
    final age = animalAge(row);
    final prompt = [
      optionName(species, row['species']),
      if (age != null)
        tr('Возраст: ${shortNumber(age)} лет', 'Жасы: ${shortNumber(age)} жыл'),
      if ((row['weight'] as String? ?? '').isNotEmpty)
        tr("Вес: ${row['weight']} кг", "Салмағы: ${row['weight']} кг"),
      if (row['health'] != null) optionName(animalHealth, row['health']),
      tr('Вопрос: ', 'Сұрақ: '),
    ].join('\n');
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(tr('Помощник ИИ', 'ЖИ көмекшісі'))),
          body: FarmChat(
            channel: farmNative,
            initialPrompt: prompt,
            initialPhoto: photo != null && photo.isNotEmpty ? photo : null,
          ),
        ),
      ),
    );
  }

  Future<void> _addEvent(
    BuildContext context,
    RowData data,
    List<RowData> events,
  ) async {
    final entry = await showDialog<RowData>(
      context: context,
      builder: (_) => const _AnimalEventDialog(),
    );
    if (entry == null || !context.mounted) return;
    final type = entry['type'];
    await saveFarmAction(
      context,
      () => FarmRecords.instance.update('animals', id, {
        ...data,
        'events': [entry, ...events],
        if (type == 'weight') 'weight': entry['notes'],
        if (type == 'sale' || type == 'exit') 'active': false,
        if (type == 'return') 'active': true,
      }),
    );
  }
}

class _AnimalEventDialog extends StatefulWidget {
  const _AnimalEventDialog();
  @override
  State<_AnimalEventDialog> createState() => _AnimalEventDialogState();
}

class _AnimalEventDialogState extends State<_AnimalEventDialog> {
  String type = 'weight';
  DateTime date = DateTime.now();
  final text = TextEditingController();
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Cобытие', 'Оқиға')),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: type,
              isExpanded: true,
              items: [
                for (final key in animalEvents.keys)
                  DropdownMenuItem(
                    value: key,
                    child: Text(optionName(animalEvents, key)),
                  ),
              ],
              onChanged: (v) => setState(() => type = v!),
            ),
            TextButton.icon(
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(todayIso(date)),
              onPressed: () async {
                final value = await showDatePicker(
                  context: context,
                  firstDate: DateTime(1970),
                  lastDate: DateTime.now(),
                  initialDate: date,
                );
                if (value != null && mounted) setState(() => date = value);
              },
            ),
            TextFormField(
              controller: text,
              decoration: InputDecoration(
                labelText: type == 'weight'
                    ? tr('Вес, кг', 'Салмағы, кг')
                    : tr('Примечание', 'Түсініктеме'),
              ),
              keyboardType: type == 'weight'
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : TextInputType.text,
              validator: (v) =>
                  type == 'weight' && (amount(v) <= 0 || !amount(v).isFinite)
                  ? tr('Введите вес', 'Салмақты енгізіңіз')
                  : null,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('Отмена', 'Болдырмау')),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, {
              'type': type,
              'date': todayIso(date),
              'notes': text.text.trim(),
            });
          }
        },
        child: Text(tr('Сохранить', 'Сақтау')),
      ),
    ],
  );
}
