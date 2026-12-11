import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'farm_local.dart';
import 'firebase_options.dart';

const marketCategories = [
  ('Крупный рогатый скот', 'Ірі қара мал'),
  ('Лошади, овцы, козы и птица', 'Жылқы, қой, ешкі және құс'),
  ('Сено, солома и рулоны', 'Шөп, сабан және орамдар'),
  ('Семена и зерно', 'Тұқым және астық'),
  ('Корма для животных', 'Мал азығы'),
  ('Удобрения', 'Тыңайтқыштар'),
  ('Техника и оборудование', 'Техника және жабдықтар'),
  ('Молочная и мясная продукция', 'Сүт және ет өнімдері'),
  ('Прочие товары', 'Басқа тауарлар'),
];
const marketUnits = [
  ('кг', 'кг'),
  ('тонна', 'тонна'),
  ('штука', 'дана'),
  ('рулон', 'орам'),
  ('голова', 'бас'),
];
const marketPhotoLimit = 5;

String marketLabel((String, String) label) => tr(label.$1, label.$2);

String? marketPhone(String input) {
  if (!RegExp(r'^[+0-9 ()-]+$').hasMatch(input)) return null;
  var digits = input.replaceAll(RegExp(r'[^0-9]'), '');
  if (!input.startsWith('+')) {
    if (digits.length == 10) digits = '7$digits';
    if (digits.length == 11 && digits.startsWith('8')) {
      digits = '7${digits.substring(1)}';
    }
  }
  return RegExp(r'^[1-9][0-9]{7,14}$').hasMatch(digits) ? '+$digits' : null;
}

String marketId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}

List<String> marketPhotos(RowData row) =>
    (row['photos'] as List? ?? const []).cast<String>();

class MarketStore {
  MarketStore({this.session = 'market'});

  final String session;
  final local = FarmRecords.market;
  List<RowData>? _feed;
  List<RowData> get own => local.rows('market_own');
  List<RowData> get cached => _feed ?? local.rows('market_feed');
  Set<String> get favorites => {
    for (final row in local.rows('market_favorites')) row['id'] as String,
  };

  final _downloads = <String, Future<String?>>{};
  final _options = DefaultFirebaseOptions.android;
  String? _token;
  String? _owner;
  DateTime? _expiry;

  String get _database => 'projects/${_options.projectId}/databases/(default)';
  String get _documents => '$_database/documents';
  Uri _firestore(String path) =>
      Uri.https('firestore.googleapis.com', '/v1/$_documents$path');

