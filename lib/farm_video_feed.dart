import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import 'farm_local.dart';
import 'farm_market_store.dart';
import 'farm_video_store.dart';

part 'farm_video_editor.dart';

class FarmVideoFeed extends StatefulWidget {
  const FarmVideoFeed({super.key, this.initialId});
  final String? initialId;

  @override
  State<FarmVideoFeed> createState() => _FarmVideoFeedState();
}

class _FarmVideoFeedState extends State<FarmVideoFeed> {
  final store = FarmVideoStore.instance;
  final pages = PageController(keepPage: false);
  final search = TextEditingController();
  List<RowData> rows = [];
  RowData? cursor;
  int current = 0;
  int? category;
  String? owner;
  bool savedOnly = false;
  bool busy = true;
  bool more = true;
  bool offline = false;
  bool failed = false;
  bool suspended = false;
  int generation = 0;
  Timer? networkPoll;
  final availableOffline = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_start());
    networkPoll = Timer.periodic(const Duration(seconds: 8), (_) {
      unawaited(_checkNetwork());
    });
  }

  Future<void> _start() async {
    try {
      await store.local.load();
    } catch (_) {
      // The online feed can still be opened.
    }
    if (mounted) await load(reset: true, initialId: widget.initialId);
  }

  List<RowData> get saved => store.local.rows('favorites');
  List<RowData> get onDevice => store.local.rows('device');

  Future<void> _checkNetwork() async {
    if (busy || !mounted) return;
    try {
      final connected = await farmNative.invokeMethod<bool>('network');
      if (mounted && connected != null && connected == offline) {
        await load(reset: true);
      }
    } catch (_) {
      // Retry on the next check or when the user refreshes.
    }
  }

  Future<void> _showOffline() async {
    final cached = {
      for (final row in [...rows, ...store.local.rows('viewed'), ...saved])
        row['id'] as String: row,
    };
    final playable = <String>{};
    for (final row in cached.values) {
      try {
        final attachments = (row['attachments'] as List).length;
        for (var slot = 0; slot <= attachments; slot++) {
          if (await store.cached(row, slot) != null) {
            playable.add(row['id'] as String);
            break;
          }
        }
      } catch (_) {
        // A stale or unavailable cache entry should not block other clips.
      }
    }
    if (!mounted) return;
    setState(() {
      availableOffline
        ..clear()
        ..addAll(playable);
      rows = cached.values.toList();
      offline = true;
      current = 0;
      generation++;
      more = false;
      failed = false;
    });
  }

  Future<void> load({bool reset = false, String? initialId}) async {
    if (!reset && (busy || !more)) return;
    setState(() {
      busy = true;
      if (reset) {
        current = 0;
        generation++;
        cursor = null;
        rows = store.local.rows('feed');
      }
    });
    try {
      if (await farmNative.invokeMethod<bool>('network') == false) {
        await _showOffline();
        return;
      }
      unawaited(
        store.identity().then<void>((auth) {
          if (mounted) setState(() => owner = auth.owner);
        }, onError: (Object _, StackTrace _) {}),
      );
      RowData? linked;
      if (initialId != null) {
        try {
          linked = await store.post(initialId);
        } catch (_) {
          if (mounted) {
            _message(tr('Публикация недоступна.', 'Жарияланым қолжетімсіз.'));
          }
        }
      }
      final next = await store.page(after: cursor);
      if (!mounted) return;
      final merged = <String, RowData>{
        ?(linked?['id'] as String?): ?linked,
        if (!reset)
          for (final row in rows) row['id'] as String: row,
        for (final row in next) row['id'] as String: row,
      };
      setState(() {
        rows = merged.values.toList();
        cursor = next.isEmpty ? cursor : next.last;
        more = next.length == videoPageSize;
        offline = false;
        failed = false;
        if (reset) {
          current = 0;
          generation++;
        }
      });
      await _cacheFeed();
    } catch (_) {
      if (mounted) {
        setState(() {
          failed = true;
          more = false;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _cacheFeed() =>
      store.local.replaceList('feed', rows.take(60).toList());

  void _message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _perform(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      if (mounted) {
        _message(
          tr(
            'Не удалось выполнить действие. Повторите попытку.',
            'Әрекетті орындау мүмкін болмады. Қайталап көріңіз.',
          ),
        );
      }
    }
  }

  Future<T?> _overlay<T>(Future<T?> Function() show) async {
    setState(() => suspended = true);
    try {
      return await show();
    } finally {
      if (mounted) setState(() => suspended = false);
    }
  }

  void _filter(VoidCallback change) {
    setState(() {
      current = 0;
      generation++;
      change();
    });
  }

  Future<void> _compose([RowData? row]) async {
    final result = await _overlay(
      () => Navigator.of(context).push<RowData>(
        MaterialPageRoute(
          builder: (_) => _VideoEditor(post: row, offline: offline),
        ),
      ),
    );
    if (result == null || !mounted) return;
    _filter(() {
      if (result['deviceOnly'] != true) {
        owner = result['owner'] as String;
        rows = [result, ...rows.where((item) => item['id'] != result['id'])];
      }
      if (row == null) {
        category = null;
        search.clear();
        savedOnly = false;
      }
    });
    if (result['deviceOnly'] == true) {
      _message(
        tr('Видео сохранено на устройстве.', 'Бейне құрылғыға сақталды.'),
      );
      return;
    }
    await _perform(() async {
      await _cacheFeed();
      if (saved.any((item) => item['id'] == result['id'])) {
        await store.local.update('favorites', result['id'] as String, result);
        if (mounted) setState(() {});
      }
    });
  }

  Future<void> _favorite(RowData row, bool favorite) => _perform(() async {
    await store.local.update(
      'favorites',
      row['id'] as String,
      favorite ? null : row,
    );
    if (mounted) {
      if (favorite && savedOnly) {
        _filter(() {});
      } else {
        setState(() {});
      }
    }
  });

  Future<void> _attachments(RowData row) async {
    final names = (row['attachments'] as List).cast<String>();
    await _overlay(
      () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (index, name) in names.indexed)
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: Text(name),
                  onTap: () => _attachment(row, index + 1, name, false),
                  trailing: IconButton(
                    tooltip: tr('Скачать', 'Жүктеп алу'),
                    icon: const Icon(Icons.download_outlined),
                    onPressed: () => _attachment(row, index + 1, name, true),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  bool attachmentBusy = false;

  Future<void> _attachment(RowData row, int slot, String name, bool save) =>
      _perform(() async {
        if (attachmentBusy) return;
        attachmentBusy = true;
        try {
          final file = await store.download(row, slot);
          if (!mounted) return;
          await farmNative.invokeMethod<dynamic>(
            save ? 'videoExport' : 'videoOpen',
            {
              'path': file.path,
              'name': name,
              'mime': videoMime(name, isVideo: false),
            },
          );
        } finally {
          attachmentBusy = false;
        }
      });

  Future<void> _report(RowData row) async {
    var reason = '';
    final result = await _overlay(
      () => showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr('Пожаловаться', 'Шағымдану')),
          content: TextField(
            maxLength: 300,
            maxLines: 3,
            decoration: InputDecoration(labelText: tr('Причина', 'Себеп')),
            onChanged: (value) => reason = value.trim(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('Отмена', 'Бас тарту')),
            ),
            FilledButton(
              onPressed: () {
                if (reason.isNotEmpty) Navigator.pop(context, reason);
              },
              child: Text(tr('Отправить', 'Жіберу')),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    await _perform(() async {
      await store.report(row['id'] as String, result);
      if (mounted) _message(tr('Жалоба отправлена.', 'Шағым жіберілді.'));
    });
  }

  Future<void> _remove(RowData row) async {
    final confirmed = await _overlay(
      () => showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            row['deviceOnly'] == true
                ? tr(
                    'Удалить видео с устройства?',
                    'Бейнені құрылғыдан жою керек пе?',
                  )
                : tr('Удалить публикацию?', 'Жарияланымды жою керек пе?'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('Отмена', 'Бас тарту')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('Удалить', 'Жою')),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _perform(() async {
      await store.remove(row);
      if (!mounted) return;
      _filter(() => rows.removeWhere((item) => item['id'] == row['id']));
      await store.local.update('favorites', row['id'] as String, null);
      await store.local.update('viewed', row['id'] as String, null);
      await _cacheFeed();
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    networkPoll?.cancel();
    search.dispose();
    pages.dispose();
    super.dispose();
  }

  Widget _next() => Center(
    child: busy
        ? const CircularProgressIndicator()
        : TextButton(
            onPressed: load,
            child: Text(tr('Загрузить ещё', 'Тағы жүктеу')),
          ),
  );

  @override
  Widget build(BuildContext context) {
    final covered = ModalRoute.isCurrentOf(context) == false;
    final items = (savedOnly ? saved : [...onDevice, ...rows])
        .where(
          (row) =>
              (!offline ||
                  row['deviceOnly'] == true ||
                  availableOffline.contains(row['id'])) &&
              matchesVideo(row, search.text, category),
        )
        .toList();
    final showMore = more && !savedOnly;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('АгроВидео', 'Агробейне')),
        actions: [
          IconButton(
            tooltip: tr('Избранное', 'Таңдаулылар'),
            icon: Icon(savedOnly ? Icons.bookmark : Icons.bookmark_border),
            onPressed: () => _filter(() => savedOnly = !savedOnly),
          ),
          IconButton(
            tooltip: tr('Обновить', 'Жаңарту'),
            icon: const Icon(Icons.refresh),
            onPressed: busy ? null : () => load(reset: true),
          ),
          IconButton(
            tooltip: tr('Добавить видео', 'Бейне қосу'),
            icon: const Icon(Icons.video_call_outlined),
            onPressed: busy ? null : _compose,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                controller: search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: tr(
                    'Название, описание или категория',
                    'Атауы, сипаттамасы немесе санаты',
                  ),
                ),
                onChanged: (_) => _filter(() {}),
              ),
            ),
            SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              scrollDirection: Axis.horizontal,
              child: Row(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(tr('Все', 'Барлығы')),
                    selected: category == null,
                    onSelected: (_) => _filter(() => category = null),
                  ),
                  for (final (index, label) in videoCategories.indexed)
                    ChoiceChip(
                      label: Text(tr(label.$1, label.$2)),
                      selected: category == index,
                      onSelected: (_) => _filter(() => category = index),
                    ),
                ],
              ),
            ),
            if (offline || failed)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  offline
                      ? tr(
                          'Нет интернета. Доступны сохранённые материалы.',
                          'Интернет жоқ. Сақталған материалдар қолжетімді.',
                        )
                      : tr(
                          'Лента недоступна. Показаны сохранённые данные.',
                          'Таспа қолжетімсіз. Сақталған деректер көрсетілді.',
                        ),
                ),
              ),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: busy
                          ? const CircularProgressIndicator()
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  showMore
                                      ? tr(
                                          'На загруженных страницах совпадений нет',
                                          'Жүктелген беттерде сәйкестік жоқ',
                                        )
                                      : tr(
                                          'Видео не найдены',
                                          'Бейне табылмады',
                                        ),
                                ),
                                if (showMore) _next(),
                              ],
                            ),
                    )
                  : PageView.builder(
                      key: ValueKey(generation),
                      controller: pages,
                      scrollDirection: Axis.vertical,
                      itemCount: items.length + (showMore ? 1 : 0),
                      onPageChanged: (index) {
                        setState(() => current = index);
                        if (index + 2 >= items.length && showMore) {
                          unawaited(load());
                        }
                      },
                      itemBuilder: (context, index) {
                        if (index == items.length) return _next();
                        final row = items[index];
                        final favorite = saved.any(
                          (item) => item['id'] == row['id'],
                        );
                        return _VideoCard(
                          key: ValueKey(row['id']),
                          row: row,
                          active: index == current,
                          suspended: suspended || covered,
                          offline:
                              offline || failed || row['deviceOnly'] == true,
                          favorite: favorite,
                          save: () => _favorite(row, favorite),
                          share: () => _perform(
                            () => farmNative.invokeMethod<void>(
                              'videoShare',
                              "${row['title']}\naqyldy://video/${row['id']}",
                            ),
                          ),
                          attachments: () => _attachments(row),
                          comments: () => _overlay(
                            () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => _Comments(row['id'] as String),
                            ),
                          ),
                          details: () => _overlay(
                            () => showDialog<void>(
                              context: context,
                              builder: (_) => AlertDialog(
                                title: Text(row['title'] as String),
                                content: SingleChildScrollView(
                                  child: Text(row['description'] as String),
                                ),
                              ),
                            ),
                          ),
                          actions: {
                            if (row['deviceOnly'] == true)
                              tr('Удалить', 'Жою'): () => _remove(row)
                            else if (owner != null &&
                                owner == row['owner']) ...{
                              tr('Редактировать', 'Өңдеу'): () => _compose(row),
                              tr('Удалить', 'Жою'): () => _remove(row),
                            } else
                              tr('Пожаловаться', 'Шағымдану'): () =>
                                  _report(row),
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoCard extends StatefulWidget {
  const _VideoCard({
    super.key,
    required this.row,
    required this.active,
    required this.suspended,
    required this.offline,
    required this.favorite,
    required this.save,
    required this.share,
    required this.attachments,
    required this.comments,
    required this.details,
    required this.actions,
  });

  final RowData row;
  final bool active, suspended, offline, favorite;
  final VoidCallback save, share, attachments, comments, details;
  final Map<String, VoidCallback> actions;

  @override
  State<_VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<_VideoCard> with WidgetsBindingObserver {
  final store = FarmVideoStore.instance;
  VideoPlayerController? player;
  int revision = 0;
  bool failed = false, liked = false, likeBusy = false, paused = false;
  bool foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) unawaited(_open());
  }

  @override
  void didUpdateWidget(_VideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active && oldWidget.active) {
      _release();
    } else if (widget.active &&
        (!oldWidget.active || widget.offline != oldWidget.offline)) {
      _release();
      unawaited(_open());
    } else {
      _play();
    }
  }

  void _release() {
    revision++;
    final previous = player;
    player = null;
    if (previous != null) unawaited(previous.dispose());
    paused = false;
  }

  void _play() {
    final controller = player;
    if (controller == null || !controller.value.isInitialized) return;
    final play = widget.active && !widget.suspended && !paused && foreground;
    if (play != controller.value.isPlaying) {
      unawaited(
        (play ? controller.play() : controller.pause()).catchError(
          (Object _) => _playbackError(controller),
        ),
      );
    }
  }

  void _playbackError(VideoPlayerController controller) {
    if (!mounted || player != controller) return;
    _release();
    setState(() => failed = true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    _play();
  }

  Future<void> _open() async {
    final attempt = ++revision;
    failed = false;
    if (!widget.offline) {
      unawaited(
        store.isLiked(widget.row['id'] as String).then<void>((value) {
          if (mounted && revision == attempt && !likeBusy) {
            setState(() => liked = value);
          }
        }, onError: (Object _, StackTrace _) {}),
      );
    }
    try {
      final file = await store.cached(widget.row, 0);
      final remote = file == null && !widget.offline
          ? await store.playback(widget.row)
          : null;
      if (!mounted || revision != attempt) return;
      if (remote == null && file == null) throw StateError('Offline');
      final controller = file != null
          ? VideoPlayerController.file(file)
          : VideoPlayerController.networkUrl(
              remote!.url,
              httpHeaders: remote.headers,
            );
      player = controller;
      await controller.initialize().timeout(const Duration(seconds: 40));
      if (!mounted || revision != attempt) return;
      await controller.setLooping(true);
      if (!mounted || revision != attempt) return;
      controller.addListener(() {
        if (controller.value.hasError) _playbackError(controller);
      });
      setState(() {});
      _play();
      if (file == null) store.cacheViewed(widget.row);
    } catch (_) {
      if (mounted && revision == attempt) {
        _release();
        setState(() => failed = true);
      }
    }
  }

  Future<void> _like() async {
    setState(() => likeBusy = true);
    try {
      await store.like(widget.row['id'] as String, !liked);
      if (mounted) setState(() => liked = !liked);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Не удалось сохранить отметку.',
                'Ұнатуды сақтау мүмкін болмады.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => likeBusy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release();
    super.dispose();
  }

  Widget _picture() {
    final controller = player;
    if (!widget.active) return const SizedBox.shrink();
    if (failed) {
      return TextButton(
        onPressed: () {
          setState(() => failed = false);
          unawaited(_open());
        },
        child: Text(
          tr(
            'Не удалось воспроизвести. Повторить',
            'Ойнату мүмкін болмады. Қайталау',
          ),
          style: const TextStyle(color: Colors.white),
        ),
      );
    }
    if (controller == null || !controller.value.isInitialized) {
      return const CircularProgressIndicator();
    }
    return GestureDetector(
      onTap: () {
        setState(() => paused = !paused);
        _play();
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          AspectRatio(
            aspectRatio: controller.value.aspectRatio,
            child: VideoPlayer(controller),
          ),
          if (paused)
            const Icon(Icons.play_circle, color: Colors.white, size: 56),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = DateTime.fromMillisecondsSinceEpoch(
      widget.row['published'] as int,
    );
    final category = videoCategories[widget.row['category'] as int];
    final hasFiles = (widget.row['attachments'] as List).isNotEmpty;
    final deviceOnly = widget.row['deviceOnly'] == true;
    return ColoredBox(
      color: const Color(0xff112820),
      child: LayoutBuilder(
        builder: (context, limits) => Stack(
          fit: StackFit.expand,
          children: [
            Center(child: _picture()),
            Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: limits.maxHeight * 0.52),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xb3112820), Color(0xff112820)],
                    ),
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          widget.row['title'] as String,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          "${widget.row['author']} · ${todayIso(date)} · ${tr(category.$1, category.$2)}",
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70),
                        ),
                        if (deviceOnly)
                          Text(
                            tr(
                              'Только на этом устройстве',
                              'Тек осы құрылғыда',
                            ),
                            style: const TextStyle(color: Color(0xfff4d58a)),
                          ),
                        if ((widget.row['description'] as String).isNotEmpty)
                          InkWell(
                            onTap: widget.details,
                            child: Text(
                              widget.row['description'] as String,
                              maxLines: limits.maxHeight < 380 ? 1 : 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: IconTheme(
                            data: const IconThemeData(color: Colors.white),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: tr('Нравится', 'Ұнайды'),
                                  onPressed: likeBusy || widget.offline
                                      ? null
                                      : _like,
                                  icon: Icon(
                                    liked
                                        ? Icons.favorite
                                        : Icons.favorite_border,
                                  ),
                                ),
                                IconButton(
                                  tooltip: tr('Комментарии', 'Пікірлер'),
                                  onPressed: widget.offline
                                      ? null
                                      : widget.comments,
                                  icon: const Icon(Icons.chat_bubble_outline),
                                ),
                                IconButton(
                                  tooltip: tr('Избранное', 'Таңдаулылар'),
                                  onPressed: widget.save,
                                  icon: Icon(
                                    widget.favorite
                                        ? Icons.bookmark
                                        : Icons.bookmark_border,
                                  ),
                                ),
                                IconButton(
                                  tooltip: tr('Поделиться', 'Бөлісу'),
                                  onPressed: deviceOnly ? null : widget.share,
                                  icon: const Icon(Icons.share_outlined),
                                ),
                                if (hasFiles)
                                  IconButton(
                                    tooltip: tr('Файлы', 'Файлдар'),
                                    onPressed: widget.attachments,
                                    icon: const Icon(Icons.attach_file),
                                  ),
                                PopupMenuButton<String>(
                                  tooltip: tr('Действия', 'Әрекеттер'),
                                  icon: const Icon(
                                    Icons.more_vert,
                                    color: Colors.white,
                                  ),
                                  onSelected: (action) =>
                                      widget.actions[action]!(),
                                  itemBuilder: (_) => [
                                    for (final label in widget.actions.keys)
                                      PopupMenuItem(
                                        value: label,
                                        child: Text(label),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
