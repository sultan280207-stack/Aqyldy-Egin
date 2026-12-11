import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:praktika_11/farm_local.dart';
import 'package:praktika_11/farm_video_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Сбой вложения не публикует карточку, повтор передаёт файлы и описание',
    () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(farmNative, (call) async {
        return switch (call.method) {
          'videoSessionRead' => null,
          'videoSessionSave' => true,
          _ => throw UnsupportedError(call.method),
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(farmNative, null));
      final directory = await Directory.systemTemp.createTemp(
        'aqyldy-video-test-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final video = await File('${directory.path}/demo.mp4')
          .writeAsBytes([0, 7, 0, 9]);
      final file = await File('${directory.path}/guide.pdf')
          .writeAsString('%PDF-1.7\nGuide');
      final calls = <_Request>[];
      final progress = <double>[];
      var failAttachment = true;

      _Response handle(_Request request) {
        calls.add(request);
        if (request.uri.host == 'identitytoolkit.googleapis.com') {
          return _Response(200, {
            'refreshToken': 'test-refresh',
            'localId': 'test-owner',
            'expiresIn': '3600',
            'idToken': 'test-token',
          });
        }
        if (request.uri.host == 'firebasestorage.googleapis.com') {
          if (request.uri.queryParameters['name']!.endsWith('/1') &&
              failAttachment) {
            failAttachment = false;
            return _Response(503, {});
          }
          return _Response(200, {});
        }
        return _Response(request.method == 'GET' ? 404 : 200, {});
      }

      Future<RowData> send() => FarmVideoStore.instance.publish(
        id: '0123456789abcdef0123456789abcdef',
        title: 'Осенний посев',
        description: 'Подготовка почвы',
        author: 'Айжан',
        category: 0,
        video: VideoImport(video, 'demo.mp4', 'video/mp4', 4),
        attachments: [
          VideoImport(file, 'guide.pdf', 'application/pdf', file.lengthSync()),
        ],
        progress: progress.add,
      );

      await HttpOverrides.runZoned(() async {
        await expectLater(send(), throwsA(isA<VideoRequestError>()));
        expect(
          calls.where((call) => call.uri.path.endsWith(':commit')),
          isEmpty,
        );
        final result = await send();
        expect(result['title'], 'Осенний посев');
        expect(result['attachments'], ['guide.pdf']);
      }, createHttpClient: (_) => _Client(handle));

      final uploads = calls.where(
        (call) => call.uri.host == 'firebasestorage.googleapis.com',
      );
      expect(uploads, hasLength(4));
      for (final request in uploads) {
        expect(request.headers.values['authorization'], 'Firebase test-token');
        expect(request.headers.values['x-goog-upload-protocol'], 'multipart');
        expect(request.contentLength, request.bytes.length);
      }
      expect(uploads.first.bytes, containsAllInOrder([0, 7, 0, 9]));
      expect(utf8.decode(uploads.last.bytes), contains('%PDF-1.7\nGuide'));
      expect(progress.last, 1);
      final commit = calls.last;
      expect(commit.uri.path, endsWith(':commit'));
      final fields = jsonDecode(
        utf8.decode(commit.bytes),
      )['writes'][0]['update']['fields'];
      expect(fields['description']['stringValue'], 'Подготовка почвы');
      expect(fields['owner']['stringValue'], 'test-owner');
    },
  );
}

class _Client implements HttpClient {
  _Client(this.handle);
  final _Response Function(_Request) handle;

  @override
  Duration? connectionTimeout;

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _Request(method, url, handle);

  @override
  Future<HttpClientRequest> postUrl(Uri url) => openUrl('POST', url);

  @override
  void close({bool force = false}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Request implements HttpClientRequest {
  _Request(this.method, this.uri, this.handle);
  final _Response Function(_Request) handle;
  final _buffer = BytesBuilder();
  final data = _Headers();

  Uint8List get bytes => _buffer.toBytes();

  @override
  final String method;
  @override
  final Uri uri;
  @override
  _Headers get headers => data;
  @override
  int contentLength = -1;
  @override
  bool bufferOutput = true;

  @override
  void add(List<int> data) => _buffer.add(data);

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    await for (final chunk in stream) {
      add(chunk);
    }
  }

  @override
  void write(Object? object) => add(utf8.encode('$object'));

  @override
  Future<HttpClientResponse> close() async => handle(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Headers implements HttpHeaders {
  final values = <String, Object>{};

  @override
  ContentType? contentType;

  @override
  void set(String name, Object value, {bool preserveHeaderCase = false}) =>
      values[name.toLowerCase()] = value;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Response extends Stream<List<int>> implements HttpClientResponse {
  _Response(this.statusCode, RowData body)
    : bytes = Stream.value(utf8.encode(jsonEncode(body)));

  @override
  final int statusCode;
  final Stream<List<int>> bytes;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => bytes.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
