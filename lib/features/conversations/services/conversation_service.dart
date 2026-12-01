import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/api_config.dart';
import '../../../core/auth_headers.dart';
import '../../assistant/services/assistant_service.dart';

/// Una conversación guardada (para la lista del historial).
class ConversationSummary {
  final int id;
  final String type; // ASSISTANT o INTERVIEW
  final String title;
  final bool finished;
  final DateTime updatedAt;

  const ConversationSummary({
    required this.id,
    required this.type,
    required this.title,
    required this.finished,
    required this.updatedAt,
  });

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    return ConversationSummary(
      id: json['id'] as int,
      type: json['type'] as String,
      title: json['title'] as String,
      finished: json['finished'] as bool? ?? false,
      updatedAt: DateTime.parse(json['updatedAt'] as String).toLocal(),
    );
  }
}

/// Historial de chats: GET/DELETE /conversations. El backend solo regresa
/// las conversaciones del dueño del token.
class ConversationService {
  static const _timeout = Duration(seconds: 60);

  Future<List<ConversationSummary>> list(String type) async {
    final data = await _get('/conversations?type=$type') as List;
    return data
        .map((c) => ConversationSummary.fromJson(c as Map<String, dynamic>))
        .toList();
  }

  /// Mensajes de una conversación, en orden, listos para el chat.
  Future<List<ChatMessage>> messages(int id) async {
    final data = await _get('/conversations/$id') as Map<String, dynamic>;
    return [
      for (final m in data['messages'] as List)
        ChatMessage(
          role: m['role'] as String,
          text: m['text'] as String,
          vacancyIds: (m['vacancyIds'] as List? ?? []).cast<int>(),
        ),
    ];
  }

  Future<void> delete(int id) async {
    final http.Response response;
    try {
      response = await http
          .delete(
            Uri.parse('$apiBaseUrl/conversations/$id'),
            headers: await authHeaders(),
          )
          .timeout(_timeout);
    } catch (_) {
      throw Exception('Servidor no disponible');
    }
    if (response.statusCode != 204) {
      throw Exception('No se pudo borrar (${response.statusCode}).');
    }
  }

  Future<dynamic> _get(String path) async {
    final headers =
        await authHeaders(); // fuera del try: si no hay sesión, se avisa así
    final http.Response response;
    try {
      response = await http
          .get(Uri.parse('$apiBaseUrl$path'), headers: headers)
          .timeout(_timeout);
    } catch (_) {
      throw Exception('Servidor no disponible');
    }
    if (response.statusCode != 200) {
      throw Exception(switch (response.statusCode) {
        401 => 'Tu sesión expiró. Vuelve a iniciar sesión.',
        404 => 'La conversación ya no existe.',
        _ => 'Error ${response.statusCode} del servidor.',
      });
    }
    return jsonDecode(utf8.decode(response.bodyBytes));
  }
}
