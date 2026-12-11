import 'package:flutter/material.dart';

import 'farm_livestock.dart';
import 'farm_local.dart';

const contactTypes = {
  'notes': ('Заметки', 'Жазбалар'),
  'buyer': ('Покупатели', 'Сатып алушылар'),
  'supplier': ('Поставщики кормов', 'Азық жеткізушілері'),
  'seller': ('Продавцы скота', 'Мал сатушылар'),
  'driver': ('Водители и доставка', 'Жүргізушілер және жеткізу'),
  'vet': ('Ветеринары', 'Ветеринарлар'),
  'tractor': ('Трактористы', 'Тракторшылар'),
  'mechanic': ('Механики', 'Механиктер'),
};

Future<void> noteFromAi(BuildContext context, String answer) =>
    saveFarmAction(context, () async {
      final store = FarmRecords.instance;
      await store.load();
      await store.update('contacts', store.id(), {
        'name': tr('Ответ помощника ИИ', 'ЖИ көмекшісінің жауабы'),
        'category': 'notes',
        'notes': answer,
        'date': todayIso(),
      });
      if (context.mounted) {
        farmMessage(
          context,
          tr('Ответ сохранён в заметках.', 'Жауап жазбаларға сақталды.'),
        );
      }
    });

class NotesPage extends StatefulWidget {
  const NotesPage({super.key, required this.reminder});
  final NewFarmReminder reminder;
  @override
  State<NotesPage> createState() => _NotesPageState();
}

