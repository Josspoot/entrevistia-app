import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/api_config.dart';
import '../../../core/auth_headers.dart';

/// Un mensaje del chat. role: 'user' o 'assistant'.
class ChatMessage {
  final String role;
  final String text;
  final List<int> vacancyIds;
  final bool isError; // los errores se muestran pero no se mandan a la IA

  const ChatMessage({
    required this.role,
    required this.text,
    this.vacancyIds = const [],
    this.isError = false,
  });

  bool get isUser => role == 'user';

  Map<String, dynamic> toJson() => {'role': role, 'text': text};
}

/// Llama a POST /assistant/messages. La llave de Gemini está en el
/// backend: la app solo manda la conversación.
class AssistantService {
  // La IA puede tardar más que un GET normal
  static const _timeout = Duration(seconds: 45);

  /// Regresa la respuesta y el id de la conversación donde se guardó
  /// (null en el primer mensaje; después se manda el que regresó).
  Future<(ChatMessage, int?)> ask(
    List<ChatMessage> conversation, {
    int? conversationId,
  }) async {
    final history = conversation
        .where((m) => !m.isError)
        .toList()
        // Solo los últimos 20 mensajes, igual que el límite del backend
        .reversed
        .take(20)
        .toList()
        .reversed;

    final headers = {
      'Content-Type': 'application/json',
      ...await authHeaders(), // fuera del try: si no hay sesión, se avisa así
    };
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$apiBaseUrl/assistant/messages'),
            headers: headers,
            body: jsonEncode({
              'messages': [for (final m in history) m.toJson()],
              'conversationId': conversationId,
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('El asistente tardó demasiado. Intenta de nuevo.');
    } catch (_) {
      throw Exception('Servidor no disponible');
    }

    if (response.statusCode != 200) {
      throw Exception(switch (response.statusCode) {
        401 => 'Tu sesión expiró. Vuelve a iniciar sesión.',
        429 => 'Hiciste muchas preguntas seguidas. Espera un minuto.',
        503 => 'El asistente no está disponible en este momento.',
        _ => 'Error ${response.statusCode} del asistente.',
      });
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes));
    final answer = ChatMessage(
      role: 'assistant',
      text: json['reply'] as String,
      vacancyIds: (json['vacancyIds'] as List).cast<int>(),
    );
    return (answer, json['conversationId'] as int?);
  }
}
