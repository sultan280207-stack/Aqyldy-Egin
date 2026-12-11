import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'farm_local.dart';
import 'farm_market_store.dart';
import 'firebase_options.dart';

const videoCategories = [
  ('Растениеводство', 'Өсімдік шаруашылығы'),
  ('Животноводство', 'Мал шаруашылығы'),
  ('Сельскохозяйственная техника', 'Ауыл шаруашылығы техникасы'),
  ('Подготовка к зиме', 'Қысқа дайындық'),
  ('Кормление животных', 'Малды азықтандыру'),
  ('Советы фермеров', 'Фермерлер кеңестері'),
  ('Обучающие материалы', 'Оқу материалдары'),
  ('Государственная поддержка', 'Мемлекеттік қолдау'),
  ('Другие темы', 'Басқа тақырыптар'),
];

const videoBytes = 48 * 1024 * 1024;
const attachmentBytes = 12 * 1024 * 1024;
const _cacheBytes = 160 * 1024 * 1024;
const videoPageSize = 12;

const _videoTypes = {'mp4': 'video/mp4', 'mov': 'video/quicktime'};
const _attachmentTypes = {
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx':
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
  'webp': 'image/webp',
  'txt': 'text/plain',
  'csv': 'text/csv',
};

String videoExtension(String name) =>
    name.contains('.') ? name.split('.').last.toLowerCase() : '';

String? videoMime(String name, {required bool isVideo}) =>
    (isVideo ? _videoTypes : _attachmentTypes)[videoExtension(name)];

bool videoFileSignature(String name, List<int> bytes) {
  bool starts(List<int> signature, [int offset = 0]) =>
      bytes.length >= offset + signature.length &&
      List.generate(
        signature.length,
        (i) => bytes[i + offset] == signature[i],
      ).every((matches) => matches);

  return switch (videoExtension(name)) {
    'pdf' => starts(ascii.encode('%PDF-')),
    'jpg' || 'jpeg' => starts([0xff, 0xd8, 0xff]),
    'png' => starts([137, 80, 78, 71, 13, 10, 26, 10]),
    'webp' => starts(ascii.encode('RIFF')) && starts(ascii.encode('WEBP'), 8),
    'doc' || 'xls' => starts([0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1]),
    'docx' || 'xlsx' || 'pptx' => starts([0x50, 0x4b, 0x03, 0x04]),
    'txt' || 'csv' => bytes.isNotEmpty && !bytes.contains(0),
    _ => false,
  };
}

bool matchesVideo(RowData row, String search, int? category) {
  final index = row['category'] as int;
  if (index < 0 ||
      index >= videoCategories.length ||
      (category != null && category != index)) {
    return false;
  }
  final labels = videoCategories[index];
  final text = "${row['title']} ${row['description']} ${labels.$1} ${labels.$2}"
      .toLowerCase();
  return search.trim().toLowerCase().split(RegExp(r'\s+')).every(text.contains);
}

class VideoImport {
  const VideoImport(this.file, this.name, this.mime, this.size);

  final File file;
  final String name;
  final String mime;
  final int size;

  static Future<VideoImport?> pick(String method) async {
    final data = await farmNative.invokeMapMethod<String, String>(method);
    if (data == null) return null;
    final file = File(data['path']!);
    try {
      final name = data['name']!.split(RegExp(r'[/\\]')).last;
      final isVideo = method != 'videoAttach';
      final mime = videoMime(name, isVideo: isVideo);
      final size = await file.length();
      if (name.length > 140 ||
          mime == null ||
          size < 1 ||
          size > (isVideo ? videoBytes : attachmentBytes)) {
        throw const FormatException('Invalid media');
      }
      if (!isVideo) {
        final reader = await file.open();
        try {
          if (!videoFileSignature(name, await reader.read(512))) {
            throw const FormatException('Invalid attachment');
          }
        } finally {
          await reader.close();
        }
      }
      return VideoImport(file, name, mime, size);
    } catch (_) {
      await file.delete();
      rethrow;
    }
  }

  Future<void> discard() async {
    if (await file.exists()) await file.delete();
  }
}

class VideoRequestError implements Exception {
  const VideoRequestError(this.code);
  final int code;
}

class FarmVideoStore {
  FarmVideoStore._();
  static final instance = FarmVideoStore._();
  final local = FarmRecords.videos;
  final _identity = MarketStore(session: 'video');
  Future<({String token, String owner})>? _signingIn;
  final _options = DefaultFirebaseOptions.android;
  final _downloads = <String, Future<File>>{};
  bool _cachingVideo = false;