class _NotesPageState extends State<NotesPage> {
  final store = FarmRecords.instance;
  String search = '';
  String type = '';
  bool starred = false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final items = store
          .rows('contacts')
          .where(
            (r) =>
                (type.isEmpty || type == r['category']) &&
                (!starred || r['star'] == true) &&
                ['name', 'phone', 'notes', 'address'].any(
                  (k) => (r[k]?.toString() ?? '').toLowerCase().contains(
                    search.toLowerCase(),
                  ),
                ),
          )
          .toList();
      return NeutralFarmPage(
        title: tr('Заметки и контакты', 'Жазбалар мен байланыстар'),
        actions: [
          IconButton(
            tooltip: tr('Новая запись', 'Жаңа жазба'),
            onPressed: () => _edit(),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
        children: [
          TextField(
            onChanged: (v) => setState(() => search = v.trim()),
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: tr('Поиск', 'Іздеу'),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: type,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Категория', 'Санат')),
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(tr('Все записи', 'Барлық жазба')),
              ),
              for (final k in contactTypes.keys)
                DropdownMenuItem(
                  value: k,
                  child: Text(optionName(contactTypes, k)),
                ),
            ],
            onChanged: (v) => setState(() => type = v!),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilterChip(
              label: Text(tr('Избранное', 'Таңдаулы')),
              selected: starred,
              onSelected: (v) => setState(() => starred = v),
            ),
          ),
          if (items.isEmpty)
            Text(
              tr(
                'Нет записей. Нажмите +, чтобы добавить.',
                'Жазбалар жоқ. Қосу үшін + түймесін басыңыз.',
              ),
            ),
          for (final row in items)
            Card(
              child: ExpansionTile(
                title: Text(row['name'] as String),
                subtitle: Text(optionName(contactTypes, row['category'])),
                trailing: IconButton(
                  icon: Icon(
                    row['star'] == true ? Icons.star : Icons.star_border,
                  ),
                  tooltip: tr('Избранное', 'Таңдаулы'),
                  onPressed: () => saveFarmAction(
                    context,
                    () => store.update('contacts', row['id'] as String, {
                      ...row,
                      'star': row['star'] != true,
                    }),
                  ),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  for (final key in [
                    'phone',
                    'address',
                    'price',
                    'meeting',
                    'notes',
                  ])
                    if (row[key] case final String value when value.isNotEmpty)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(value),
                        subtitle: Text(optionName(_fields, key)),
                        trailing: key == 'phone'
                            ? IconButton(
                                tooltip: tr('Позвонить', 'Қоңырау шалу'),
                                icon: const Icon(Icons.call_outlined),
                                onPressed: () async {
                                  try {
                                    await farmNative.invokeMethod<void>(
                                      'dial',
                                      value,
                                    );
                                  } catch (_) {
                                    if (context.mounted) {
                                      farmMessage(
                                        context,
                                        tr(
                                          'Не удалось открыть набор номера.',
                                          'Нөмір тергіш ашылмады.',
                                        ),
                                      );
                                    }
                                  }
                                },
                              )
                            : null,
                      ),
                  Wrap(
                    spacing: 6,
                    children: [
                      TextButton.icon(
                        onPressed: () => _edit(row),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(tr('Изменить', 'Өңдеу')),
                      ),
                      TextButton.icon(
                        onPressed: () => _schedule(row),
                        icon: const Icon(Icons.event_outlined),
                        label: Text(tr('Напомнить', 'Еске салу')),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          if (await confirmFarmDelete(context) &&
                              context.mounted) {
                            await saveFarmAction(
                              context,
                              () => store.update(
                                'contacts',
                                row['id'] as String,
                                null,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.delete_outline),
                        label: Text(tr('Удалить', 'Жою')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );

  static const _fields = {
    'name': ('Имя или название', 'Аты немесе атауы'),
    'phone': ('Телефон', 'Телефон'),
    'price': ('Стоимость товара или услуги', 'Тауар не қызмет бағасы'),
    'address': ('Адрес', 'Мекенжай'),
    'meeting': ('Дата встречи или доставки', 'Кездесу немесе жеткізу күні'),
    'notes': ('Заметки', 'Жазбалар'),
  };

  Future<void> _edit([RowData? row]) async {
    final result = await farmEditor(
      context,
      title: tr('Запись фермера', 'Фермер жазбасы'),
      fields: _fields,
      old: row,
      requiredKeys: {'name'},
      categories: contactTypes,
    );
    if (result == null || !mounted) return;
    await saveFarmAction(
      context,
      () =>
          store.update('contacts', row?['id'] as String? ?? store.id(), result),
    );
  }

  Future<void> _schedule(RowData row) async {
    final now = DateUtils.dateOnly(DateTime.now());
    final result = await farmEditor(
      context,
      title: tr('Новое напоминание', 'Жаңа еске салғыш'),
      fields: const {
        'title': (
          'Встреча, доставка или оплата',
          'Кездесу, жеткізу немесе төлем',
        ),
      },
      requiredKeys: {'title'},
    );
    if (result == null || !mounted) return;
    final preferred = DateTime.tryParse(row['meeting'] as String? ?? '');
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 5),
      initialDate:
          preferred != null &&
              !preferred.isBefore(now) &&
              preferred.isBefore(DateTime(now.year + 5))
          ? preferred
          : now,
    );
    if (date != null && mounted) {
      await saveFarmAction(
        context,
        () => widget.reminder(
          result['title'] as String,
          row['name'] as String,
          date,
        ),
      );
    }
  }
}

Future<bool> confirmFarmDelete(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('Удалить запись?', 'Жазбаны жою керек пе?')),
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
    ) ==
    true;

Future<RowData?> farmEditor(
  BuildContext context, {
  required String title,
  required Map<String, (String, String)> fields,
  RowData? old,
  Set<String> requiredKeys = const {},
  Set<String> numericKeys = const {},
  Set<String> dateKeys = const {},
  Map<String, (String, String)>? categories,
}) => showDialog<RowData>(
  context: context,
  builder: (_) => _Editor(
    title: title,
    fields: fields,
    old: old,
    requiredKeys: requiredKeys,
    numericKeys: numericKeys,
    dateKeys: dateKeys,
    categories: categories,
  ),
);

class _Editor extends StatefulWidget {
  const _Editor({
    required this.title,
    required this.fields,
    this.old,
    required this.requiredKeys,
    required this.numericKeys,
    required this.dateKeys,
    this.categories,
  });
  final String title;
  final Map<String, (String, String)> fields;
  final RowData? old;
  final Set<String> requiredKeys, numericKeys, dateKeys;
  final Map<String, (String, String)>? categories;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final form = GlobalKey<FormState>();
  late final fields = {
    for (final k in widget.fields.keys)
      k: TextEditingController(text: widget.old?[k]?.toString() ?? ''),
  };
  late String? category =
      widget.old?['category'] as String? ?? widget.categories?.keys.first;

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.categories case final choices?)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DropdownButtonFormField<String>(
                  initialValue: category,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('Категория', 'Санат'),
                  ),
                  items: [
                    for (final k in choices.keys)
                      DropdownMenuItem(
                        value: k,
                        child: Text(optionName(choices, k)),
                      ),
                  ],
                  onChanged: (v) => category = v,
                ),
              ),
            for (final e in widget.fields.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextFormField(
                  controller: fields[e.key],
                  maxLines: e.key == 'notes' ? 3 : 1,
                  keyboardType: widget.numericKeys.contains(e.key)
                      ? const TextInputType.numberWithOptions(decimal: true)
                      : e.key == 'phone'
                      ? TextInputType.phone
                      : null,
                  decoration: InputDecoration(
                    labelText: tr(e.value.$1, e.value.$2),
                    suffixIcon: widget.dateKeys.contains(e.key)
                        ? IconButton(
                            icon: const Icon(Icons.calendar_today_outlined),
                            onPressed: () async {
                              final now = DateTime.now();
                              final date = await showDatePicker(
                                context: context,
                                firstDate: DateTime(1970),
                                lastDate: DateTime(now.year + 20),
                                initialDate: now,
                              );
                              if (date != null && mounted) {
                                fields[e.key]!.text = todayIso(date);
                              }
                            },
                          )
                        : null,
                  ),
                  validator: (value) {
                    final v = value?.trim() ?? '';
                    if (v.isEmpty) {
                      return widget.requiredKeys.contains(e.key)
                          ? tr('Заполните поле', 'Жолды толтырыңыз')
                          : null;
                    }
                    if (widget.numericKeys.contains(e.key)) {
                      final n = double.tryParse(v.replaceAll(',', '.'));
                      if (n == null || !n.isFinite || n < 0) {
                        return tr(
                          'Введите число от нуля',
                          'Нөлден басталатын сан енгізіңіз',
                        );
                      }
                    }
                    if (widget.dateKeys.contains(e.key)) {
                      final d = DateTime.tryParse(v);
                      if (d == null || todayIso(d) != v) {
                        return tr(
                          'Формат даты: ГГГГ-ММ-ДД',
                          'Күн пішімі: ЖЖЖЖ-АА-КК',
                        );
                      }
                    }
                    return null;
                  },
                ),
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
              ...?widget.old,
              for (final e in fields.entries) e.key: e.value.text.trim(),
              if (category != null) 'category': category,
            });
          }
        },
        child: Text(tr('Сохранить', 'Сақтау')),
      ),
    ],
  );
}
