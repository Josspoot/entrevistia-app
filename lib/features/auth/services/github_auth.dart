import 'package:firebase_auth/firebase_auth.dart';

/// Inicio de sesión con GitHub:
/// 1. Firebase abre la página de GitHub (OAuth) en un navegador dentro de la app.
/// 2. GitHub regresa a la URL /__/auth/handler de Firebase con un código.
/// 3. Firebase cambia ese código por un token de GitHub y crea/inicia el usuario.
/// El Client Secret vive solo en Firebase, nunca en la app.
/// El usuario queda con uid de Firebase, así que la API lo acepta igual.
class GithubAuth {
  GithubAuth._();

  /// Devuelve null si la persona cierra la ventana de GitHub.
  static Future<UserCredential?> signIn() async {
    final provider = GithubAuthProvider()
      ..addScope('read:user')
      ..addScope('user:email');
    try {
      return await FirebaseAuth.instance.signInWithProvider(provider);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'web-context-canceled' ||
          e.code == 'canceled' ||
          e.code == 'web-context-cancelled') {
        return null;
      }
      rethrow;
    }
  }
}
