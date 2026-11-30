import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../../core/api_config.dart';
import '../../../core/auth_headers.dart';
import '../models/resume.dart';

/// Endpoints /resumes. Todos mandan el token de Firebase: el backend lo
/// valida y solo devuelve los CVs de ese usuario.
class ResumeService {
  static const _timeout = Duration(seconds: 20);
  static const _aiTimeout = Duration(seconds: 60); // la revisión usa IA

  Future<Map<String, String>> _auth() => authHeaders();

  /// GET /resumes
  Future<List<Resume>> getResumes() async {
    final response = await _send(
      () async => http
          .get(Uri.parse('$apiBaseUrl/resumes'), headers: await _auth())
          .timeout(_timeout),
    );
    _check(response, 200);
    final List<dynamic> json = jsonDecode(utf8.decode(response.bodyBytes));
    return json.map((r) => Resume.fromJson(r)).toList();
  }

  /// POST /resumes (multipart, campo "file")
  Future<Resume> upload(String fileName, List<int> bytes) async {
    final request =
        http.MultipartRequest('POST', Uri.parse('$apiBaseUrl/resumes'))
          ..headers.addAll(await _auth())
          ..files.add(
            http.MultipartFile.fromBytes('file', bytes, filename: fileName),
          );
    final response = await _send(
      () async =>
          http.Response.fromStream(await request.send().timeout(_aiTimeout)),
    );
    _check(response, 201);
    return Resume.fromJson(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  /// DELETE /resumes/{id}
  Future<void> delete(int id) async {
    final response = await _send(
      () async => http
          .delete(Uri.parse('$apiBaseUrl/resumes/$id'), headers: await _auth())
          .timeout(_timeout),
    );
    _check(response, 204);
  }

  /// POST /resumes/{id}/reviews?vacancyId=
  Future<ResumeReview> review(int id, {int? vacancyId}) async {
    final uri = Uri.parse('$apiBaseUrl/resumes/$id/reviews').replace(
      queryParameters: vacancyId == null ? null : {'vacancyId': '$vacancyId'},
    );
    final response = await _send(
      () async => http.post(uri, headers: await _auth()).timeout(_aiTimeout),
    );
    _check(response, 201);
    return ResumeReview.fromJson(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  /// GET /resumes/{id}/reviews/latest (null si aún no tiene revisión)
  Future<ResumeReview?> latestReview(int id) async {
    final response = await _send(
      () async => http
          .get(
            Uri.parse('$apiBaseUrl/resumes/$id/reviews/latest'),
            headers: await _auth(),
          )
          .timeout(_timeout),
    );
    if (response.statusCode == 404) return null;
    _check(response, 200);
    return ResumeReview.fromJson(jsonDecode(utf8.decode(response.bodyBytes)));
  }

  /// Convierte fallas de red en un mensaje entendible.
  Future<http.Response> _send(Future<http.Response> Function() call) async {
    try {
      return await call();
    } on TimeoutException {
      throw Exception('El servidor tardó demasiado. Intenta de nuevo.');
    } on Exception catch (e) {
      if (e.toString().contains('sesión')) rethrow;
      throw Exception('Servidor no disponible');
    }
  }

  void _check(http.Response response, int expected) {
    if (response.statusCode == expected) return;
    String? message;
    try {
      message =
          jsonDecode(utf8.decode(response.bodyBytes))['message'] as String?;
    } catch (_) {}
    throw Exception(switch (response.statusCode) {
      400 => message ?? 'El archivo no es válido.',
      401 => 'Tu sesión expiró. Vuelve a iniciar sesión.',
      404 => 'El CV ya no existe.',
      413 => 'El PDF pesa más de 5 MB.',
      429 => 'Muchas revisiones seguidas. Espera un minuto.',
      503 => 'La IA no está disponible en este momento.',
      _ => 'Error ${response.statusCode} del servidor.',
    });
  }
}
