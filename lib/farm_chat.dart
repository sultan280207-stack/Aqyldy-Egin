import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'gemini_api.dart';
import 'farm_local.dart';
import 'farm_notes.dart' show noteFromAi;

class FarmChat extends StatefulWidget {
  const FarmChat({
    super.key,
    required this.channel,
    this.initialPrompt,
    this.initialPhoto,
  });
  final MethodChannel channel;
  final String? initialPrompt;
  final Uint8List? initialPhoto;

  @override
  State<FarmChat> createState() => _FarmChatState();
}

class _FarmChatState extends State<FarmChat> {
  late final _input = TextEditingController(text: widget.initialPrompt);
  final _scroll = ScrollController();
  final _history = <ChatMessage>[];
  late Uint8List? _photo = widget.initialPhoto;
  String get _language => tr('Русский', 'Қазақша');
  String? _error;
  bool _busy = false;
  bool _picking = false;
  bool _needsKey = false;
  Timer? _cooldown;
  bool get _sharedHistory =>
      widget.initialPrompt == null && widget.initialPhoto == null;

  @override
  void initState() {
    super.initState();
    if (_sharedHistory) _restoreHistory();
  }

  Future<void> _restoreHistory() async {
    try {
      final store = FarmRecords.instance;
      await store.load();
      if (!mounted || _history.isNotEmpty || _busy) return;
      final list = store.settings('ai_chat')['messages'] as List? ?? [];
      setState(() {
        for (final entry in list.whereType<Map>()) {
          final role = entry['role'];
          final text = entry['text'];
          if ((role == 'model' || role == 'user') && text is String) {
            _history.add(ChatMessage(role as String, text));
          }
        }
      });
    } catch (_) {}
  }

