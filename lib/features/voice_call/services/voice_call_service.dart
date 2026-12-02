import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/api_config.dart';
import '../../../core/auth_headers.dart';
import '../../assistant/services/assistant_service.dart';

/// Datos para abrir la llamada: token temporal de un solo uso y el modelo
/// que el servidor dejó fijado en él (junto con la voz y las instrucciones).
class VoiceSession {
  final String token;
  final String model;

  const VoiceSession(this.token, this.model);
}

/// Datos de una entrevista por llamada: CV, vacante (opcional) y preguntas.
class InterviewCall {
  final int resumeId;
  final int? vacancyId;
  final String title; // puesto o "Entrevista general"
  final int questions;

  const InterviewCall({
    required this.resumeId,
    required this.vacancyId,
    required this.title,
    required this.questions,
  });
}

/// Habla con el backend: POST /voice/session y POST /voice/transcript.
/// La llave de Gemini nunca llega a la app.
class VoiceCallService {
  static const _timeout = Duration(seconds: 60);

  /// Sin [interview]: llamada con el asistente de vacantes.
  Future<VoiceSession> startSession(
    String voice, {
    InterviewCall? interview,
  }) async {
    final headers = await authHeaders();
    final query = {
      'voice': voice,
      if (interview != null) ...{
        'mode': 'interview',
        'resumeId': '${interview.resumeId}',
        if (interview.vacancyId != null) 'vacancyId': '${interview.vacancyId}',
        'questions': '${interview.questions}',
      },
    };
    final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('$apiBaseUrl/voice/session')
                .replace(queryParameters: query),
            headers: headers,
          )
          .timeout(_timeout);
    } catch (_) {
      throw Exception('Servidor no disponible');
    }
    if (response.statusCode != 200) {
      throw Exception(switch (response.statusCode) {
        401 => 'Tu sesión expiró. Vuelve a iniciar sesión.',
        404 => 'No se encontró el CV.',
        429 => 'Se alcanzó el límite de la IA. Intenta en un minuto.',
        _ => 'No se pudo iniciar la llamada (${response.statusCode}).',
      });
    }
    final json = jsonDecode(utf8.decode(response.bodyBytes));
    return VoiceSession(json['token'] as String, json['model'] as String);
  }

  /// Guarda lo que se dijo en la llamada en el historial del asistente.
  Future<void> saveTranscript(
    List<ChatMessage> turns, {
    InterviewCall? interview,
  }) async {
    final headers = {
      'Content-Type': 'application/json',
      ...await authHeaders(),
    };
    final response = await http
        .post(
          Uri.parse('$apiBaseUrl/voice/transcript'),
          headers: headers,
          body: jsonEncode({
            'turns': [for (final t in turns) t.toJson()],
            'type': interview == null ? 'ASSISTANT' : 'INTERVIEW',
            'resumeId': interview?.resumeId,
            'vacancyId': interview?.vacancyId,
          }),
        )
        .timeout(_timeout);
    if (response.statusCode != 200) {
      throw Exception(
        'No se pudo guardar la llamada (${response.statusCode}).',
      );
    }
  }
}
