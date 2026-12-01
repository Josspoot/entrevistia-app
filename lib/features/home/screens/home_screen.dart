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
  /// Abre la pestaña del asistente (lo pasa MainShell).
  final VoidCallback? onOpenAssistant;

  const HomeScreen({super.key, this.onOpenAssistant});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  final _service = VacancyService();
  final _searchController = TextEditingController();
  Timer? _debounce;

  List<Category> _categories = [];
  List<Vacancy> _vacancies = []; // lo que regresa la API (búsqueda + área)
  int? _selectedCategoryId; // null = todas las áreas

  // Filtros y orden que se aplican en la app sobre lo que ya llegó
  String? _mode; // null = cualquier modalidad
  int _minSalary = 0; // 0 = cualquier salario
  String _sort = 'relevance';

  static const _salaryOptions = {
    0: 'Cualquier salario',
    15000: r'$15,000 o más',
    20000: r'$20,000 o más',
    30000: r'$30,000 o más',
  };
  static const _sortOptions = {
    'relevance': 'Relevancia',
    'salaryDesc': 'Mayor salario',
    'salaryAsc': 'Menor salario',
    'openings': 'Más plazas',
  };

  /// Vacantes que se muestran: filtro de modalidad y salario + orden.
  List<Vacancy> get _visible {
    final list = _vacancies
        .where((v) => _mode == null || v.mode == _mode)
        .where((v) => v.salary >= _minSalary)
        .toList();
    switch (_sort) {
      case 'salaryDesc':
        list.sort((a, b) => b.salary.compareTo(a.salary));
      case 'salaryAsc':
        list.sort((a, b) => a.salary.compareTo(b.salary));
      case 'openings':
        list.sort((a, b) => b.openings.compareTo(a.openings));
    }
    return list;
  }

  bool get _hasFilters =>
      _selectedCategoryId != null || _mode != null || _minSalary > 0;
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

  void _clearFilters() {
    setState(() {
      _mode = null;
      _minSalary = 0;
    });
    _selectCategory(null);
  }

  /// Hoja inferior con opciones (para cada filtro desplegable).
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

  Future<void> _pickArea() async {
    // -1 representa "Todas" (RadioGroup no acepta null como opción)
    final id = await _choose<int>('Área', {
      -1: 'Todas las áreas',
      for (final c in _categories) c.id: c.name,
    }, _selectedCategoryId ?? -1);
    if (id != null) _selectCategory(id == -1 ? null : id);
  }

  Future<void> _pickMode() async {
    // Las modalidades salen de las vacantes que llegaron de la API
    final modes = {for (final v in _vacancies) v.mode}.toList()..sort();
    final m = await _choose<String>('Modalidad', {
      '': 'Cualquier modalidad',
      for (final mode in modes) mode: mode,
    }, _mode ?? '');
    if (m != null) setState(() => _mode = m.isEmpty ? null : m);
  }

  Future<void> _pickSalary() async {
    final v = await _choose<int>('Salario mensual', _salaryOptions, _minSalary);
    if (v != null) setState(() => _minSalary = v);
  }

  Future<void> _pickSort() async {
    final v = await _choose<String>('Ordenar por', _sortOptions, _sort);
    if (v != null) setState(() => _sort = v);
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
        // Botón flotante al centro que lleva al asistente con IA
        floatingActionButtonLocation: FloatingActionButtonLocation.centerFloat,
        floatingActionButton: widget.onOpenAssistant == null
            ? null
            : FloatingActionButton.extended(
                onPressed: widget.onOpenAssistant,
                backgroundColor: AppColors.ink,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                icon: const Icon(Icons.auto_awesome),
                label: const Text(
                  'Preguntar a la IA',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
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
      onCreate: _openCreate,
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
            delegate: _SearchDelegate(height: 172, child: _buildSearch()),
          ),
          ..._buildBody(),
        ],
      ),
    );
  }

  /// Buscador en forma de píldora, filtros desplegables y conteo con orden.
  Widget _buildSearch() {
    // Mismo color que el fondo: el buscador fijo no deja cortes
    final pill = OutlineInputBorder(
      borderRadius: BorderRadius.circular(30),
      borderSide: BorderSide.none,
    );
    return ColoredBox(
      color: AppColors.background,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Buscar puesto',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: AppColors.surface,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
                border: pill,
                enabledBorder: pill,
                focusedBorder: pill,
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
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _FilterButton(
                  icon: Icons.tune,
                  label: _hasFilters ? 'Quitar filtros' : 'Todos',
                  active: false,
                  onTap: _hasFilters ? _clearFilters : null,
                ),
                _FilterButton(
                  label: _selectedCategoryId == null
                      ? 'Área'
                      : _categories
                            .firstWhere(
                              (c) => c.id == _selectedCategoryId,
                              orElse: () => Category(id: -1, name: 'Área'),
                            )
                            .name,
                  active: _selectedCategoryId != null,
                  dropdown: true,
                  onTap: _categories.isEmpty ? null : _pickArea,
                ),
                _FilterButton(
                  label: _mode ?? 'Modalidad',
                  active: _mode != null,
                  dropdown: true,
                  onTap: _pickMode,
                ),
                _FilterButton(
                  label: _minSalary == 0
                      ? 'Salario'
                      : _salaryOptions[_minSalary]!,
                  active: _minSalary > 0,
                  dropdown: true,
                  onTap: _pickSalary,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 8, 0),
            child: Row(
              children: [
                Text(
                  _loading ? 'Cargando…' : '${_visible.length} vacantes',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: _pickSort,
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.keyboard_arrow_down, size: 20),
                  label: Text(_sortOptions[_sort]!),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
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
    final visible = _visible;
    if (visible.isEmpty) {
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
        itemCount: visible.length,
        // Cada tarjeta lleva su fondo claro: así no quedan huecos oscuros
        itemBuilder: (_, i) => ColoredBox(
          color: AppColors.background,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, i == 0 ? 8 : 8, 16, 8),
            child: VacancyCard(
              vacancy: visible[i],
              onTap: () => _openDetail(visible[i]),
            ),
          ),
        ),
      ),
      // Rellena hasta abajo y deja espacio para el botón flotante
      fill(const SizedBox(height: 110)),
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
  final VoidCallback onCreate;

  /// Tema con el que se dibujó: si cambia, hay que redibujar el fondo
  /// (si no, al cambiar de tema se quedaba un cuadro del color anterior).
  final bool dark = AppColors.dark;

  _TopDelegate({
    required this.topInset,
    required this.email,
    required this.count,
    required this.onSignOut,
    required this.onCreate,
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
                  icon: Icon(
                    Icons.add_circle_outline,
                    color: AppColors.textPrimary,
                  ),
                  tooltip: 'Nueva vacante',
                  onPressed: onCreate,
                ),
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
      old.email != email ||
      old.count != count ||
      old.topInset != topInset ||
      old.dark != dark;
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

/// Botón de filtro tipo píldora; con [dropdown] muestra una flecha.
/// Activo (con un valor elegido): fondo oscuro y texto blanco.
class _FilterButton extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool active;
  final bool dropdown;
  final VoidCallback? onTap;

  const _FilterButton({
    this.icon,
    required this.label,
    required this.active,
    this.dropdown = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : AppColors.textPrimary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: active ? AppColors.ink : AppColors.surface,
        shape: StadiumBorder(
          side: BorderSide(color: active ? AppColors.ink : AppColors.border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(fontWeight: FontWeight.w600, color: fg),
                ),
                if (dropdown) ...[
                  const SizedBox(width: 2),
                  Icon(Icons.keyboard_arrow_down, size: 18, color: fg),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