  Future<RowData> saveOnDevice({
    required String id,
    required String title,
    required String description,
    required String author,
    required int category,
    required VideoImport video,
    required List<VideoImport> attachments,
  }) async {
    final row = <String, dynamic>{
      'id': id,
      'title': title,
      'description': description,
      'author': author,
      'category': category,
      'video': video.name,
      'attachments': attachments.map((file) => file.name).toList(),
      'published': DateTime.now().millisecondsSinceEpoch,
      'deviceOnly': true,
    };
    final copied = <File>[];
    try {
      for (final (slot, media) in [video, ...attachments].indexed) {
        final target = await _cacheFile(row, slot);
        copied.add(target);
        await media.file.copy(target.path);
      }
      await local.update('device', id, row);
      return row;
    } catch (_) {
      for (final file in copied) {
        try {
          await file.delete();
        } on FileSystemException {
          // Preserve the original save error.
        }
      }
      rethrow;
    }
  }

  void cacheViewed(RowData row) {
    if (_cachingVideo) return;
    _cachingVideo = true;
    unawaited(
      download(row, 0)
          .then((_) async {
            await local.update('viewed', row['id'] as String, row);
            final viewed = local.rows('viewed');
            if (viewed.length > 60) {
              await local.replaceList('viewed', viewed.take(60).toList());
            }
          })
          .then<void>((_) {}, onError: (Object _, StackTrace _) {})
          .whenComplete(() {
            _cachingVideo = false;
          }),
    );
  }

  Future<({String token, String owner})> identity() => _signingIn ??= _identity
      .authenticate()
      .whenComplete(() => _signingIn = null);

  String get _database => 'projects/${_options.projectId}/databases/(default)';
  String get _documents => '$_database/documents';

  Uri _firestore(String path) =>
      Uri.https('firestore.googleapis.com', '/v1/$_documents$path');

  Uri _storage([String? path, Map<String, String>? params]) => Uri(
    scheme: 'https',
    host: 'firebasestorage.googleapis.com',
    pathSegments: [
      'v0',
      'b',
      const String.fromEnvironment(
        'FARM_VIDEO_BUCKET',
        defaultValue: 'sultan-76289.firebasestorage.app',
      ),
      'o',
      ?path,
    ],
    queryParameters: params,
  );

