import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'farm_local.dart';
import 'farm_market_store.dart';
import 'farm_poultry.dart' show poultryTitle;

final _poultryWords = RegExp(
  r'(?:^|[^а-яёәғқңөұүһі])(?:куриц|куроч|куры|курин|цыпл|несуш|петух|бройлер|индей|индюк|утк|утят|гус[ьися]|гусят|перепел|тауық|мекиен|әтеш|балапан|күркетауық|үйрек|қаздар|қазы?[\s,.;!)]|бөдене|құс[\s,.;!)])',
);

class FarmMarket extends StatefulWidget {
  const FarmMarket({super.key, this.poultry = false});
  final bool poultry;

  @override
  State<FarmMarket> createState() => _FarmMarketState();
}

class _FarmMarketState extends State<FarmMarket> {
  final store = MarketStore();
  bool loading = true;
  bool offline = false;
  bool localError = false;
  bool busy = false;
  int tab = 0;
  int sort = 0;
  String search = '';
  late bool poultry = widget.poultry;
  MarketFilters filters = const MarketFilters();
  Future<void>? inFlightRefresh;

  @override
  void initState() {
    super.initState();
    unawaited(refresh());
  }

  Future<void> refresh() => inFlightRefresh ??= _refresh();

  Future<void> _refresh() async {
    setState(() => loading = true);
    try {
      await store.local.load();
      localError = false;
      await store.refreshFeed();
      offline = false;
    } catch (_) {
      localError = !store.local.loaded;
      offline = true;
    } finally {
      inFlightRefresh = null;
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> refreshAfterWrite() async {
    await inFlightRefresh;
    if (mounted) await refresh();
  }

  Future<void> change(
    Future<void> Function() action, {
    bool sync = false,
  }) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted && sync) await refreshAfterWrite();
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          sync
              ? tr(
                  'Сервер недоступен. Повторите действие позже.',
                  'Сервер қолжетімсіз. Әрекетті кейін қайталаңыз.',
                )
              : tr(
                  'Не удалось сохранить данные.',
                  'Деректерді сақтау мүмкін болмады.',
                ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit([RowData? row]) async {
    if (busy) return;
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _MarketEditor(store: store, row: row),
      ),
    );
    if (published != null && mounted) {
      setState(() => tab = 2);
      if (published) unawaited(refreshAfterWrite());
    }
  }

  Future<void> delete(RowData row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(tr('Удалить объявление?', 'Хабарландыру жойылсын ба?')),
        content: Text(row['title'] as String? ?? ''),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(tr('Отмена', 'Бас тарту')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(tr('Удалить', 'Жою')),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await change(
        () => store.remove(row),
        sync: row['published'] != null || row['attempted'] == true,
      );
    }
  }

