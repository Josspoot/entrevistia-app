import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../auth/services/google_auth.dart';
import '../../../core/app_colors.dart';
import '../../../shared/brand/brand.dart';
import '../../../shared/character/blob_character.dart';
import '../../../shared/voice/mic_button.dart';
import '../../vacancies/models/vacancy.dart';
import '../../vacancies/screens/vacancy_detail_screen.dart';
import '../../vacancies/screens/vacancy_form_screen.dart';
import '../../vacancies/services/vacancy_service.dart';
import '../../vacancies/widgets/vacancy_card.dart';

/// Pantalla principal: catálogo de vacantes que viene de la API
/// de Spring Boot, con búsqueda por puesto y filtro por área.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  final _service = VacancyService();
  final _searchController = TextEditingController();
  Timer? _debounce;

  List<Category> _categories = [];
  List<Vacancy> _vacancies = [];
  int? _selectedCategoryId; // null = todas las áreas
  bool _loading = true;
  String? _error;

  // Entrada: el encabezado aparece y la hoja blanca sube
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..forward();

  @override
  void initState() {
    super.initState();
    _loadCategories();
    _loadVacancies();
  }

  @override
  void dispose() {
    _enter.dispose();
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    try {
      final categories = await _service.getCategories();
      if (mounted) setState(() => _categories = categories);
    } catch (_) {
      // Sin categorías solo se ocultan los filtros; la lista sigue
    }
  }

  Future<void> _loadVacancies() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final vacancies = await _service.getVacancies(
        search: _searchController.text,
        categoryId: _selectedCategoryId,
      );
      if (!mounted) return;
      setState(() => _vacancies = vacancies);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Servidor no disponible');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Espera 400 ms después de la última tecla antes de consultar,
  /// para no hacer una petición por cada letra.
  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _loadVacancies);
  }

  void _selectCategory(int? id) {
    setState(() => _selectedCategoryId = id);
    _loadVacancies();
  }

  /// Abre el detalle; si ahí se editó o eliminó, recarga la lista.
  Future<void> _openDetail(Vacancy vacancy) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => VacancyDetailScreen(vacancy: vacancy)),
    );
    if (changed == true) _loadVacancies();
  }

  /// Abre el formulario vacío; si se creó la vacante, recarga la lista.
  Future<void> _openCreate() async {
    final created = await Navigator.push<Vacancy>(
      context,
      MaterialPageRoute(builder: (_) => const VacancyFormScreen()),
    );
    if (created != null) _loadVacancies();
  }

  Future<void> _signOut() async {
    await GoogleAuth.signOut(); // Firebase + Google
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(context, '/login', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final topInset = MediaQuery.paddingOf(context).top; // barra de estado
    // Entrada: todo aparece y sube un poco
    final enter = CurvedAnimation(parent: _enter, curve: Curves.easeOutCubic);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Íconos de la barra de estado que contrasten con el fondo
      value: AppColors.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: AppColors.background,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _openCreate,
          backgroundColor: AppColors.ink,
          foregroundColor: Colors.white,
          icon: const Icon(Icons.add),
          label: const Text('Vacante'),
        ),
        body: SlideTransition(
          position: Tween(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(enter),
          child: FadeTransition(
            opacity: enter,
            child: _buildScroll(user?.email ?? '', topInset),
          ),
        ),
      ),
    );
  }

  /// Todo es un solo scroll (slivers):
  /// 1. Parte oscura (logo + encabezado): se encoge al subir y queda fija.
  /// 2. Buscador y filtros: fijos debajo de la parte oscura.
  /// 3. Lista sobre fondo claro, pegada al buscador (una sola hoja).
  /// Como todo es el mismo scroll, el tamaño del encabezado no puede
  /// "pelearse" con la lista.
  Widget _buildScroll(String email, double topInset) {
    final top = _TopDelegate(
      topInset: topInset,
      email: email,
      count: _loading || _error != null ? null : _vacancies.length,
      onSignOut: _signOut,
    );
    return RefreshIndicator(
      onRefresh: _loadVacancies,
      edgeOffset: top.maxExtent,
      child: CustomScrollView(
        // Sin rebote de iOS: así los encabezados fijos y la lista nunca
        // se separan. AlwaysScrollable deja jalar para refrescar.
        physics: const ClampingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverPersistentHeader(pinned: true, delegate: top),
          SliverPersistentHeader(
            pinned: true,
            delegate: _SearchDelegate(
              height: _categories.isEmpty ? 92 : 140,
              child: _buildSearch(),
            ),
          ),
          ..._buildBody(),
        ],
      ),
    );
  }

  /// Buscador y filtros por área.
  Widget _buildSearch() {
    // Mismo color que el fondo: el buscador fijo no deja cortes
    return ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar puesto…',
                prefixIcon: const Icon(Icons.search),
                // Búsqueda por voz: lo dictado se escribe en el buscador
                suffixIcon: MicButton(
                  onText: (text, isFinal) {
                    _searchController.text = text;
                    if (isFinal) _loadVacancies();
                  },
                ),
              ),
            ),
          ),
          if (_categories.isNotEmpty) _buildCategoryChips(),
        ],
      ),
    );
  }

  Widget _buildCategoryChips() {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _chip('Todas', null),
          for (final category in _categories) _chip(category.name, category.id),
        ],
      ),
    );
  }

  Widget _chip(String label, int? id) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _selectedCategoryId == id,
        showCheckmark: false,
        // Seleccionado: pastilla oscura con texto blanco
        selectedColor: AppColors.ink,
        backgroundColor: AppColors.surface,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w600,
          color: _selectedCategoryId == id
              ? Colors.white
              : AppColors.textPrimary,
        ),
        side: BorderSide(color: AppColors.border),
        shape: const StadiumBorder(),
        onSelected: (_) => _selectCategory(id),
      ),
    );
  }

  /// Lista de vacantes (o mensaje) sobre fondo claro. SliverFillRemaining
  /// rellena lo que sobra abajo para que la hoja blanca llegue al final.
  List<Widget> _buildBody() {
    Widget fill(Widget child) => SliverFillRemaining(
      hasScrollBody: false,
      child: ColoredBox(color: AppColors.background, child: child),
    );

    if (_loading && _vacancies.isEmpty) {
      return [fill(const Center(child: CircularProgressIndicator()))];
    }
    if (_error != null) {
      return [
        fill(
          _Message(
            icon: Icons.wifi_off,
            text: _error!,
            action: FilledButton(
              onPressed: _loadVacancies,
              child: const Text('Reintentar'),
            ),
          ),
        ),
      ];
    }
    if (_vacancies.isEmpty) {
      return [
        fill(
          const _Message(
            icon: Icons.search_off,
            text: 'No hay vacantes con esos filtros.',
          ),
        ),
      ];
    }
    return [
      SliverList.builder(
        itemCount: _vacancies.length,
        // Cada tarjeta lleva su fondo claro: así no quedan huecos oscuros
        itemBuilder: (_, i) => ColoredBox(
          color: AppColors.background,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, i == 0 ? 8 : 6, 16, 6),
            child: VacancyCard(
              vacancy: _vacancies[i],
              onTap: () => _openDetail(_vacancies[i]),
            ),
          ),
        ),
      ),
      // Rellena hasta abajo y deja espacio para el botón + y la barra
      fill(const SizedBox(height: 96)),
    ];
  }
}

