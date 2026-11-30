import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// Inicio de sesión con Google:
/// 1. google_sign_in abre la ventana de Google y devuelve un idToken.
/// 2. Con ese token se crea una credencial de Firebase y se inicia sesión.
/// Así el usuario de Google también tiene uid de Firebase y la API lo acepta.
class GoogleAuth {
  GoogleAuth._();

  static bool _initialized = false;

  /// Devuelve null si la persona cierra la ventana de Google.
  static Future<UserCredential?> signIn() async {
    final google = GoogleSignIn.instance;
    if (!_initialized) {
      // En iOS el client ID se lee de GIDClientID en Info.plist
      await google.initialize();
      _initialized = true;
    }
    try {
      final account = await google.authenticate();
      final credential = GoogleAuthProvider.credential(
        idToken: account.authentication.idToken,
      );
      return await FirebaseAuth.instance.signInWithCredential(credential);
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  /// Cierra la sesión de Firebase y la de Google (para poder elegir
  /// otra cuenta la próxima vez).
  static Future<void> signOut() async {
    await FirebaseAuth.instance.signOut();
    if (_initialized) await GoogleSignIn.instance.signOut();
  }
}
