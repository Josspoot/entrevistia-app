import Flutter
import FirebaseAuth
import UIKit

class SceneDelegate: FlutterSceneDelegate {

  // Con UIScene, iOS entrega aquí la URL de regreso del login con GitHub
  // (esquema app-1-...). El plugin de Firebase Auth solo la escucha en el
  // AppDelegate, así que se la pasamos a mano; si no, el login se queda cargando.
  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    for context in URLContexts where Auth.auth().canHandle(context.url) {
      return
    }
    super.scene(scene, openURLContexts: URLContexts)
  }
}