/// Parte de arriba: logo, botón de salir y el encabezado "Vacantes",
/// que se encoge de [maxExtent] a [minExtent] al subir.
/// Tiene su propio fondo, así lo que pasa por debajo no se ve.
class _TopDelegate extends SliverPersistentHeaderDelegate {
  static const _toolbar = 56.0;
  static const _headerMax = 148.0;
  static const _headerMin = 52.0;

  final double topInset;
  final String email;
  final int? count;
  final VoidCallback onSignOut;

  const _TopDelegate({
    required this.topInset,
    required this.email,
    required this.count,
    required this.onSignOut,
  });

  @override
  double get maxExtent => topInset + _toolbar + _headerMax;

  @override
  double get minExtent => topInset + _toolbar + _headerMin;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    // 0 = grande, 1 = compacto, según cuánto se ha subido
    final t = (shrinkOffset / (maxExtent - minExtent)).clamp(0.0, 1.0);
    return ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          SizedBox(height: topInset),
          SizedBox(
            height: _toolbar,
            child: Row(
              children: [
                const SizedBox(width: 20),
                const Wordmark(fontSize: 20, onLight: true),
                const Spacer(),
                IconButton(
                  icon: Icon(Icons.logout, color: AppColors.textPrimary),
                  tooltip: 'Cerrar sesión',
                  onPressed: onSignOut,
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          // El encabezado mide lo suyo y se recorta al alto disponible,
          // así nunca se desborda en los tamaños intermedios
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.bottomLeft,
                minHeight: 0,
                maxHeight: double.infinity,
                child: _Header(email: email, count: count, collapse: t),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  bool shouldRebuild(_TopDelegate old) =>
      old.email != email || old.count != count || old.topInset != topInset;
}

/// Buscador y filtros: quedan fijos arriba al hacer scroll.
class _SearchDelegate extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;

  const _SearchDelegate({required this.height, required this.child});

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      SizedBox.expand(child: child);

  @override
  bool shouldRebuild(_SearchDelegate old) => true; // cambia con los filtros
}

/// Saludo con el blob (tócalo: reacciona y cambia de color).
/// Con [collapse] de 0 a 1 se minimiza: el correo se oculta y el
/// título, la disponibilidad y el blob se hacen más chicos, pero
/// siempre siguen a la vista.
class _Header extends StatelessWidget {
  final String email;
  final int? count; // null mientras carga
  final double collapse;

  const _Header({
    required this.email,
    required this.count,
    required this.collapse,
  });

  @override
  Widget build(BuildContext context) {
    final t = Curves.easeOut.transform(collapse);
    // lerpDouble(a, b, t): valor entre a (grande) y b (compacto)
    double size(double big, double small) => lerpDouble(big, small, t)!;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, size(4, 0), 20, size(20, 6)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // El correo se desvanece y se cierra su espacio
                ClipRect(
                  child: Align(
                    alignment: Alignment.topLeft,
                    heightFactor: 1 - t,
                    child: Opacity(
                      opacity: 1 - t,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          email,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Text(
                  'Vacantes',
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: size(34, 20),
                    fontWeight: FontWeight.w800,
                    height: 1.05,
                  ),
                ),
                SizedBox(height: size(4, 0)),
                Text(
                  count == null
                      ? 'Encuentra tu próxima entrevista'
                      : '$count disponibles para practicar',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: size(14, 12),
                  ),
                ),
              ],
            ),
          ),
          Halo(
            size: size(120, 40),
            child: BlobCharacter(size: size(84, 30)),
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget? action;

  const _Message({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.textHint),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
