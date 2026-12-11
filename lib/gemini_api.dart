import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const geminiModel = 'gemini-3.5-flash-lite';

class GeminiFailure implements Exception {
  const GeminiFailure(this.message, {this.retryAfter});
  final String message;
  final Duration? retryAfter;
}

class ChatMessage {
  const ChatMessage(this.role, this.text, [this.photo]);
  final String role;
  final String text;
  final Uint8List? photo;

  Map<String, Object> toJson() {
    final image = photo;
    return {
      'role': role,
      'parts': [
        if (image != null)
          {
            'inlineData': {
              'mimeType': image[0] == 0x89 ? 'image/png' : 'image/jpeg',
              'data': base64Encode(image),
            },
          },
        {'text': text},
      ],
    };
  }
}

class GeminiApi {
  const GeminiApi();

  Future<String> respond(
    String key,
    List<ChatMessage> messages,
    String language,
  ) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      return await _request(
        client,
        key,
        messages,
        language,
      ).timeout(const Duration(seconds: 55));
    } on TimeoutException {
      throw const GeminiFailure(
        'Gemini не ответил вовремя. Повторите попытку.',
      );
    } on IOException {
      throw const GeminiFailure(
        'Нет связи с Gemini. Проверьте интернет и попробуйте снова.',
      );
    } finally {
      client.close(force: true);
    }
  }

  Future<String> _request(
    HttpClient client,
    String key,
    List<ChatMessage> messages,
    String language,
  ) async {
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$geminiModel:generateContent',
    );
    final request = await client.postUrl(uri);
    request.followRedirects = false;
    request.headers.contentType = ContentType.json;
    request.headers.set('x-goog-api-key', key);
    request.add(
      utf8.encode(
        jsonEncode({
          'systemInstruction': {
            'parts': [
              {
                'text':
                    'Ты помощник хозяйства «Ақылды Егін». Отвечай на языке: $language. '
                    'Помогай с культурами, сеном, пастбищем, животными и техникой. Анализируй приложенные снимки и контекст. '
                    'Описывай видимые признаки отдельно от предположений. Проси уточнение или дополнительные фото, если данных мало. '
                    'При угрозе животному направь к ветеринару. По фото не подтверждай безопасность корма, техники или диагноз. '
                    'Не предлагай отключать защиту техники. Будь кратким и практичным.',
              },
            ],
          },
          'contents': messages.map((message) => message.toJson()).toList(),
          'generationConfig': {'maxOutputTokens': 1500},
        }),
      ),
    );
    final response = await request.close();
    final raw = await response.transform(utf8.decoder).join();
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      if (response.statusCode == 429) {
        throw const GeminiFailure(
          'Лимит Gemini исчерпан. Проверьте квоту проекта в Google AI Studio.',
          retryAfter: Duration(seconds: 60),
        );
      }
      throw const GeminiFailure('Получен неожиданный ответ от Gemini.');
    }
    if (response.statusCode != 200) {
      throw _failure(
        response.statusCode,
        data,
        response.headers.value('retry-after'),
      );
    }
    final candidates = data['candidates'] as List? ?? [];
    if (candidates.isEmpty) {
      throw const GeminiFailure(
        'Gemini не смог ответить на этот запрос. Уточните формулировку.',
      );
    }
    final content = candidates.first['content'] as Map?;
    final parts = content?['parts'] as List? ?? [];
    final answer = parts
        .where((part) => part['thought'] != true)
        .map((part) => part['text'])
        .whereType<String>()
        .join('\n')
        .trim();
    if (answer.isEmpty) {
      throw const GeminiFailure(
        'Gemini не вернул текст. Уточните запрос или приложите другое фото.',
      );
    }
    return answer;
  }

  GeminiFailure _failure(
    int status,
    Map<String, dynamic> data,
    String? retryHeader,
  ) {
    final details = (data['error'] as Map?)?['details'] as List? ?? [];
    String? reason;
    double? retry = double.tryParse(retryHeader ?? '');
    for (final detail in details.whereType<Map>()) {
      final delay = detail['retryDelay'];
      if (delay is String && delay.endsWith('s')) {
        retry = double.tryParse(delay.substring(0, delay.length - 1)) ?? retry;
      }
      if (detail['reason'] is String) reason = detail['reason'] as String;
    }
    if (status == 429) {
      final seconds = retry != null && retry.isFinite
          ? retry.ceil().clamp(1, 86400)
          : 60;
      return GeminiFailure(
        'Достигнут лимит Gemini. Дождитесь сброса квоты и проверьте лимиты проекта в Google AI Studio.',
        retryAfter: Duration(seconds: seconds),
      );
    }
    if (reason == 'API_KEY_INVALID' || status == 401 || status == 403) {
      return const GeminiFailure(
        'Gemini отклонил доступ. Проверьте API-ключ, регион и ограничения проекта.',
      );
    }
    if (status == 404) {
      return const GeminiFailure(
        'Модель Gemini Flash-Lite недоступна для этого ключа или региона.',
      );
    }
    if (status == 400) {
      return const GeminiFailure(
        'Gemini отклонил запрос. Проверьте доступность бесплатного тарифа в вашем регионе и формат фото.',
      );
    }
    return GeminiFailure(
      status >= 500
          ? 'Gemini временно недоступен.'
          : 'Запрос Gemini не выполнен (HTTP $status).',
    );
  }
}
