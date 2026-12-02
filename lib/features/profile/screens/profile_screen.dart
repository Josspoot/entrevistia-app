import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/services/google_auth.dart';
import '../../../core/app_colors.dart';
import '../../../core/app_settings.dart';
import '../../../shared/brand/brand.dart';
import '../../../shared/character/blob_character.dart';
import '../../resumes/services/resume_service.dart';

/// Configuración: gafete con los datos de Firebase (currentUser) y
/// grupos de opciones. Las preferencias se guardan en el teléfono
/// (AppSettings); cuenta y CVs se cambian en Firebase y en la API.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _appVersion = '0.2.0';
  static const _languages = {
    'es_MX': 'Español (México)',
    'en_US': 'English (US)',
  };
  static final _rates = {0.4: 'Lenta', 0.5: 'Normal', 0.6: 'Rápida'};
  static const _voices = {
    'Kore': 'Kore · femenina, clara',
    'Aoede': 'Aoede · femenina, cercana',
    'Puck': 'Puck · masculina, animada',
    'Charon': 'Charon · masculina, tranquila',
  };
  static const _themes = {
    'light': 'Claro',
    'dark': 'Oscuro',
    'system': 'Automático (según el teléfono)',
  };
  static const _questionOptions = {
    3: '3 preguntas (rápida)',
    5: '5 preguntas (normal)',
    8: '8 preguntas (completa)',
  };

  User? get _user => FirebaseAuth.instance.currentUser;

  // ── Cuenta ─────────────────────────────────────────────

  /// Cambia el nombre que se muestra en el gafete (displayName de Firebase).
  Future<void> _editName() async {
    final controller = TextEditingController(text: _user?.displayName ?? '');
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tu nombre'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(hintText: 'Cómo quieres aparecer'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      await _user?.updateDisplayName(name);
      await _user?.reload();
      if (mounted) setState(() {});
      _snack('Nombre actualizado.');
    } on FirebaseAuthException {
      _snack('No se pudo guardar el nombre.');
    }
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

  /// Borra los CVs del usuario en la API y luego su cuenta de Firebase.
  Future<void> _deleteAccount() async {
    final ok = await _confirm(
      'Eliminar cuenta',
      'Se borrarán tu cuenta, tus CVs y sus revisiones. No se puede deshacer.',
      'Eliminar',
    );
    if (!ok) return;
    try {
      await _deleteAllResumes();
      await _user?.delete();
      await GoogleAuth.signOut();
      if (!mounted) return;
      Navigator.of(
        context,
        rootNavigator: true,
      ).pushNamedAndRemoveUntil('/login', (_) => false);
    } on FirebaseAuthException catch (e) {
      // Firebase pide un inicio de sesión reciente para borrar la cuenta
      _snack(
        e.code == 'requires-recent-login'
            ? 'Por seguridad, cierra sesión, vuelve a entrar y repite.'
            : 'No se pudo eliminar la cuenta.',
      );
    } catch (_) {
      _snack('No se pudo eliminar la cuenta. Revisa tu conexión.');
    }
  }

  // ── Datos ──────────────────────────────────────────────

  Future<void> _deleteAllResumes() async {
    final service = ResumeService();
    for (final resume in await service.getResumes()) {
      await service.delete(resume.id);
    }
  }

  Future<void> _confirmDeleteResumes() async {
    final ok = await _confirm(
      'Borrar mis CVs',
      'Se borrarán todos tus CVs y sus revisiones del servidor.',
      'Borrar',
    );
    if (!ok) return;
    try {
      await _deleteAllResumes();
      _snack('Tus CVs se borraron.');
    } catch (_) {
      _snack('No se pudieron borrar. Revisa tu conexión.');
    }
  }

  Future<void> _resetSettings() async {
    final ok = await _confirm(
      'Restablecer configuración',
      'Las opciones de esta pantalla regresan a como venían.',
      'Restablecer',
    );
    if (!ok) return;
    await AppSettings.reset();
    if (mounted) setState(() {});
    _snack('Configuración restablecida.');
  }

  // ── Personaje y preferencias ───────────────────────────

  void _newBlob() {
    setState(() => BlobLook.session = BlobLook.random());
    // Si el blob está fijo, se guarda el nuevo como el de siempre
    if (!AppSettings.randomBlob) AppSettings.saveBlob(BlobLook.session);
  }

  /// Hoja inferior para elegir una opción de [options].
  Future<T?> _choose<T>(String title, Map<T, String> options, T current) {
    return showModalBottomSheet<T>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: RadioGroup<T>(
          groupValue: current,
          onChanged: (value) => Navigator.pop(context, value),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final entry in options.entries)
                RadioListTile<T>(value: entry.key, title: Text(entry.value)),
            ],
          ),
        ),
      ),
    );
  }

  // ── Ayudantes ──────────────────────────────────────────

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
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
        // Abajo: espacio para la barra flotante
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // La key cambia con el blob para que el gafete lo redibuje
          KeyedSubtree(
            key: ObjectKey(BlobLook.session),
            child: _Badge(user: _user),
          ),
          _Group(
            title: 'Cuenta',
            children: [
              ListTile(
                leading: const Icon(Icons.badge_outlined),
                title: const Text('Nombre'),
                subtitle: Text(
                  _user?.displayName?.isNotEmpty == true
                      ? _user!.displayName!
                      : 'Sin nombre',
                ),
                trailing: const Icon(Icons.edit_outlined, size: 20),
                onTap: _editName,
              ),
              if (hasPassword)
                ListTile(
                  leading: const Icon(Icons.lock_reset),
                  title: const Text('Cambiar contraseña'),
                  subtitle: const Text('Te mandamos un enlace a tu correo'),
                  onTap: _changePassword,
                ),
              ListTile(
                leading: const Icon(Icons.login),
                title: const Text('Inicio de sesión'),
                subtitle: Text(
                  _user?.providerData.any(
                            (p) => p.providerId == 'google.com',
                          ) ??
                          false
                      ? 'Con Google'
                      : 'Con correo y contraseña',
                ),
              ),
            ],
          ),
          _Group(
            title: 'Entrevista y voz',
            children: [
              ListTile(
                leading: const Icon(Icons.quiz_outlined),
                title: const Text('Preguntas por entrevista'),
                subtitle: Text(
                  _questionOptions[AppSettings.interviewQuestions] ?? '',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final n = await _choose(
                    'Preguntas por entrevista',
                    _questionOptions,
                    AppSettings.interviewQuestions,
                  );
                  if (n != null) {
                    setState(() => AppSettings.interviewQuestions = n);
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.record_voice_over_outlined),
                title: const Text('Voz en llamada'),
                subtitle: Text(
                  _voices[AppSettings.liveVoice] ?? AppSettings.liveVoice,
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final v = await _choose(
                    'Voz del asistente en llamada',
                    _voices,
                    AppSettings.liveVoice,
                  );
                  if (v != null) setState(() => AppSettings.liveVoice = v);
                },
              ),
              SwitchListTile(
                secondary: const Icon(Icons.volume_up_outlined),
                title: const Text('Leer preguntas en voz alta'),
                subtitle: const Text('El entrevistador te habla'),
                value: AppSettings.readAloud,
                onChanged: (v) => setState(() => AppSettings.readAloud = v),
              ),
              ListTile(
                leading: const Icon(Icons.speed),
                title: const Text('Velocidad de la voz'),
                subtitle: Text(_rates[AppSettings.voiceRate] ?? 'Normal'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final r = await _choose(
                    'Velocidad de la voz',
                    _rates,
                    AppSettings.voiceRate,
                  );
                  if (r != null) setState(() => AppSettings.voiceRate = r);
                },
              ),
              ListTile(
                leading: const Icon(Icons.mic_none),
                title: const Text('Idioma del dictado por voz'),
                subtitle: Text(_languages[AppSettings.speechLocale] ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final l = await _choose(
                    'Idioma del dictado',
                    _languages,
                    AppSettings.speechLocale,
                  );
                  if (l != null) setState(() => AppSettings.speechLocale = l);
                },
              ),
            ],
          ),
          _Group(
            title: 'Personaje y apariencia',
            children: [
              ListTile(
                leading: Icon(
                  AppColors.dark ? Icons.dark_mode : Icons.light_mode_outlined,
                ),
                title: const Text('Tema'),
                subtitle: Text(_themes[AppSettings.themeMode.value] ?? ''),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final mode = await _choose(
                    'Tema',
                    _themes,
                    AppSettings.themeMode.value,
                  );
                  // main.dart escucha el cambio y redibuja toda la app
                  if (mode != null) {
                    setState(() => AppSettings.setThemeMode(mode));
                  }
                },
              ),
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
              SwitchListTile(
                secondary: const Icon(Icons.play_circle_outline),
                title: const Text('Animación de bienvenida'),
                subtitle: const Text('El logo grande al abrir la app'),
                value: AppSettings.showIntro,
                onChanged: (v) => setState(() => AppSettings.showIntro = v),
              ),
            ],
          ),
          _Group(
            title: 'Datos y privacidad',
            children: [
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacidad de tus datos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showInfo(
                  'Privacidad de tus datos',
                  'De tu CV solo guardamos el texto, ligado a tu cuenta: nadie más '
                      'puede verlo y lo puedes borrar cuando quieras.\n\n'
                      'Las conversaciones con el asistente y las entrevistas no se '
                      'guardan: se borran al cerrar la pantalla.\n\n'
                      'El análisis lo hace Gemini (Google). En su plan gratuito, Google '
                      'puede usar lo que se envía para mejorar sus productos, así que '
                      'durante las pruebas usa un CV ficticio.',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.delete_sweep_outlined),
                title: const Text('Borrar todos mis CVs'),
                subtitle: const Text('También sus revisiones'),
                onTap: _confirmDeleteResumes,
              ),
              ListTile(
                leading: const Icon(Icons.restart_alt),
                title: const Text('Restablecer configuración'),
                onTap: _resetSettings,
              ),
            ],
          ),
          _Group(
            title: 'Acerca de',
            children: [
              ListTile(
                leading: const Icon(Icons.help_outline),
                title: const Text('Cómo funciona'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showInfo(
                  'Cómo funciona',
                  '1. Busca vacantes por puesto, área o con tu voz.\n'
                      '2. Sube tu CV en PDF y la IA lo califica contra una vacante.\n'
                      '3. Practica una entrevista por voz basada en tu CV.\n'
                      '4. Pregúntale al asistente por vacantes del catálogo.',
                ),
              ),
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
          const SizedBox(height: 8),
          TextButton(
            onPressed: _deleteAccount,
            style: TextButton.styleFrom(foregroundColor: AppColors.textHint),
            child: const Text('Eliminar mi cuenta'),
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
            style: TextStyle(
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
            side: BorderSide(color: AppColors.border),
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

    // El fondo va en Positioned.fill: así el alto lo decide el contenido
    // (NightBackground solo, dentro de una lista, pedía alto infinito)
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: Stack(
        children: [
          const Positioned.fill(child: NightBackground()),
          Padding(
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
                      child: Text(
                        'CANDIDATO',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                          color: AppColors.onPastel,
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
        ],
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
