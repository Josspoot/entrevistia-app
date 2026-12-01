import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../models/vacancy.dart';

/// Tarjeta de una vacante en el catálogo.
/// Muestra lo que pide la rúbrica: nombre, precio (salario),
/// stock (plazas) y categoría (área).
/// Arriba lleva una franja del color del área con el logo grande;
/// abajo, el puesto y los datos con íconos.
class VacancyCard extends StatelessWidget {
  final Vacancy vacancy;
  final VoidCallback? onTap;

  const VacancyCard({super.key, required this.vacancy, this.onTap});

  /// Un color pastel por área (mismo id, mismo color).
  static const _areaColors = [
    AppColors.lilac,
    AppColors.mint,
    AppColors.sky,
    AppColors.secondaryLight,
    AppColors.tertiary,
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pastel = _areaColors[vacancy.categoryId % _areaColors.length];
    // En oscuro la franja es una mezcla suave del pastel con la tarjeta:
    // conserva el color del área sin deslumbrar ni verse lodosa
    final band = AppColors.dark
        ? Color.lerp(AppColors.surfaceLight, pastel, 0.28)!
        : pastel;
    final openings = vacancy.openings == 1
        ? '1 plaza'
        : '${vacancy.openings} plazas';

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: AppColors.surface,
      clipBehavior: Clip.antiAlias, // el toque respeta las esquinas
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Franja del área con el logo grande y el área a la derecha
            Container(
              height: 96,
              color: band,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CompanyLogo(
                    company: vacancy.company,
                    imageUrl: vacancy.imageUrl,
                  ),
                  const Spacer(),
                  if (vacancy.category != null) _Pill(vacancy.category!.name),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vacancy.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontSize: 18,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    vacancy.company,
                    style: text.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    children: [
                      _Info(Icons.place_outlined, vacancy.location),
                      _Info(Icons.work_outline, vacancy.mode),
                      _Info(Icons.groups_outlined, openings),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: formatSalary(vacancy.salary),
                          style: TextStyle(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                          ),
                        ),
                        TextSpan(
                          text: ' / mes',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dato con ícono: "lugar", "modalidad", "plazas".
class _Info extends StatelessWidget {
  final IconData icon;
  final String label;

  const _Info(this.icon, this.label);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: AppColors.textSecondary)),
      ],
    );
  }
}

/// Etiqueta blanca sobre la franja de color (nombre del área).
class _Pill extends StatelessWidget {
  final String label;

  const _Pill(this.label);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: AppColors.onPastel,
        ),
      ),
    );
  }
}

/// Formatea 18000.0 como "$18,000".
String formatSalary(double salary) {
  final digits = salary.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    // Coma cada tres cifras contando desde la derecha
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(',');
    buffer.write(digits[i]);
  }
  return '\$$buffer';
}

/// Logo de la empresa guardado en Supabase Storage (bucket "productos").
/// Mientras carga, o si no hay imagen o falla la red, muestra la inicial.
class _CompanyLogo extends StatelessWidget {
  final String company;
  final String? imageUrl;

  const _CompanyLogo({required this.company, required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    final initial = _Initial(company: company);
    if (imageUrl == null || imageUrl!.isEmpty) return initial;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.network(
        imageUrl!,
        width: 64,
        height: 64,
        fit: BoxFit.cover,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : initial,
        errorBuilder: (context, error, stackTrace) => initial,
      ),
    );
  }
}

class _Initial extends StatelessWidget {
  final String company;

  const _Initial({required this.company});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        company.isEmpty ? '?' : company[0].toUpperCase(),
        style: const TextStyle(
          color: AppColors.primaryDark,
          fontWeight: FontWeight.w800,
          fontSize: 24,
        ),
      ),
    );
  }
}
