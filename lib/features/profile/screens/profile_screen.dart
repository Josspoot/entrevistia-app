import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/services/google_auth.dart';
import '../../../core/app_colors.dart';
import '../../../core/app_settings.dart';
import '../../../shared/brand/brand.dart';
import '../../../shared/character/blob_character.dart';

/// Configuración con el gafete de perfil, armado con
/// FirebaseAuth.instance.currentUser: avatar, correo, UID,
/// fecha de creación y cerrar sesión.
/// Debajo, las preferencias se guardan en el teléfono (AppSettings).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _appVersion = '0.1.0';
  static const _languages = {
    'es_MX': 'Español (México)',
    'en_US': 'English (US)',
  };

  User? get _user => FirebaseAuth.instance.currentUser;

  void _newBlob() {
    setState(() => BlobLook.session = BlobLook.random());
    // Si el blob está fijo, se guarda el nuevo como el de siempre
    if (!AppSettings.randomBlob) AppSettings.saveBlob(BlobLook.session);
  }

  Future<void> _chooseLanguage() async {
    final chosen = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<String>(
          groupValue: AppSettings.speechLocale,
          onChanged: (value) => Navigator.pop(context, value),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in _languages.entries)
                RadioListTile<String>(
                  value: entry.key,
                  title: Text(entry.value),
                ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null) setState(() => AppSettings.speechLocale = chosen);
  }

  /// Manda el correo de Firebase para crear una contraseña nueva.
  Future<void> _changePassword() async {
    final email = _user?.email;
    if (email == null) return;
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _snack('Te enviamos un correo a $email para cambiar tu contraseña.');
    } on FirebaseAuthException {
      _snack('No se pudo enviar el correo. Intenta más tarde.');
    }
  }

  void _showInfo(String title, String body) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }

  Future<void> _signOut() async {
    await GoogleAuth.signOut(); // Firebase + Google
    if (!mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).pushNamedAndRemoveUntil('/login', (_) => false);
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    // Solo las cuentas con correo y contraseña pueden cambiarla aquí
    final hasPassword =
        _user?.providerData.any((p) => p.providerId == 'password') ?? false;

    return Scaffold(
      appBar: AppBar(title: const Text('Configuración')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          // La key cambia con el blob para que el gafete lo redibuje
          KeyedSubtree(
            key: ObjectKey(BlobLook.session),
            child: _Badge(user: _user),
          ),
          _Group(
            title: 'Personaje',
            children: [
              ListTile(
                leading: const Icon(Icons.casino_outlined),
                title: const Text('Nuevo blob'),
                subtitle: const Text('Cambia su forma y su color'),
                onTap: _newBlob,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.shuffle),
                title: const Text('Blob al azar al abrir'),
                subtitle: Text(
                  AppSettings.randomBlob
                      ? 'Cada vez que abres la app sale uno distinto'
                      : 'Siempre usas el blob de arriba',
                ),
                value: AppSettings.randomBlob,
                onChanged: (v) => setState(() => AppSettings.randomBlob = v),
              ),
            ],
          ),
          _Group(
            title: 'Experiencia',
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.play_circle_outline),
                title: const Text('Animación de bienvenida'),
                subtitle: const Text('El logo grande al abrir la app'),
                value: AppSettings.showIntro,
                onChanged: (v) => setState(() => AppSettings.showIntro = v),
              ),
              ListTile(
                leading: const Icon(Icons.mic_none),
                title: const Text('Idioma del dictado por voz'),
                subtitle: Text(_languages[AppSettings.speechLocale] ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: _chooseLanguage,
              ),
            ],
          ),
          _Group(
            title: 'Seguridad',
            children: [
              if (hasPassword)
                ListTile(
                  leading: const Icon(Icons.lock_reset),
                  title: const Text('Cambiar contraseña'),
                  subtitle: const Text('Te mandamos un enlace a tu correo'),
                  onTap: _changePassword,
                ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacidad de tus datos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showInfo(
                  'Privacidad de tus datos',
                  'De tu CV solo guardamos el texto, ligado a tu cuenta: nadie más '
                      'puede verlo y lo puedes borrar cuando quieras desde "Mi CV".\n\n'
                      'El análisis lo hace Gemini (Google). En su plan gratuito, Google '
                      'puede usar lo que se envía para mejorar sus productos, así que '
                      'durante las pruebas usa un CV ficticio.',
                ),
              ),
            ],
          ),
          _Group(
            title: 'Acerca de',
            children: [
              const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('Versión'),
                trailing: Text(_appVersion),
              ),
              ListTile(
                leading: const Icon(Icons.favorite_border),
                title: const Text('Créditos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showInfo(
                  'Créditos',
                  'Personaje: blobatar (blobatar.dev), licencia MIT.\n'
                      'Inteligencia artificial: Gemini de Google.\n'
                      'Hecho con Flutter, Firebase, Spring Boot, PostgreSQL '
                      'y Supabase.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
            label: const Text('Cerrar sesión'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: const BorderSide(color: AppColors.error),
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grupo de opciones con título, en una tarjeta.
class _Group extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Group({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
          child: Text(
            title.toUpperCase(),
            style: const TextStyle(
              fontSize: 12,
              letterSpacing: 1,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AppColors.border),
          ),
          child: Column(
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 56),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Gafete: tarjeta tipo credencial con los datos del usuario de Firebase.
class _Badge extends StatelessWidget {
  final User? user;

  const _Badge({required this.user});

  @override
  Widget build(BuildContext context) {
    final email = user?.email ?? 'Sin correo';
    final name = user?.displayName?.isNotEmpty == true
        ? user!.displayName!
        : email.split('@').first;
    final photo = user?.photoURL;

    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: NightBackground(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Wordmark(fontSize: 16),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondary,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'CANDIDATO',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  // Foto de la cuenta (Google) o, si no hay, el blob
                  photo != null
                      ? CircleAvatar(
                          radius: 40,
                          backgroundImage: NetworkImage(photo),
                        )
                      : const Halo(size: 100, child: BlobCharacter(size: 70)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.onNight),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(color: Colors.white24, height: 1),
              const SizedBox(height: 12),
              _Field(
                label: 'UID',
                value: user?.uid ?? '—',
                copyable: user != null,
              ),
              _Field(
                label: 'Miembro desde',
                value: _date(user?.metadata.creationTime),
              ),
              _Field(
                label: 'Último acceso',
                value: _date(user?.metadata.lastSignInTime),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _date(DateTime? date) {
    if (date == null) return '—';
    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic',
    ];
    final d = date.toLocal();
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }
}

class _Field extends StatelessWidget {
  final String label;
  final String value;
  final bool copyable;

  const _Field({
    required this.label,
    required this.value,
    this.copyable = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(color: AppColors.onNight, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (copyable)
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('UID copiado')));
              },
              child: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.copy, size: 16, color: AppColors.onNight),
              ),
            ),
        ],
      ),
    );
  }
}
