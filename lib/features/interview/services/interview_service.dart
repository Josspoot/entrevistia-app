import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/api_config.dart';
import '../../../core/auth_headers.dart';
import '../../assistant/services/assistant_service.dart';

/// Turno del entrevistador: su texto y si la entrevista ya terminó.
class InterviewTurn {
  final String reply;
  final bool finished;
  final int? conversationId; // dónde se guardó en el historial

  const InterviewTurn(this.reply, this.finished, this.conversationId);
}

/// Llama a POST /interviews/messages. El backend arma la entrevista con
/// el CV guardado y la vacante; la app solo manda la conversación.
class InterviewService {
  static const _timeout = Duration(seconds: 60);

  /// Con [conversation] vacía, la IA hace la primera pregunta.
  Future<InterviewTurn> next({
    required int resumeId,
    int? vacancyId,
    required int questions,
    int? conversationId,
    required List<ChatMessage> conversation,
  }) async {
    final headers = {
      'Content-Type': 'application/json',
      ...await authHeaders(),
    };
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$apiBaseUrl/interviews/messages'),
            headers: headers,
            body: jsonEncode({
              'resumeId': resumeId,
              'vacancyId': vacancyId,
              'questions': questions,
              'conversationId': conversationId,
              'messages': [
                for (final m in conversation.where((m) => !m.isError))
                  m.toJson(),
              ],
            }),
          )
          .timeout(_timeout);
    } on TimeoutException {
      throw Exception('El entrevistador tardó demasiado. Intenta de nuevo.');
    } catch (_) {
      throw Exception('Servidor no disponible');
    }

    final json = jsonDecode(utf8.decode(response.bodyBytes));
    if (response.statusCode != 200) {
      // El backend manda {status, message}; si no, un texto genérico
      final message = json is Map ? json['message'] : null;
      throw Exception(
        response.statusCode == 401
            ? 'Tu sesión expiró. Vuelve a iniciar sesión.'
            : message ?? 'Error ${response.statusCode} del entrevistador.',
      );
    }
    return InterviewTurn(
      json['reply'] as String,
      json['finished'] as bool,
      json['conversationId'] as int?,
    );
  }
}
