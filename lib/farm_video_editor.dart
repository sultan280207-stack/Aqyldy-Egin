part of 'farm_video_feed.dart';

class _VideoEditor extends StatefulWidget {
  const _VideoEditor({this.post, required this.offline});
  final RowData? post;
  final bool offline;

  @override
  State<_VideoEditor> createState() => _VideoEditorState();
}

class _VideoEditorState extends State<_VideoEditor> {
  final store = FarmVideoStore.instance;
  final keyForm = GlobalKey<FormState>();
  final id = marketId();
  late final author = TextEditingController(
    text: widget.post?['author'] as String?,
  );
  late final title = TextEditingController(
    text: widget.post?['title'] as String?,
  );
  late final description = TextEditingController(
    text: widget.post?['description'] as String?,
  );
  late int category = widget.post?['category'] as int? ?? 0;
  VideoImport? video;
  final files = <VideoImport>[];
  bool busy = false;
  double? progress;
  String? error;
  bool get editing => widget.post != null;

  Future<void> pick(String method) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final item = await VideoImport.pick(method);
      if (item == null) return;
      if (!mounted) {
        await item.discard();
      } else if (method == 'videoAttach') {
        files.add(item);
      } else {
        discard(video);
        video = item;
      }
    } catch (_) {
      if (mounted) {
        error = tr(
          'Не удалось импортировать файл. Проверьте формат и размер.',
          'Файлды импорттау мүмкін болмады. Пішімі мен көлемін тексеріңіз.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit({required bool publish}) async {
    if (!keyForm.currentState!.validate()) return;
    final selected = video;
    if (!editing && selected == null) {
      setState(() => error = tr('Выберите видео.', 'Бейнені таңдаңыз.'));
      return;
    }
    setState(() {
      busy = true;
      error = null;
      progress = publish ? 0 : null;
    });
    try {
      final row = editing
          ? await store.edit(
              widget.post!,
              title.text.trim(),
              description.text.trim(),
              author.text.trim(),
              category,
            )
          : !publish
          ? await store.saveOnDevice(
              id: id,
              title: title.text.trim(),
              description: description.text.trim(),
              author: author.text.trim(),
              category: category,
              video: selected!,
              attachments: files,
            )
          : await store.publish(
              id: id,
              title: title.text.trim(),
              description: description.text.trim(),
              author: author.text.trim(),
              category: category,
              video: selected!,
              attachments: files,
              progress: (value) {
                if (mounted &&
                    (progress == null ||
                        value - progress! >= 0.01 ||
                        value == 1)) {
                  setState(() => progress = value);
                }
              },
            );
      if (mounted) Navigator.pop(context, row);
    } catch (_) {
      if (mounted) {
        error = publish || editing
            ? tr(
                'Не удалось сохранить публикацию. Проверьте сеть и настройки видеохранилища.',
                'Жарияланымды сақтау мүмкін болмады. Желіні және бейне қоймасының баптауларын тексеріңіз.',
              )
            : tr(
                'Не удалось сохранить видео. Проверьте свободное место.',
                'Бейнені сақтау мүмкін болмады. Бос орынды тексеріңіз.',
              );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          progress = null;
        });
      }
    }
  }

  void discard(VideoImport? item) {
    if (item != null) unawaited(item.discard().catchError((Object _) {}));
  }

  @override
  void dispose() {
    author.dispose();
    title.dispose();
    description.dispose();
    for (final item in [video, ...files]) {
      discard(item);
    }
    super.dispose();
  }

  Widget input(
    TextEditingController controller,
    String label,
    int max, {
    int lines = 1,
    bool mandatory = true,
  }) => TextFormField(
    controller: controller,
    enabled: !busy,
    maxLength: max,
    maxLines: lines,
    decoration: InputDecoration(labelText: label),
    validator: (value) => mandatory && value!.trim().isEmpty
        ? tr('Заполните поле', 'Өрісті толтырыңыз')
        : null,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: Text(
          editing
              ? tr('Редактировать публикацию', 'Жарияланымды өңдеу')
              : tr('Новое видео', 'Жаңа бейне'),
        ),
      ),
      body: SafeArea(
        child: Form(
          key: keyForm,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              input(author, tr('Имя автора', 'Автордың аты'), 60),
              input(title, tr('Название', 'Атауы'), 100),
              input(
                description,
                tr('Описание', 'Сипаттамасы'),
                1200,
                lines: 4,
                mandatory: false,
              ),
              DropdownButtonFormField<int>(
                initialValue: category,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: tr('Категория', 'Санат'),
                ),
                items: [
                  for (final (index, label) in videoCategories.indexed)
                    DropdownMenuItem(
                      value: index,
                      child: Text(
                        tr(label.$1, label.$2),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: busy
                    ? null
                    : (value) => setState(() => category = value!),
              ),
              if (!editing) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => pick('videoPick'),
                      icon: const Icon(Icons.video_library_outlined),
                      label: Text(tr('Галерея', 'Галерея')),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => pick('videoRecord'),
                      icon: const Icon(Icons.videocam_outlined),
                      label: Text(tr('Камера', 'Камера')),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy || files.length >= 3
                          ? null
                          : () => pick('videoAttach'),
                      icon: const Icon(Icons.attach_file),
                      label: Text(tr('Прикрепить файл', 'Файл тіркеу')),
                    ),
                  ],
                ),
                if (video != null)
                  ListTile(
                    leading: const Icon(Icons.movie_outlined),
                    title: Text(video!.name),
                  ),
                for (final item in files)
                  ListTile(
                    title: Text(item.name),
                    trailing: IconButton(
                      tooltip: tr('Убрать файл', 'Файлды алып тастау'),
                      onPressed: busy
                          ? null
                          : () {
                              setState(() => files.remove(item));
                              discard(item);
                            },
                      icon: const Icon(Icons.close),
                    ),
                  ),
                Text(
                  tr(
                    'MP4 или MOV до 48 МБ. До трёх вложений по 12 МБ.',
                    'MP4 немесе MOV, 48 МБ дейін. Әрқайсысы 12 МБ дейін үш тіркеме.',
                  ),
                ),
              ],
              if (busy) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: progress == 1 ? null : progress),
                if (progress case final value?)
                  Text(
                    value >= 1
                        ? tr(
                            'Сохранение публикации…',
                            'Жарияланым сақталып жатыр…',
                          )
                        : '${(value * 100).round()}%',
                  ),
              ],
              if (error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              if (!editing)
                OutlinedButton(
                  onPressed: busy ? null : () => submit(publish: false),
                  child: Text(
                    tr('Сохранить на устройстве', 'Құрылғыға сақтау'),
                  ),
                ),
              if (editing || !widget.offline)
                FilledButton(
                  onPressed: busy ? null : () => submit(publish: !editing),
                  child: Text(
                    editing
                        ? tr('Сохранить', 'Сақтау')
                        : tr('Опубликовать для всех', 'Барлығына жариялау'),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Comments extends StatefulWidget {
  const _Comments(this.id);
  final String id;

  @override
  State<_Comments> createState() => _CommentsState();
}

class _CommentsState extends State<_Comments> {
  final store = FarmVideoStore.instance;
  final author = TextEditingController();
  final comment = TextEditingController();
  late Future<List<RowData>> rows = store.comments(widget.id);
  bool sending = false;
  bool error = false;

  Future<void> _send() async {
    if (author.text.trim().isEmpty || comment.text.trim().isEmpty) {
      setState(() => error = true);
      return;
    }
    setState(() {
      sending = true;
      error = false;
    });
    try {
      await store.comment(widget.id, author.text.trim(), comment.text.trim());
      if (mounted) {
        comment.clear();
        rows = store.comments(widget.id);
      }
    } catch (_) {
      if (mounted) error = true;
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  void dispose() {
    author.dispose();
    comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.viewInsetsOf(context).bottom + 12,
      ),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.5,
        child: Column(
          children: [
            Text(
              tr('Комментарии', 'Пікірлер'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Expanded(
              child: FutureBuilder(
                future: rows,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        tr('Комментарии недоступны.', 'Пікірлер қолжетімсіз.'),
                      ),
                    );
                  }
                  final data = snapshot.data;
                  if (data == null) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (data.isEmpty) {
                    return Center(
                      child: Text(
                        tr('Комментариев пока нет.', 'Әзірге пікірлер жоқ.'),
                      ),
                    );
                  }
                  return ListView.builder(
                    itemCount: data.length,
                    itemBuilder: (_, index) {
                      final row = data[index];
                      return ListTile(
                        title: Text(row['author'] as String),
                        subtitle: Text(row['text'] as String),
                      );
                    },
                  );
                },
              ),
            ),
            if (error)
              Text(
                tr(
                  'Проверьте имя, текст и подключение.',
                  'Атты, мәтінді және интернетті тексеріңіз.',
                ),
              ),
            TextField(
              controller: author,
              maxLength: 60,
              enabled: !sending,
              decoration: InputDecoration(
                labelText: tr('Ваше имя', 'Атыңыз'),
                counterText: '',
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: comment,
                    maxLength: 500,
                    enabled: !sending,
                    decoration: InputDecoration(
                      labelText: tr('Комментарий', 'Пікір'),
                      counterText: '',
                    ),
                  ),
                ),
                IconButton(
                  onPressed: sending ? null : _send,
                  tooltip: tr('Отправить', 'Жіберу'),
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
