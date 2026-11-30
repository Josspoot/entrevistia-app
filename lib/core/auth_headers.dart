import 'package:firebase_auth/firebase_auth.dart';

/// Encabezado con el token de Firebase del usuario actual.
/// El backend lo valida para crear, editar o borrar vacantes, usar el
/// asistente y manejar CVs.
Future<Map<String, String>> authHeaders() async {
  final token = await FirebaseAuth.instance.currentUser?.getIdToken();
  if (token == null) {
    throw Exception('Tu sesión expiró. Vuelve a iniciar sesión.');
  }
  return {'Authorization': 'Bearer $token'};
}