  Future<void> _saveHistory() async {
    if (!_sharedHistory) return;
    try {
      await FarmRecords.instance.replace('ai_chat', {
        'messages': [
          for (final item in _history) {'role': item.role, 'text': item.text},
        ],
      });
    } catch (_) {
      if (mounted) {
        farmMessage(
          context,
          tr(
            'Историю чата не удалось сохранить.',
            'Чат тарихын сақтау мүмкін болмады.',
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _cooldown?.cancel();
    super.dispose();
  }

  Future<void> _attach(String source) async {
    setState(() => _picking = true);
    try {
      final image = await widget.channel.invokeMethod<Uint8List>(source);
      if (!mounted || image == null) return;
      if (image.isEmpty || image.length > 2 * 1024 * 1024) {
        setState(
          () => _error = tr(
            'Выберите фото JPEG или PNG размером до 2 МБ.',
            'Көлемі 2 МБ-қа дейінгі JPEG немесе PNG суретін таңдаңыз.',
          ),
        );
        return;
      }
      setState(() {
        _photo = image;
        _error = null;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tr(
            'Не удалось открыть фото. Попробуйте камеру или другое изображение.',
            'Сурет ашылмады. Камераны немесе басқа суретті қолданып көріңіз.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _settings() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => AiSettings(channel: widget.channel)),
    );
    if (mounted) {
      setState(() {
        _needsKey = false;
        _error = null;
      });
    }
  }

  Future<void> _send() async {
    final typed = _input.text.trim();
    final photo = _photo;
    if (_busy ||
        _picking ||
        (_cooldown?.isActive ?? false) ||
        (typed.isEmpty && photo == null)) {
      return;
    }
    final question = typed.isEmpty
        ? (_language == 'Қазақша'
              ? 'Суретті талдап, не көріп тұрғаныңды айт.'
              : 'Проанализируй фото и опиши, что на нём видно.')
        : typed;
    final user = ChatMessage('user', question, photo);
    setState(() {
      _busy = true;
      _needsKey = false;
      _error = null;
    });
    try {
      final key = await widget.channel.invokeMethod<String>('aiRead');
      if (!mounted) return;
      if (key == null) {
        setState(() {
          _needsKey = true;
          _error = tr(
            'Сохраните ключ Gemini в настройках ИИ.',
            'Gemini кілтін ЖИ баптауларында сақтаңыз.',
          );
        });
        return;
      }
      final contextStart = (_history.length - 12).clamp(0, _history.length);
      final answer = await const GeminiApi().respond(key, [
        ..._history.skip(contextStart),
        user,
      ], _language);
      if (!mounted) return;
      setState(() {
        _history.addAll([user, ChatMessage('model', answer)]);
        if (_history.length > 40) _history.removeRange(0, 2);
        _input.clear();
        _photo = null;
      });
      unawaited(_saveHistory());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          );
        }
      });
    } on GeminiFailure catch (error) {
      if (!mounted) return;
      setState(() => _error = _geminiText(error.message));
      final delay = error.retryAfter;
      if (delay != null) {
        _cooldown?.cancel();
        _cooldown = Timer(delay, () {
          if (mounted) setState(() {});
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = tr(
            'Не удалось отправить запрос. Проверьте настройки ИИ.',
            'Сұрау жіберілмеді. ЖИ баптауларын тексеріңіз.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(label: Text(_language)),
                  TextButton.icon(
                    onPressed: _busy ? null : _settings,
                    icon: const Icon(Icons.settings_outlined),
                    label: Text(tr('Настройки ИИ', 'ЖИ баптаулары')),
                  ),
                  IconButton(
                    tooltip: tr('Очистить диалог', 'Сөйлесуді тазалау'),
                    onPressed: _busy || _history.isEmpty
                        ? null
                        : () {
                            setState(_history.clear);
                            _saveHistory();
                          },
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.all(14),
                children: [
                  if (_history.isEmpty)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('Помощник хозяйства', 'Шаруашылық көмекшісі'),
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr(
                                'Задайте вопрос или приложите фото животного, растения, сена, пастбища или техники.',
                                'Сұрақ қойыңыз немесе мал, өсімдік, шөп, жайылым не техника суретін қосыңыз.',
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              tr(
                                'При отправке Gemini получает текст, снимок и недавний контекст диалога. Для ответа нужен интернет.',
                                'Жібергенде Gemini мәтінді, суретті және соңғы сөйлесу мәнмәтінін алады. Жауап үшін интернет қажет.',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  for (final item in _history)
                    Align(
                      alignment: item.role == 'user'
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Card(
                        color: item.role == 'user'
                            ? colors.primaryContainer
                            : colors.surface,
                        child: Padding(
                          padding: const EdgeInsets.all(13),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item.role == 'user'
                                    ? tr('Вы', 'Сіз')
                                    : 'Ақылды Егін',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              if (item.photo case final image?)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Image.memory(
                                    image,
                                    height: 130,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              SelectableText(item.text),
                              if (item.role == 'model')
                                TextButton.icon(
                                  onPressed: () =>
                                      noteFromAi(context, item.text),
                                  icon: const Icon(Icons.bookmark_add_outlined),
                                  label: Text(
                                    tr(
                                      'Сохранить в заметки',
                                      'Жазбаларға сақтау',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_busy)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: LinearProgressIndicator(),
                    ),
                  if (_error case final error?)
                    Card(
                      color: colors.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              error,
                              style: TextStyle(color: colors.onErrorContainer),
                            ),
                            if (_needsKey)
                              TextButton(
                                onPressed: _settings,
                                child: Text(
                                  tr(
                                    'Открыть настройки ИИ',
                                    'ЖИ баптауларын ашу',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_photo case final image?)
                    Row(
                      children: [
                        Image.memory(
                          image,
                          height: 62,
                          width: 72,
                          fit: BoxFit.cover,
                        ),
                        IconButton(
                          tooltip: tr('Убрать фото', 'Суретті алып тастау'),
                          onPressed: _busy
                              ? null
                              : () => setState(() => _photo = null),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  TextField(
                    controller: _input,
                    readOnly: _busy,
                    maxLength: 4000,
                    minLines: 1,
                    maxLines: 3,
                    decoration: InputDecoration(
                      hintText: tr('Напишите вопрос', 'Сұрақ жазыңыз'),
                      counterText: '',
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        tooltip: tr('Фото из галереи', 'Галереядағы сурет'),
                        onPressed: _busy || _picking
                            ? null
                            : () => _attach('photo'),
                        icon: const Icon(Icons.photo_library_outlined),
                      ),
                      IconButton(
                        tooltip: tr('Снять фото', 'Суретке түсіру'),
                        onPressed: _busy || _picking
                            ? null
                            : () => _attach('camera'),
                        icon: const Icon(Icons.photo_camera_outlined),
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed:
                            _busy || _picking || (_cooldown?.isActive ?? false)
                            ? null
                            : _send,
                        icon: const Icon(Icons.send_outlined),
                        label: Text(tr('Отправить', 'Жіберу')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AiSettings extends StatefulWidget {
  const AiSettings({super.key, required this.channel});
  final MethodChannel channel;

  @override
  State<AiSettings> createState() => _AiSettingsState();
}

class _AiSettingsState extends State<AiSettings> {
  final _keyInput = TextEditingController();
  bool _hide = true;
  bool _working = true;
  bool _saved = false;
  bool? _connected;
  String _status = tr('Загрузка настроек', 'Баптаулар жүктелуде');
  Timer? _cooldown;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _keyInput.dispose();
    _cooldown?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final key = await widget.channel.invokeMethod<String>('aiRead');
      if (!mounted) return;
      _keyInput.text = key ?? '';
      setState(() {
        _saved = key != null;
        _status = _saved
            ? tr(
                'Ключ сохранён. Подключение не проверено.',
                'Кілт сақталды. Байланыс тексерілмеді.',
              )
            : tr('Введите ключ Gemini API.', 'Gemini API кілтін енгізіңіз.');
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _status = tr(
            'Не удалось прочитать защищённое хранилище. Введите и сохраните ключ заново.',
            'Қорғалған қойманы оқу мүмкін болмады. Кілтті қайта енгізіп сақтаңыз.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _save() async {
    final key = _keyInput.text.trim();
    if (key.isEmpty || key.contains(RegExp(r'\s'))) {
      setState(
        () => _status = tr(
          'Введите ключ Gemini API без пробелов.',
          'Gemini API кілтін бос орынсыз енгізіңіз.',
        ),
      );
      return;
    }
    setState(() => _working = true);
    try {
      if (await widget.channel.invokeMethod<bool>('aiSave', key) != true) {
        throw StateError('Save failed');
      }
      if (!mounted) return;
      _keyInput.text = key;
      setState(() {
        _saved = true;
        _connected = null;
        _status = tr(
          'Ключ сохранён. Проверьте подключение.',
          'Кілт сақталды. Байланысты тексеріңіз.',
        );
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _connected = false;
          _status = tr(
            'Не удалось сохранить ключ в Android Keystore.',
            'Кілтті Android Keystore қоймасына сақтау мүмкін болмады.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _delete() async {
    setState(() => _working = true);
    try {
      if (await widget.channel.invokeMethod<bool>('aiDelete') != true) {
        throw StateError('Delete failed');
      }
      if (!mounted) return;
      _keyInput.clear();
      setState(() {
        _saved = false;
        _connected = null;
        _hide = true;
        _status = tr('Ключ удалён.', 'Кілт жойылды.');
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _connected = false;
          _status = tr(
            'Не удалось удалить ключ.',
            'Кілтті жою мүмкін болмады.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _verify() async {
    final key = _keyInput.text.trim();
    if (key.isEmpty || key.contains(RegExp(r'\s'))) {
      setState(
        () => _status = tr(
          'Введите ключ Gemini API без пробелов.',
          'Gemini API кілтін бос орынсыз енгізіңіз.',
        ),
      );
      return;
    }
    setState(() {
      _working = true;
      _connected = null;
      _status = tr(
        'Проверяем доступ к Gemini…',
        'Gemini қызметіне қосылым тексерілуде…',
      );
    });
    try {
      await const GeminiApi().respond(key, [
        const ChatMessage('user', 'Ответь одним словом: готово.'),
      ], 'Русский');
      if (mounted) {
        setState(() {
          _connected = true;
          _status = tr('Подключение работает.', 'Байланыс жұмыс істейді.');
        });
      }
    } on GeminiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _connected = false;
        _status = _geminiText(failure.message);
      });
      final delay = failure.retryAfter;
      if (delay != null) {
        _cooldown?.cancel();
        _cooldown = Timer(delay, () {
          if (mounted) setState(() {});
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _connected = false;
          _status = tr(
            'Не удалось проверить подключение.',
            'Байланысты тексеру мүмкін болмады.',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Настройки ИИ', 'ЖИ баптаулары'))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Gemini 3.5 Flash-Lite',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                tr(
                  'Для бесплатной работы используйте ключ проекта Google AI Studio без подключённого биллинга. Тариф и квоты определяются проектом ключа.',
                  'Тегін қолдану үшін төлем қосылмаған Google AI Studio жобасының кілтін пайдаланыңыз. Тариф пен квота жобаға байланысты.',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _keyInput,
                readOnly: _working,
                obscureText: _hide,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.visiblePassword,
                decoration: InputDecoration(
                  labelText: tr('API-ключ Gemini', 'Gemini API кілті'),
                  suffixIcon: IconButton(
                    tooltip: _hide
                        ? tr('Показать ключ', 'Кілтті көрсету')
                        : tr('Скрыть ключ', 'Кілтті жасыру'),
                    onPressed: () => setState(() => _hide = !_hide),
                    icon: Icon(
                      _hide
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
                onChanged: (_) => setState(() {
                  _connected = null;
                  _status = tr(
                    'Ключ изменён. Сохраните его для чата.',
                    'Кілт өзгерді. Чат үшін сақтаңыз.',
                  );
                }),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(
                    onPressed: _working ? null : _save,
                    child: Text(tr('Сохранить ключ', 'Кілтті сақтау')),
                  ),
                  OutlinedButton(
                    onPressed: _working || (_cooldown?.isActive ?? false)
                        ? null
                        : _verify,
                    child: Text(
                      tr('Проверить подключение', 'Байланысты тексеру'),
                    ),
                  ),
                  TextButton(
                    onPressed: _working || !_saved ? null : _delete,
                    child: Text(tr('Удалить ключ', 'Кілтті жою')),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_working) const LinearProgressIndicator(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(switch (_connected) {
                  true => Icons.check_circle_outline,
                  false => Icons.error_outline,
                  null => Icons.info_outline,
                }, color: _connected == false ? colors.error : colors.primary),
                title: Text(_status),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _geminiText(String ru) {
  if (!FarmLocale.kazakh) return ru;
  const messages = {
    'Gemini не ответил вовремя. Повторите попытку.':
        'Gemini уақытында жауап бермеді. Қайта көріңіз.',
    'Нет связи с Gemini. Проверьте интернет и попробуйте снова.':
        'Gemini қызметімен байланыс жоқ. Интернетті тексеріп, қайта көріңіз.',
    'Лимит Gemini исчерпан. Проверьте квоту проекта в Google AI Studio.': 'Gemini лимиті аяқталды. Google AI Studio жобасының квотасын тексеріңіз.',
    'Получен неожиданный ответ от Gemini.':
        'Gemini қызметінен күтпеген жауап алынды.',
    'Gemini не смог ответить на этот запрос. Уточните формулировку.':
        'Gemini сұрауға жауап бере алмады. Сұрақты нақтылаңыз.',
    'Gemini не вернул текст. Уточните запрос или приложите другое фото.': 'Gemini мәтін қайтармады. Сұрақты нақтылаңыз немесе басқа сурет қосыңыз.',
    'Достигнут лимит Gemini. Дождитесь сброса квоты и проверьте лимиты проекта в Google AI Studio.': 'Gemini лимитіне жеттіңіз. Квота жаңарғанша күтіп, Google AI Studio жобасындағы лимитті тексеріңіз.',
    'Gemini отклонил доступ. Проверьте API-ключ, регион и ограничения проекта.': 'Gemini кіруге рұқсат бермеді. API кілтін, өңірді және жоба шектеулерін тексеріңіз.',
    'Модель Gemini Flash-Lite недоступна для этого ключа или региона.':
        'Gemini Flash-Lite моделі бұл кілт не өңір үшін қолжетімсіз.',
    'Gemini отклонил запрос. Проверьте доступность бесплатного тарифа в вашем регионе и формат фото.': 'Gemini сұрауды қабылдамады. Өңірде тегін тариф пен сурет пішімін тексеріңіз.',
    'Gemini временно недоступен.': 'Gemini уақытша қолжетімсіз.',
  };
  return messages[ru] ?? 'Gemini сұрауын орындау мүмкін болмады.';
}