  List<RowData> get visible {
    if (tab == 2) return store.own;
    final query = search.trim().toLowerCase();
    final source = tab == 1 ? store.savedFavorites : store.cached;
    final rows = source.where((row) {
      final text = '${row['title']} ${row['description']}'.toLowerCase();
      return text.contains(query) &&
          filters.matches(row) &&
          (!poultry || _poultryWords.hasMatch('$text '));
    }).toList();
    return rows..sort((a, b) {
      final date = (b['published'] as int).compareTo(a['published'] as int);
      if (sort == 0) return date;
      if (sort == 1) return -date;
      final price = (a['price'] as num).compareTo(b['price'] as num);
      return price == 0
          ? date
          : sort == 2
          ? price
          : -price;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store.local,
    builder: (context, _) {
      final rows = visible;
      final favorites = store.favorites;
      final active = tab == 1 && !offline && !loading
          ? {for (final row in store.cached) row['id']}
          : null;
      return PopScope(
        canPop: !busy,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('АгроМаркет'),
            actions: [
              IconButton(
                tooltip: tr('Обновить', 'Жаңарту'),
                onPressed: loading ? null : refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: busy || !store.local.loaded ? null : edit,
            icon: const Icon(Icons.add),
            label: Text(tr('Продать товар', 'Тауар сату')),
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        for (final (index, label) in [
                          (0, tr('Товары', 'Тауарлар')),
                          (1, tr('Избранное', 'Таңдаулылар')),
                          (2, tr('Мои объявления', 'Менің хабарландыруларым')),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: tab == index,
                            onSelected: (_) => setState(() => tab = index),
                          ),
                        if (tab != 2)
                          FilterChip(
                            label: Text(poultryTitle),
                            selected: poultry,
                            tooltip: tr(
                              'По словам в объявлении',
                              'Хабарландырудағы сөздер бойынша',
                            ),
                            onSelected: (value) =>
                                setState(() => poultry = value),
                          ),
                      ],
                    ),
                  ),
                  if (tab != 2)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              initialValue: search,
                              onChanged: (value) =>
                                  setState(() => search = value),
                              decoration: InputDecoration(
                                prefixIcon: const Icon(Icons.search),
                                hintText: tr('Поиск товаров', 'Тауар іздеу'),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: tr('Фильтры', 'Сүзгілер'),
                            icon: Icon(
                              filters.active
                                  ? Icons.filter_alt
                                  : Icons.filter_alt_outlined,
                            ),
                            onPressed: () async {
                              final next = await showDialog<MarketFilters>(
                                context: context,
                                builder: (_) => _FiltersDialog(filters),
                              );
                              if (next != null && mounted) {
                                setState(() => filters = next);
                              }
                            },
                          ),
                          PopupMenuButton<int>(
                            tooltip: tr('Сортировка', 'Сұрыптау'),
                            icon: const Icon(Icons.sort),
                            initialValue: sort,
                            onSelected: (value) => setState(() => sort = value),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 0,
                                child: Text(
                                  tr('Сначала новые', 'Алдымен жаңалары'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 1,
                                child: Text(
                                  tr('Сначала старые', 'Алдымен ескілері'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 2,
                                child: Text(
                                  tr('Сначала дешёвые', 'Алдымен арзандары'),
                                ),
                              ),
                              PopupMenuItem(
                                value: 3,
                                child: Text(
                                  tr('Сначала дорогие', 'Алдымен қымбаттары'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  if (loading || busy) const LinearProgressIndicator(),
                  if (localError || (offline && tab != 2))
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        localError
                            ? tr(
                                'Локальное хранилище недоступно.',
                                'Жергілікті жад қолжетімсіз.',
                              )
                            : tr(
                                'Сервер недоступен. Показаны сохранённые товары.',
                                'Сервер қолжетімсіз. Сақталған тауарлар көрсетіледі.',
                              ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  Expanded(
                    child: rows.isEmpty
                        ? Center(
                            child: loading
                                ? null
                                : Text(
                                    tab == 2
                                        ? tr(
                                            'У вас пока нет объявлений',
                                            'Сізде әзірге хабарландыру жоқ',
                                          )
                                        : tr(
                                            'Товары не найдены',
                                            'Тауарлар табылмады',
                                          ),
                                  ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 94),
                            itemCount: rows.length,
                            itemBuilder: (context, index) {
                              final row = rows[index];
                              final available =
                                  active?.contains(row['id']) ?? true;
                              return tab == 2
                                  ? ownCard(row)
                                  : _MarketCard(
                                      key: ValueKey(row['id']),
                                      row: row,
                                      store: store,
                                      favorite: favorites.contains(row['id']),
                                      available: available,
                                      onFavorite: busy
                                          ? null
                                          : () => change(
                                              () => store.favorite(row),
                                            ),
                                      onOpen: !available
                                          ? null
                                          : () => Navigator.of(context)
                                                .push<void>(
                                                  MaterialPageRoute(
                                                    builder: (_) =>
                                                        _MarketDetail(
                                                          row,
                                                          store,
                                                        ),
                                                  ),
                                                ),
                                    );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget ownCard(RowData row) {
    final sold = row['sold'] == true;
    final published = row['published'] != null;
    final dirty = row['dirty'] == true;
    final status = sold
        ? tr('Продано', 'Сатылды')
        : !published
        ? tr('Черновик', 'Нобай')
        : dirty
        ? tr('Есть неопубликованные правки', 'Жарияланбаған өзгерістер бар')
        : tr('Опубликовано', 'Жарияланды');
    return Card(
      child: ListTile(
        title: Text(
          (row['title'] as String).isEmpty
              ? tr('Без названия', 'Атаусыз')
              : row['title'] as String,
        ),
        subtitle: Text(status),
        onTap: busy ? null : () => edit(row),
        trailing: PopupMenuButton<String>(
          enabled: !busy,
          onSelected: (action) {
            switch (action) {
              case 'edit':
                edit(row);
              case 'publish':
                if (row['valid'] != true) {
                  edit(row);
                } else {
                  change(() => store.publish(row, republish: sold), sync: true);
                }
              case 'sold':
                change(() => store.markSold(row), sync: true);
              case 'delete':
                delete(row);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(
              value: 'edit',
              child: Text(tr('Редактировать', 'Өңдеу')),
            ),
            if (!published || dirty || sold)
              PopupMenuItem(
                value: 'publish',
                child: Text(
                  sold
                      ? tr('Опубликовать повторно', 'Қайта жариялау')
                      : tr('Опубликовать', 'Жариялау'),
                ),
              ),
            if (published && !sold)
              PopupMenuItem(
                value: 'sold',
                child: Text(tr('Отметить проданным', 'Сатылды деп белгілеу')),
              ),
            PopupMenuItem(value: 'delete', child: Text(tr('Удалить', 'Жою'))),
          ],
        ),
      ),
    );
  }
}

class MarketFilters {
  const MarketFilters({this.category, this.min, this.max, this.place = ''});

  final int? category;
  final double? min;
  final double? max;
  final String place;

  bool get active =>
      category != null || min != null || max != null || place.isNotEmpty;

  bool matches(RowData row) {
    final price = row['price'] as num;
    return (category == null || row['category'] == category) &&
        (min == null || price >= min!) &&
        (max == null || price <= max!) &&
        (row['location'] as String).toLowerCase().contains(place.toLowerCase());
  }
}

double? _decimal(String value) {
  final number = double.tryParse(value.trim().replaceAll(',', '.'));
  return number != null && number.isFinite ? number : null;
}

class _FiltersDialog extends StatefulWidget {
  const _FiltersDialog(this.initial);
  final MarketFilters initial;

  @override
  State<_FiltersDialog> createState() => _FiltersDialogState();
}

class _FiltersDialogState extends State<_FiltersDialog> {
  final form = GlobalKey<FormState>();
  late int category = widget.initial.category ?? -1;
  late final min = TextEditingController(text: widget.initial.min?.toString());
  late final max = TextEditingController(text: widget.initial.max?.toString());
  late final place = TextEditingController(text: widget.initial.place);

  @override
  void dispose() {
    min.dispose();
    max.dispose();
    place.dispose();
    super.dispose();
  }

  String? validatePrice(String? value) {
    if (value!.trim().isEmpty) return null;
    final number = _decimal(value);
    if (number == null || number < 0) {
      return tr('Введите цену', 'Бағаны енгізіңіз');
    }
    final low = _decimal(min.text);
    final high = _decimal(max.text);
    if (low != null && high != null && low > high) {
      return tr(
        'Цена от выше цены до',
        'Ең төменгі баға ең жоғарғы бағадан артық',
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Фильтры', 'Сүзгілер')),
    scrollable: true,
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _choice(
            tr('Категория', 'Санат'),
            category,
            marketCategories,
            (value) => category = value,
            all: true,
          ),
          TextFormField(
            controller: min,
            decoration: InputDecoration(
              labelText: tr('Цена от, ₸', 'Бағасы кемінде, ₸'),
            ),
            keyboardType: TextInputType.number,
            validator: validatePrice,
          ),
          TextFormField(
            controller: max,
            decoration: InputDecoration(
              labelText: tr('Цена до, ₸', 'Бағасы ең көбі, ₸'),
            ),
            keyboardType: TextInputType.number,
            validator: validatePrice,
          ),
          TextFormField(
            controller: place,
            decoration: InputDecoration(
              labelText: tr('Населённый пункт', 'Елді мекен'),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, const MarketFilters()),
        child: Text(tr('Сбросить', 'Тазарту')),
      ),
      FilledButton(
        onPressed: () {
          if (!form.currentState!.validate()) return;
          Navigator.pop(
            context,
            MarketFilters(
              category: category < 0 ? null : category,
              min: _decimal(min.text),
              max: _decimal(max.text),
              place: place.text.trim(),
            ),
          );
        },
        child: Text(tr('Применить', 'Қолдану')),
      ),
    ],
  );
}

Widget _choice(
  String label,
  int? initial,
  List<(String, String)> items,
  ValueChanged<int> onChanged, {
  bool all = false,
}) => DropdownButtonFormField<int>(
  initialValue: initial,
  isExpanded: true,
  decoration: InputDecoration(labelText: label),
  items: [
    if (all)
      DropdownMenuItem(
        value: -1,
        child: Text(tr('Все категории', 'Барлық санаттар')),
      ),
    for (var i = 0; i < items.length; i++)
      DropdownMenuItem(
        value: i,
        child: Text(marketLabel(items[i]), overflow: TextOverflow.ellipsis),
      ),
  ],
  onChanged: (value) => onChanged(value!),
  validator: (value) =>
      value == null ? tr('Выберите значение', 'Мәнді таңдаңыз') : null,
);

String _price(BuildContext context, RowData row) =>
    '${MaterialLocalizations.of(context).formatDecimal(row['price'] as int)} ₸';

String _date(BuildContext context, RowData row) =>
    MaterialLocalizations.of(context).formatCompactDate(
      DateTime.fromMillisecondsSinceEpoch(row['published'] as int),
    );

class _MarketImage extends StatefulWidget {
  const _MarketImage(this.store, this.row, this.index, {required this.height});
  final MarketStore store;
  final RowData row;
  final int index;
  final double height;

  @override
  State<_MarketImage> createState() => _MarketImageState();
}

class _MarketImageState extends State<_MarketImage> {
  late Future<String?> image = widget.store.photo(widget.row, widget.index);

  @override
  void didUpdateWidget(covariant _MarketImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.row['revision'] != widget.row['revision'] ||
        oldWidget.row['id'] != widget.row['id'] ||
        oldWidget.index != widget.index) {
      image = widget.store.photo(widget.row, widget.index);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: widget.height,
    child: FutureBuilder(
      future: image,
      builder: (context, snapshot) => snapshot.data != null
          ? LocalFarmPhoto(
              path: snapshot.data!,
              height: widget.height,
              width: double.infinity,
            )
          : ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Center(
                child: IconButton(
                  tooltip: tr('Загрузить фото', 'Фотоны жүктеу'),
                  onPressed: snapshot.connectionState == ConnectionState.done
                      ? () => setState(
                          () => image = widget.store.photo(
                            widget.row,
                            widget.index,
                          ),
                        )
                      : null,
                  icon: const Icon(Icons.image_outlined, size: 34),
                ),
              ),
            ),
    ),
  );
}

class _MarketCard extends StatelessWidget {
  const _MarketCard({
    super.key,
    required this.row,
    required this.store,
    required this.favorite,
    required this.available,
    required this.onFavorite,
    required this.onOpen,
  });
  final RowData row;
  final MarketStore store;
  final bool favorite;
  final bool available;
  final VoidCallback? onFavorite;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 14),
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _MarketImage(store, row, 0, height: 190),
            ListTile(
              title: Text(
                row['title'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _price(context, row),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('${row['location']} · ${_date(context, row)}'),
                  if (!available)
                    Text(
                      tr('Объявление недоступно', 'Хабарландыру қолжетімсіз'),
                    ),
                ],
              ),
              trailing: IconButton(
                tooltip: favorite
                    ? tr('Убрать из избранного', 'Таңдаулылардан алып тастау')
                    : tr('В избранное', 'Таңдаулыларға қосу'),
                onPressed: onFavorite,
                icon: Icon(
                  favorite ? Icons.favorite : Icons.favorite_border,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarketDetail extends StatelessWidget {
  const _MarketDetail(this.row, this.store);
  final RowData row;
  final MarketStore store;

  Future<void> contact(BuildContext context, {bool whatsapp = false}) async {
    final phone = row['phone'] as String;
    try {
      await farmNative.invokeMethod<void>(
        whatsapp ? 'open' : 'dial',
        whatsapp ? 'https://wa.me/${phone.substring(1)}' : phone,
      );
    } catch (_) {
      if (context.mounted) {
        farmMessage(
          context,
          tr(
            'Не удалось открыть приложение связи.',
            'Байланыс қолданбасын ашу мүмкін болмады.',
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(row['title'] as String)),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SizedBox(
              height: 270,
              child: PageView.builder(
                itemCount: row['photoCount'] as int,
                itemBuilder: (_, i) => Stack(
                  alignment: Alignment.bottomRight,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: _MarketImage(store, row, i, height: 270),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: Chip(
                        label: Text('${i + 1} / ${row['photoCount']}'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              row['title'] as String,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            Text(
              _price(context, row),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            Text('${row['location']} · ${_date(context, row)}'),
            Text(marketLabel(marketCategories[row['category'] as int])),
            Text(
              '${row['quantity']} ${marketLabel(marketUnits[row['unit'] as int])}',
            ),
            const SizedBox(height: 12),
            Text(row['description'] as String),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                Chip(
                  label: Text(
                    row['delivery'] == true
                        ? tr('Есть доставка', 'Жеткізу бар')
                        : tr('Самовывоз', 'Өзі алып кету'),
                  ),
                ),
                Chip(
                  label: Text(
                    row['bargain'] == true
                        ? tr('Возможен торг', 'Бағасы келісімді')
                        : tr('Фиксированная цена', 'Бағасы бекітілген'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SelectableText(row['phone'] as String),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => contact(context),
                  icon: const Icon(Icons.call),
                  label: Text(tr('Позвонить', 'Қоңырау шалу')),
                ),
                OutlinedButton.icon(
                  onPressed: () => contact(context, whatsapp: true),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('WhatsApp'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _MarketEditor extends StatefulWidget {
  const _MarketEditor({required this.store, this.row});
  final MarketStore store;
  final RowData? row;

  @override
  State<_MarketEditor> createState() => _MarketEditorState();
}

class _MarketEditorState extends State<_MarketEditor> {
  final form = GlobalKey<FormState>();
  late final original = widget.row ?? <String, dynamic>{};
  late final id = original['id'] as String? ?? marketId();
  late final title = _controller('title');
  late final description = _controller('description');
  late final price = _controller('price');
  late final quantity = _controller('quantity');
  late final location = _controller('location');
  late final phone = _controller('phone');
  late final photos = [...marketPhotos(original)];
  late int? category = original['category'] as int?;
  late int? unit = original['unit'] as int?;
  late bool delivery = original['delivery'] == true;
  late bool bargain = original['bargain'] == true;
  bool busy = false;
  bool draftSaved = false;

  TextEditingController _controller(String key) =>
      TextEditingController(text: original[key]?.toString());

  @override
  void dispose() {
    for (final controller in [
      title,
      description,
      price,
      quantity,
      location,
      phone,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> pick(String source) async {
    setState(() => busy = true);
    try {
      final images = await farmNative.invokeListMethod<Uint8List>(source);
      if (images == null || !mounted) return;
      for (final bytes in images.take(marketPhotoLimit - photos.length)) {
        final path = await farmNative.invokeMethod<String>('photoSave', bytes);
        if (path == null) throw StateError('Photo was not saved');
        if (mounted) setState(() => photos.add(path));
      }
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr('Не удалось добавить фото.', 'Фотоны қосу мүмкін болмады.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  int? get parsedPrice => int.tryParse(price.text.trim());

  bool get valid {
    final cost = parsedPrice;
    final qty = _decimal(quantity.text);
    return title.text.trim().isNotEmpty &&
        description.text.trim().isNotEmpty &&
        location.text.trim().isNotEmpty &&
        cost != null &&
        cost > 0 &&
        cost <= 1000000000000 &&
        qty != null &&
        qty > 0 &&
        qty <= 1000000000 &&
        marketPhone(phone.text.trim()) != null &&
        category != null &&
        unit != null &&
        photos.isNotEmpty;
  }

  Future<void> save({required bool publish}) async {
    if (publish) {
      final formValid = form.currentState!.validate();
      if (photos.isEmpty) {
        farmMessage(
          context,
          tr('Добавьте хотя бы одно фото.', 'Кемінде бір фото қосыңыз.'),
        );
      }
      if (!formValid || !valid) return;
    }
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    final row = <String, dynamic>{
      ...original,
      'id': id,
      'title': title.text.trim(),
      'description': description.text.trim(),
      'category': category,
      'price': parsedPrice ?? price.text.trim(),
      'quantity': _decimal(quantity.text) ?? quantity.text.trim(),
      'unit': unit,
      'location': location.text.trim(),
      'phone': marketPhone(phone.text.trim()) ?? phone.text.trim(),
      'delivery': delivery,
      'bargain': bargain,
      'photos': List<String>.of(photos),
      'valid': valid,
      'dirty': true,
    };
    try {
      await widget.store.save(row);
      draftSaved = true;
      if (publish) {
        await widget.store.publish(row, republish: row['sold'] == true);
      }
      if (mounted) {
        farmMessage(
          context,
          publish
              ? tr('Объявление опубликовано.', 'Хабарландыру жарияланды.')
              : tr('Черновик сохранён.', 'Нобай сақталды.'),
        );
        Navigator.pop(context, publish);
      }
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          draftSaved && publish
              ? tr(
                  'Черновик сохранён. Повторите публикацию при подключении.',
                  'Нобай сақталды. Байланыс болғанда қайта жариялаңыз.',
                )
              : tr(
                  'Не удалось сохранить черновик.',
                  'Нобайды сақтау мүмкін болмады.',
                ),
        );
        if (draftSaved && publish) Navigator.pop(context, false);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    TextEditingController controller,
    String label,
    int limit, {
    TextInputType? keyboard,
    int lines = 1,
    String? Function(String)? validate,
  }) => TextFormField(
    controller: controller,
    enabled: !busy,
    maxLength: limit,
    minLines: lines,
    maxLines: lines == 1 ? 1 : 6,
    keyboardType: keyboard,
    decoration: InputDecoration(labelText: label, counterText: ''),
    validator: (value) {
      final text = value!.trim();
      if (text.isEmpty) return tr('Заполните поле', 'Өрісті толтырыңыз');
      return validate?.call(text);
    },
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          widget.row == null
              ? tr('Продать товар', 'Тауар сату')
              : tr('Редактировать объявление', 'Хабарландыруды өңдеу'),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Form(
            key: form,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.all(16),
              children: [
                if (busy) const LinearProgressIndicator(),
                Text(
                  tr(
                    'Фотографии (${photos.length}/$marketPhotoLimit)',
                    'Фотолар (${photos.length}/$marketPhotoLimit)',
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                if (photos.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final path in photos)
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: LocalFarmPhoto(
                                  path: path,
                                  width: 96,
                                  height: 96,
                                ),
                              ),
                              Positioned(
                                right: 0,
                                child: IconButton.filledTonal(
                                  tooltip: tr('Убрать фото', 'Фотоны өшіру'),
                                  onPressed: busy
                                      ? null
                                      : () =>
                                            setState(() => photos.remove(path)),
                                  icon: const Icon(Icons.close, size: 18),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                if (photos.length < marketPhotoLimit)
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => pick('marketGallery'),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: Text(tr('Галерея', 'Галерея')),
                      ),
                      OutlinedButton.icon(
                        onPressed: busy ? null : () => pick('marketCamera'),
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: Text(tr('Камера', 'Камера')),
                      ),
                    ],
                  ),
                const SizedBox(height: 12),
                for (final input in [
                  field(title, tr('Название товара', 'Тауар атауы'), 100),
                  _choice(
                    tr('Категория', 'Санат'),
                    category,
                    marketCategories,
                    (value) => category = value,
                  ),
                  field(
                    description,
                    tr('Описание', 'Сипаттама'),
                    3000,
                    lines: 3,
                  ),
                  field(
                    price,
                    tr('Цена, ₸', 'Бағасы, ₸'),
                    13,
                    keyboard: TextInputType.number,
                    validate: (_) {
                      final cost = parsedPrice;
                      return cost == null || cost <= 0 || cost > 1000000000000
                          ? tr(
                              'Введите целую цену от 1 ₸',
                              'Бағаны 1 ₸ бастап бүтін санмен енгізіңіз',
                            )
                          : null;
                    },
                  ),
                  field(
                    quantity,
                    tr('Количество', 'Мөлшері'),
                    16,
                    keyboard: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validate: (text) {
                      final qty = _decimal(text);
                      return qty == null || qty <= 0 || qty > 1000000000
                          ? tr(
                              'Введите количество больше нуля',
                              'Нөлден үлкен мөлшерді енгізіңіз',
                            )
                          : null;
                    },
                  ),
                  _choice(
                    tr('Единица измерения', 'Өлшем бірлігі'),
                    unit,
                    marketUnits,
                    (value) => unit = value,
                  ),
                  field(location, tr('Населённый пункт', 'Елді мекен'), 100),
                  field(
                    phone,
                    tr('Номер телефона продавца', 'Сатушының телефон нөмірі'),
                    24,
                    keyboard: TextInputType.phone,
                    validate: (text) => marketPhone(text) == null
                        ? tr(
                            'Проверьте номер телефона',
                            'Телефон нөмірін тексеріңіз',
                          )
                        : null,
                  ),
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: IgnorePointer(ignoring: busy, child: input),
                  ),
                SwitchListTile(
                  title: Text(
                    tr('Возможна доставка', 'Жеткізу мүмкіндігі бар'),
                  ),
                  value: delivery,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => delivery = value),
                ),
                SwitchListTile(
                  title: Text(tr('Возможен торг', 'Бағасы келісімді')),
                  value: bargain,
                  onChanged: busy
                      ? null
                      : (value) => setState(() => bargain = value),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: busy ? null : () => save(publish: true),
                      icon: const Icon(Icons.publish),
                      label: Text(tr('Опубликовать', 'Жариялау')),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : () => save(publish: false),
                      child: Text(tr('Сохранить черновик', 'Нобайды сақтау')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
