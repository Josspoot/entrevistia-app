/// URL base de la API de Spring Boot.
///
/// Por defecto usa el servidor en la nube (Render). Para probar con la API
/// corriendo en la Mac se cambia en tiempo de compilación:
///
///   flutter run --dart-define=API_BASE_URL=http://MacBook-Air-de-Joss-2.local:8090
///
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://entrevistia-api.onrender.com',
);
