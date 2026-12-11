import 'package:flutter/material.dart';

import 'farm_calculators.dart';
import 'farm_livestock.dart';
import 'farm_local.dart';
import 'farm_notes.dart';
import 'farm_winter.dart';

const resources = {
  ...feeds,
  'fuel': ('Топливо', 'Жанармай'),
  'seed': ('Семена', 'Тұқым'),
  'equipment': ('Запчасти', 'Қосалқы бөлшектер'),
  'other': ('Другое', 'Басқа'),
};

double resourceBalance(RowData row) =>
    (row['moves'] as List? ?? []).fold<double>(
      0,
      (n, m) => n + amount(m['qty']) * (m['kind'] == 'out' ? -1 : 1),
    );

Map<String, double> feedStock(Iterable<RowData> rows, {double hay = 0}) => {
  for (final kind in feeds.keys)
    kind: rows
        .where(
          (r) =>
              r['category'] == kind &&
              r['unit'] == 'kg' &&
              ((r['expires'] as String? ?? '').isEmpty ||
                  (r['expires'] as String).compareTo(todayIso()) >= 0),
        )
        .fold(kind == 'hay' ? hay : 0.0, (n, r) => n + resourceBalance(r)),
};

class InventoryPage extends StatefulWidget {
  const InventoryPage({
    super.key,
    required this.legacy,
    required this.openWinter,
  });
  final VoidCallback legacy, openWinter;
  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  final store = FarmRecords.instance;
  String category = '';
  static const fields = {
    'name': ('Название ресурса', 'Ресурс атауы'),
    'location': ('Место хранения', 'Сақтау орны'),
    'minimum': ('Минимальный остаток', 'Ең аз қалдық'),
    'price': ('Цена за единицу, ₸', 'Бірлік бағасы, ₸'),
    'expires': ('Годен до', 'Жарамдылық мерзімі'),
  };
  static const units = {
    'kg': ('кг', 'кг'),
    'l': ('л', 'л'),
    'piece': ('шт.', 'дана'),
  };

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final rows = store
          .rows('inventory')
          .where((r) => category.isEmpty || r['category'] == category)
          .toList();
      return NeutralFarmPage(
        title: tr('Склад ресурсов', 'Ресурс қоймасы'),
        actions: [
          IconButton(
            tooltip: tr('Добавить ресурс', 'Ресурс қосу'),
            onPressed: () => edit(),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
        children: [
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: widget.legacy,
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(tr('Исходный склад', 'Бастапқы қойма')),
              ),
              TextButton.icon(
                onPressed: widget.openWinter,
                icon: const Icon(Icons.ac_unit),
                label: Text(tr('План зимовки', 'Қыстату жоспары')),
              ),
            ],
          ),
          DropdownButtonFormField<String>(
            initialValue: category,
            isExpanded: true,
            decoration: InputDecoration(labelText: tr('Категория', 'Санат')),
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(tr('Все ресурсы', 'Барлық ресурс')),
              ),
              for (final k in resources.keys)
                DropdownMenuItem(
                  value: k,
                  child: Text(optionName(resources, k)),
                ),
            ],
            onChanged: (v) => setState(() => category = v!),
          ),
          const SizedBox(height: 10),
          if (rows.isEmpty)
            Text(
              tr(
                'Добавьте ресурс и запишите первое поступление.',
                'Ресурсты қосып, алғашқы кірісті жазыңыз.',
              ),
            ),
          for (final r in rows)
            Card(
              child: ExpansionTile(
                leading: rowPhotos(r).isEmpty
                    ? const Icon(Icons.warehouse_outlined)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: LocalFarmPhoto(
                          path: rowPhotos(r).first,
                          width: 48,
                          height: 48,
                        ),
                      ),
                title: Text(r['name'] as String),
                subtitle: Text(
                  '${optionName(resources, r['category'])} · ${shortNumber(resourceBalance(r))} ${optionName(units, r['unit'])}',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  if (resourceBalance(r) < amount(r['minimum']))
                    Text(
                      tr(
                        'Остаток ниже минимума',
                        'Қалдық ең аз деңгейден төмен',
                      ),
                    ),
                  if ((r['expires'] as String? ?? '').isNotEmpty)
                    Text(
                      tr(
                        "Годен до: ${r['expires']}",
                        "Жарамды: ${r['expires']}",
                      ),
                    ),
                  if ((r['expires'] as String? ?? '').isNotEmpty &&
                      (r['expires'] as String).compareTo(todayIso()) < 0)
                    Text(tr('Срок годности истёк', 'Жарамдылық мерзімі өтті')),
                  if ((r['location'] as String? ?? '').isNotEmpty)
                    Text(r['location'] as String),
                  if ((r['price'] as String? ?? '').isNotEmpty)
                    Text('${r['price']} ₸ / ${optionName(units, r['unit'])}'),
                  Wrap(
                    spacing: 6,
                    children: [
                      TextButton.icon(
                        onPressed: () => move(r, 'in'),
                        icon: const Icon(Icons.add),
                        label: Text(tr('Поступление', 'Кіріс')),
                      ),
                      TextButton.icon(
                        onPressed: () => move(r, 'out'),
                        icon: const Icon(Icons.remove),
                        label: Text(tr('Расход', 'Шығыс')),
                      ),
                      TextButton.icon(
                        onPressed: () => edit(r),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(tr('Изменить', 'Өңдеу')),
                      ),
                      TextButton.icon(
                        onPressed: () => photo(r),
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: Text(tr('Фото', 'Сурет')),
                      ),
                      if (r['bales'] is num)
                        TextButton.icon(
                          icon: const Icon(Icons.calculate_outlined),
                          label: Text(
                            tr('Пересчитать рулоны', 'Орамды қайта есептеу'),
                          ),
                          onPressed: () => Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => CalculatorsPage(
                                initialBales: amount(r['bales']),
                                initialWeight: amount(r['baleWeight']),
                              ),
                            ),
                          ),
                        ),
                      IconButton(
                        tooltip: tr('Удалить', 'Жою'),
                        onPressed: () async {
                          if (await confirmFarmDelete(context) &&
                              context.mounted) {
                            await saveFarmAction(
                              context,
                              () => store.update(
                                'inventory',
                                r['id'] as String,
                                null,
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ),
                  for (final m in r['moves'] as List? ?? [])
                    ListTile(
                      dense: true,
                      title: Text(
                        "${m['kind'] == 'out' ? '−' : '+'}${m['qty']} ${optionName(units, r['unit'])} · ${m['date']}",
                      ),
                      subtitle: Text(m['notes']?.toString() ?? ''),
                    ),
                ],
              ),
            ),
        ],
      );
    },
  );

  Future<void> edit([RowData? row]) async {
    final data = await farmEditor(
      context,
      title: tr('Ресурс', 'Ресурс'),
      fields: fields,
      old: row,
      categories: resources,
      requiredKeys: {'name'},
      numericKeys: {'price', 'minimum'},
      dateKeys: {'expires'},
    );
    if (data == null || !mounted) return;
    final unit =
        row?['unit'] as String? ??
        (feeds.containsKey(data['category']) || data['category'] == 'seed'
            ? 'kg'
            : data['category'] == 'fuel'
            ? 'l'
            : await showModalBottomSheet<String>(
                context: context,
                builder: (sheet) => SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final k in units.keys)
                        ListTile(
                          title: Text(optionName(units, k)),
                          onTap: () => Navigator.pop(sheet, k),
                        ),
                    ],
                  ),
                ),
              ));
    if (unit == null || !mounted) return;
    await saveFarmAction(
      context,
      () => store.update('inventory', row?['id'] as String? ?? store.id(), {
        ...data,
        'unit': unit,
      }),
    );
  }

  Future<void> move(RowData row, String kind) async {
    final data = await farmEditor(
      context,
      title: kind == 'in' ? tr('Поступление', 'Кіріс') : tr('Расход', 'Шығыс'),
      fields: const {
        'qty': ('Количество', 'Мөлшері'),
        'notes': ('Примечание', 'Түсініктеме'),
      },
      requiredKeys: {'qty'},
      numericKeys: {'qty'},
    );
    if (data == null || !mounted) return;
    final q = amount(data['qty']);
    if (q <= 0 || (kind == 'out' && q > resourceBalance(row))) {
      farmMessage(
        context,
        tr(
          'Укажите положительное количество в пределах остатка.',
          'Қалдықтан аспайтын оң мөлшер енгізіңіз.',
        ),
      );
      return;
    }
    await saveFarmAction(
      context,
      () => store.update('inventory', row['id'] as String, {
        ...row,
        'moves': [
          {'qty': q, 'kind': kind, 'date': todayIso(), 'notes': data['notes']},
          ...row['moves'] as List? ?? [],
        ],
      }),
    );
  }

  Future<void> photo(RowData row) async {
    final path = await farmPhotoMenu(context);
    if (path != null && mounted) {
      await saveFarmAction(
        context,
        () => store.update('inventory', row['id'] as String, {
          ...row,
          'photos': [path],
        }),
      );
    }
  }
}