  Future<dynamic> _request(
    Uri uri, {
    Object? body,
    String? token,
    bool form = false,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      return await (() async {
        final request = await client.openUrl(
          body == null ? 'GET' : 'POST',
          uri,
        );
        if (token != null) {
          request.headers.set('authorization', 'Bearer $token');
        }
        if (body != null) {
          request.headers.contentType = form
              ? ContentType('application', 'x-www-form-urlencoded')
              : ContentType.json;
          request.write(form ? body : jsonEncode(body));
        }
        final response = await request.close();
        final raw = await utf8.decoder.bind(response).join();
        if (response.statusCode >= 400) {
          throw HttpException('Firebase HTTP ${response.statusCode}', uri: uri);
        }
        return raw.isEmpty ? null : jsonDecode(raw);
      })().timeout(const Duration(seconds: 18));
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _signIn() async {
    if (_token != null && _expiry!.isAfter(DateTime.now())) return _token!;
    final refresh = await farmNative.invokeMethod<String>(
      '${session}SessionRead',
    );
    final data = refresh == null
        ? await _request(
            Uri.https('identitytoolkit.googleapis.com', '/v1/accounts:signUp', {
              'key': _options.apiKey,
            }),
            body: {'returnSecureToken': true},
          ) as RowData
        : await _request(
            Uri.https('securetoken.googleapis.com', '/v1/token', {
              'key': _options.apiKey,
            }),
            form: true,
            body:
                'grant_type=refresh_token&refresh_token=${Uri.encodeQueryComponent(refresh)}',
          ) as RowData;
    final nextRefresh =
        (data['refreshToken'] ?? data['refresh_token']) as String;
    if (nextRefresh != refresh &&
        await farmNative.invokeMethod<bool>(
              '${session}SessionSave',
              nextRefresh,
            ) !=
            true) {
      throw StateError('Market session storage');
    }
    _owner = (data['localId'] ?? data['user_id']) as String;
    _expiry = DateTime.now().add(
      Duration(
        seconds:
            int.parse((data['expiresIn'] ?? data['expires_in']) as String) - 60,
      ),
    );
    return _token = (data['idToken'] ?? data['id_token']) as String;
  }

  Future<({String token, String owner})> authenticate() async {
    final token = await _signIn();
    return (token: token, owner: _owner!);
  }

  Future<void> refreshFeed() async {
    final response = await _request(
      _firestore(':runQuery'),
      body: {
        'structuredQuery': {
          'from': [
            {'collectionId': 'marketListings'},
          ],
          'where': {
            'fieldFilter': {
              'field': {'fieldPath': 'sold'},
              'op': 'EQUAL',
              'value': {'booleanValue': false},
            },
          },
        },
      },
    ) as List;
    final rows = [
      for (final result in response)
        if (result['document'] case final RowData doc) _listing(doc),
    ];
    rows.sort(
      (a, b) => (b['published'] as int).compareTo(a['published'] as int),
    );
    await local.replaceList('market_feed', rows.take(150).toList());
    _feed = rows;
  }

  Future<void> save(RowData row) =>
      local.update('market_own', row['id'] as String, row);

  Future<void> favorite(RowData row) {
    final id = row['id'] as String;
    return local.update(
      'market_favorites',
      id,
      favorites.contains(id) ? null : row,
    );
  }

  List<RowData> get savedFavorites {
    final feed = {for (final row in cached) row['id']: row};
    return [
      for (final row in local.rows('market_favorites')) feed[row['id']] ?? row,
    ];
  }

  Future<void> publish(RowData row, {bool republish = false}) async {
    final token = await _signIn();
    final photos = marketPhotos(row);
    final next = {
      ...row,
      'sold': false,
      'published': republish || row['published'] == null
          ? DateTime.now().millisecondsSinceEpoch
          : row['published'],
      'owner': _owner!,
      'revision': marketId(),
      'photoCount': photos.length,
      'dirty': false,
    };
    final id = row['id'] as String;
    final writes = <RowData>[_writeListing(next)];
    for (var i = 0; i < marketPhotoLimit; i++) {
      final name = _photoName(id, i);
      if (i >= photos.length) {
        writes.add({'delete': name});
      } else {
        final bytes = await File(photos[i]).readAsBytes();
        if (bytes.isEmpty || bytes.length > 204800) {
          throw StateError('Market photo');
        }
        writes.add({
          'update': {
            'name': name,
            'fields': {
              'image': {'bytesValue': base64Encode(bytes)},
              'revision': {'stringValue': next['revision']},
            },
          },
        });
      }
    }
    // Retain the publication intent before sending the atomic remote commit.
    await save({...row, 'attempted': true});
    await _commit(token, writes);
    await save({...next, 'attempted': false});
  }

  Future<void> markSold(RowData row) async {
    final token = await _signIn();
    await _commit(token, [
      {
        'update': {
          'name': _listingName(row['id'] as String),
          'fields': {
            'sold': {'booleanValue': true},
          },
        },
        'updateMask': {
          'fieldPaths': ['sold'],
        },
        'currentDocument': {'exists': true},
      },
    ]);
    await save({...row, 'sold': true});
    await _removeFromFeed(row['id'] as String);
  }

  Future<void> remove(RowData row) async {
    final id = row['id'] as String;
    if (row['published'] != null || row['attempted'] == true) {
      final token = await _signIn();
      await _commit(token, [
        for (var i = 0; i < marketPhotoLimit; i++)
          {'delete': _photoName(id, i)},
        {'delete': _listingName(id)},
      ]);
      await _removeFromFeed(id);
      await local.update('market_favorites', id, null);
    }
    await local.update('market_own', id, null);
  }

  Future<void> _removeFromFeed(String id) async {
    _feed?.removeWhere((row) => row['id'] == id);
    await local.update('market_feed', id, null);
  }

  Future<String?> photo(RowData row, int index) {
    final photos = marketPhotos(row);
    if (index < photos.length) return Future.value(photos[index]);
    final id = row['id'] as String;
    final revision = row['revision'] as String;
    final key = '$id-$revision-$index';
    return _downloads.putIfAbsent(key, () async {
      try {
        final cached = await farmNative.invokeMethod<String>(
          'marketCacheRead',
          key,
        );
        if (cached != null) return cached;
        final doc = await _request(
          _firestore('/marketListings/$id/photos/$index'),
        ) as RowData;
        if (doc['fields']['revision']['stringValue'] != revision) return null;
        final bytes = base64Decode(
          doc['fields']['image']['bytesValue'] as String,
        );
        return await farmNative.invokeMethod<String>('marketCacheWrite', [
          key,
          Uint8List.fromList(bytes),
        ]);
      } catch (_) {
        return null;
      } finally {
        _downloads.remove(key);
      }
    });
  }

  static const _fields = [
    'owner',
    'title',
    'description',
    'category',
    'price',
    'quantity',
    'unit',
    'location',
    'phone',
    'delivery',
    'bargain',
    'sold',
    'published',
    'revision',
    'photoCount',
  ];

  RowData _listing(RowData doc) => {
    'id': (doc['name'] as String).split('/').last,
    for (final field in _fields)
      field: _decode(doc['fields'][field] as RowData),
  };

  Object _decode(RowData field) {
    if (field.containsKey('integerValue')) {
      return int.parse(field['integerValue'] as String);
    }
    return field.values.single as Object;
  }

  RowData _encode(Object value) => switch (value) {
    int n => {'integerValue': n.toString()},
    double n => {'doubleValue': n},
    bool b => {'booleanValue': b},
    String s => {'stringValue': s},
    _ => throw ArgumentError.value(value),
  };

  String _listingName(String id) => '$_documents/marketListings/$id';
  String _photoName(String id, int index) =>
      '${_listingName(id)}/photos/$index';

  RowData _writeListing(RowData row) => {
    'update': {
      'name': _listingName(row['id'] as String),
      'fields': {
        for (final field in _fields) field: _encode(row[field] as Object),
      },
    },
  };

  Future<void> _commit(String token, List<RowData> writes) async {
    await _request(
      _firestore(':commit'),
      token: token,
      body: {'writes': writes},
    );
  }
}