  Future<dynamic> _request(Uri uri, {Object? body, String? token}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    Future<dynamic> send() async {
      final request = await client.openUrl(body == null ? 'GET' : 'POST', uri);
      if (token != null) request.headers.set('Authorization', 'Bearer $token');
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(body));
      }
      final response = await request.close();
      final text = await utf8.decoder.bind(response).join();
      if (response.statusCode >= 400) {
        throw VideoRequestError(response.statusCode);
      }
      return text.isEmpty ? null : jsonDecode(text);
    }

    try {
      return await send().timeout(const Duration(seconds: 25));
    } finally {
      client.close(force: true);
    }
  }

  RowData _value(Object value) => switch (value) {
    int number => {'integerValue': '$number'},
    String string => {'stringValue': string},
    List values => {
      'arrayValue': {
        'values': values.map((item) => _value(item as Object)).toList(),
      },
    },
    _ => throw ArgumentError.value(value),
  };

  dynamic _decode(RowData value) {
    if (value.containsKey('integerValue')) {
      return int.parse(value['integerValue'] as String);
    }
    if (value['arrayValue'] case final RowData data) {
      return [
        for (final item in data['values'] as List? ?? [])
          _decode(item as RowData),
      ];
    }
    return value.values.single;
  }

  RowData _row(RowData doc) => {
    'id': (doc['name'] as String).split('/').last,
    for (final entry in (doc['fields'] as RowData).entries)
      entry.key: _decode(entry.value as RowData),
  };

  Future<List<RowData>> _query(String path, RowData query) async {
    final result = await _request(
      _firestore('$path:runQuery'),
      body: {'structuredQuery': query},
    ) as List;
    return [
      for (final item in result)
        if (item['document'] case final RowData doc) _row(doc),
    ];
  }

  Future<List<RowData>> page({RowData? after}) => _query('', {
    'from': [
      {'collectionId': 'farmVideos'},
    ],
    'orderBy': [
      {
        'field': {'fieldPath': 'published'},
        'direction': 'DESCENDING',
      },
      {
        'field': {'fieldPath': '__name__'},
        'direction': 'DESCENDING',
      },
    ],
    if (after != null)
      'startAt': {
        'before': false,
        'values': [
          _value(after['published'] as int),
          {'referenceValue': "$_documents/farmVideos/${after['id']}"},
        ],
      },
    'limit': videoPageSize,
  });

  Future<RowData> post(String id) async =>
      _row(await _request(_firestore('/farmVideos/$id')) as RowData);

  Future<List<RowData>> comments(String id) => _query('/farmVideos/$id', {
    'from': [
      {'collectionId': 'comments'},
    ],
    'orderBy': [
      {
        'field': {'fieldPath': 'published'},
        'direction': 'DESCENDING',
      },
    ],
    'limit': 50,
  });

  Future<bool> isLiked(String id) async {
    final auth = await identity();
    try {
      await _request(
        _firestore('/farmVideos/$id/likes/${auth.owner}'),
        token: auth.token,
      );
      return true;
    } on VideoRequestError catch (error) {
      if (error.code == 404) return false;
      rethrow;
    }
  }

  Future<void> like(String id, bool liked) async {
    final auth = await identity();
    final path = 'farmVideos/$id/likes/${auth.owner}';
    await _commit([
      liked ? _write(path, {'owner': auth.owner}) : _delete(path),
    ], auth.token);
  }

  Future<void> comment(String id, String author, String text) async {
    final auth = await identity();
    await _commit([
      _write('farmVideos/$id/comments/${marketId()}', {
        'owner': auth.owner,
        'author': author,
        'text': text,
        'published': DateTime.now().millisecondsSinceEpoch,
      }),
    ], auth.token);
  }

  Future<void> report(String id, String reason) async {
    final auth = await identity();
    await _commit([
      _write('farmVideos/$id/reports/${auth.owner}', {
        'owner': auth.owner,
        'reason': reason,
      }),
    ], auth.token);
  }

  RowData _delete(String path) => {'delete': '$_documents/$path'};
  RowData _write(String path, RowData data, {bool? exists}) => {
    'update': {
      'name': '$_documents/$path',
      'fields': {
        for (final entry in data.entries)
          if (entry.key != 'id') entry.key: _value(entry.value as Object),
      },
    },
    if (exists != null) 'currentDocument': {'exists': exists},
  };

  Future<void> _commit(List<RowData> writes, String token) async {
    await _request(
      _firestore(':commit'),
      body: {'writes': writes},
      token: token,
    );
  }

  String objectPath(RowData post, int slot) =>
      "farmVideos/${post['owner']}/${post['id']}/$slot";

  Future<void> _upload(
    String path,
    VideoImport item,
    String token,
    void Function(int) transferred,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    final boundary = 'farm-${marketId()}';
    final header = utf8.encode(
      '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n'
      '${jsonEncode({'name': path, 'contentType': item.mime})}\r\n'
      '--$boundary\r\nContent-Type: ${item.mime}\r\n\r\n',
    );
    final footer = utf8.encode('\r\n--$boundary--\r\n');
    Future<void> send() async {
      final request = await client.postUrl(_storage(null, {'name': path}));
      request.bufferOutput = false;
      request.headers
        ..set('Authorization', 'Firebase $token')
        ..set('X-Goog-Upload-Protocol', 'multipart')
        ..set('Content-Type', 'multipart/related; boundary=$boundary');
      request.contentLength = header.length + item.size + footer.length;
      request.add(header);
      var sent = 0;
      final stream = item.file.openRead().map((chunk) {
        sent += chunk.length;
        transferred(sent);
        return chunk;
      });
      await request.addStream(stream);
      request.add(footer);
      final response = await request.close();
      await response.drain<void>();
      if (response.statusCode >= 300) {
        throw VideoRequestError(response.statusCode);
      }
    }

    try {
      await send().timeout(const Duration(minutes: 8));
    } finally {
      client.close(force: true);
    }
  }

  Future<RowData> publish({
    required String id,
    required String title,
    required String description,
    required String author,
    required int category,
    required VideoImport video,
    required List<VideoImport> attachments,
    required void Function(double) progress,
  }) async {
    final auth = await identity();
    final row = <String, dynamic>{
      'id': id,
      'owner': auth.owner,
      'title': title,
      'description': description,
      'author': author,
      'category': category,
      'published': DateTime.now().millisecondsSinceEpoch,
      'video': video.name,
      'attachments': attachments.map((item) => item.name).toList(),
    };
    // A retry after an ambiguous Firestore response must preserve the live post.
    try {
      return await post(id);
    } on VideoRequestError catch (error) {
      if (error.code != 404) rethrow;
    }
    final media = [video, ...attachments];
    final total = media.fold(0, (sum, item) => sum + item.size);
    var complete = 0;
    for (var slot = 0; slot < media.length; slot++) {
      final item = media[slot];
      await _upload(
        objectPath(row, slot),
        item,
        auth.token,
        (sent) => progress((complete + sent) / total),
      );
      complete += item.size;
    }
    await _commit([_write('farmVideos/$id', row, exists: false)], auth.token);
    return row;
  }

  Future<RowData> edit(
    RowData row,
    String title,
    String description,
    String author,
    int category,
  ) async {
    final auth = await identity();
    final updated = {
      ...row,
      'title': title,
      'description': description,
      'author': author,
      'category': category,
    };
    await _commit([
      _write("farmVideos/${row['id']}", updated, exists: true),
    ], auth.token);
    return updated;
  }

  Future<void> remove(RowData row) async {
    if (row['deviceOnly'] == true) {
      await local.update('device', row['id'] as String, null);
      for (var slot = 0; slot <= (row['attachments'] as List).length; slot++) {
        try {
          await (await _cacheFile(row, slot)).delete();
        } on FileSystemException {
          // The saved entry can still be removed if media is missing.
        }
      }
      return;
    }
    final auth = await identity();
    await _commit([_delete("farmVideos/${row['id']}")], auth.token);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      await (() async {
        for (var i = 0; i < 4; i++) {
          final req = await client.deleteUrl(_storage(objectPath(row, i)));
          req.headers.set('Authorization', 'Firebase ${auth.token}');
          final response = await req.close();
          await response.drain<void>();
        }
      })().timeout(const Duration(seconds: 18));
    } catch (_) {
      // The rules make objects unreadable once their publication is gone.
    } finally {
      client.close(force: true);
    }
  }

  Future<Directory> _directory() async {
    final root = await farmNative.invokeMethod<String>('videoDirectory');
    return Directory('$root/media').create(recursive: true);
  }

  Future<File> _cacheFile(RowData row, int slot) async {
    final directory = row['deviceOnly'] == true
        ? Directory(
            (await farmNative.invokeMethod<String>('videoDeviceDirectory'))!,
          )
        : await _directory();
    final name = slot == 0
        ? row['video'] as String
        : (row['attachments'] as List)[slot - 1] as String;
    final id = row['id'] as String;
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id) ||
        videoMime(name, isVideo: slot == 0) == null) {
      throw const FormatException();
    }
    return File('${directory.path}/$id-$slot.${videoExtension(name)}');
  }

  Future<File?> cached(RowData row, int slot) async {
    final file = await _cacheFile(row, slot);
    if (!await file.exists()) return null;
    await file.setLastModified(DateTime.now());
    return file;
  }

  Future<({Uri url, Map<String, String> headers})> playback(RowData row) async {
    final auth = await identity();
    return (
      url: _storage(objectPath(row, 0), {'alt': 'media'}),
      headers: {'Authorization': 'Firebase ${auth.token}'},
    );
  }

  Future<File> download(RowData row, int slot) async {
    final existing = await cached(row, slot);
    if (existing != null) return existing;
    if (row['deviceOnly'] == true) throw StateError('Missing local media');
    final target = await _cacheFile(row, slot);
    return _downloads.putIfAbsent(target.path, () async {
      try {
        return await _download(row, slot, target);
      } finally {
        _downloads.remove(target.path);
      }
    });
  }

  Future<File> _download(RowData row, int slot, File target) async {
    final auth = await identity();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    final temp = File('${target.path}.part');
    final limit = slot == 0 ? videoBytes : attachmentBytes;
    final deadline = Timer(const Duration(minutes: 5), () {
      client.close(force: true);
    });
    Future<File> receive() async {
      final request = await client.getUrl(
        _storage(objectPath(row, slot), {'alt': 'media'}),
      );
      request.headers.set('Authorization', 'Firebase ${auth.token}');
      final response = await request.close();
      if (response.statusCode != 200) {
        throw VideoRequestError(response.statusCode);
      }
      if (response.contentLength > limit) throw const FormatException();
      final sink = temp.openWrite();
      var size = 0;
      try {
        await sink.addStream(
          response.timeout(const Duration(seconds: 20)).map((chunk) {
            size += chunk.length;
            if (size > limit) throw const FormatException();
            return chunk;
          }),
        );
      } finally {
        await sink.close();
      }
      if (size == 0 ||
          (response.contentLength >= 0 && size != response.contentLength)) {
        throw const FormatException();
      }
      await temp.rename(target.path);
      await _trim(target);
      return target;
    }

    try {
      return await receive();
    } finally {
      deadline.cancel();
      client.close(force: true);
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<void> _trim(File keep) async {
    final files = <(File, FileStat)>[];
    await for (final entry in keep.parent.list()) {
      if (entry is File &&
          !entry.path.endsWith('.part') &&
          entry.path != keep.path) {
        files.add((entry, await entry.stat()));
      }
    }
    files.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var size = await keep.length();
    for (final (file, stat) in files) {
      size += stat.size;
      if (size > _cacheBytes && await file.exists()) {
        await file.delete();
        size -= stat.size;
      }
    }
  }
}
