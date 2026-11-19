import 'package:material_ui/material_ui.dart';

/// Card interativo para seleção de jogos na plataforma MeepleEye.
class CardJogo extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  final String descricao;
  final IconData icone;
  final bool disponivel;
  final String? tagDisponibilidade;
  final List<String> tagsBonus;
  final VoidCallback? aoPressionarIniciar;

  const CardJogo({
    super.key,
    required this.titulo,
    required this.subtitulo,
    required this.descricao,
    required this.icone,
    required this.disponivel,
    this.tagDisponibilidade,
    this.tagsBonus = const [],
    this.aoPressionarIniciar,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;

    return Card(
      elevation: disponivel ? 3 : 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: disponivel
              ? esquemaCores.primary.withValues(alpha: 0.3)
              : esquemaCores.outlineVariant.withValues(alpha: 0.5),
          width: disponivel ? 1.5 : 1,
        ),
      ),
      color: disponivel
          ? esquemaCores.surfaceContainerHigh
          : esquemaCores.surfaceContainerLowest.withValues(alpha: 0.6),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: disponivel
                        ? esquemaCores.primaryContainer
                        : esquemaCores.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(
                    icone,
                    size: 32,
                    color: disponivel
                        ? esquemaCores.onPrimaryContainer
                        : esquemaCores.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: tema.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: disponivel
                              ? esquemaCores.onSurface
                              : esquemaCores.onSurface.withValues(alpha: 0.5),
                        ),
                      ),
                      Text(
                        subtitulo,
                        style: tema.textTheme.labelMedium?.copyWith(
                          color: disponivel
                              ? esquemaCores.secondary
                              : esquemaCores.onSurfaceVariant.withValues(alpha: 0.5),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    ],
                  ),
                ),
                if (tagDisponibilidade != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: disponivel
                          ? esquemaCores.tertiaryContainer
                          : esquemaCores.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      tagDisponibilidade!,
                      style: tema.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: disponivel
                            ? esquemaCores.onTertiaryContainer
                            : esquemaCores.onSurfaceVariant.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              descricao,
              style: tema.textTheme.bodyMedium?.copyWith(
                color: disponivel
                    ? esquemaCores.onSurfaceVariant
                    : esquemaCores.onSurfaceVariant.withValues(alpha: 0.5),
              ),
            ),
            if (tagsBonus.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: tagsBonus.map((bonus) {
                  return Chip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: esquemaCores.primary,
                    ),
                    label: Text(
                      bonus,
                      style: tema.textTheme.labelSmall,
                    ),
                    backgroundColor: esquemaCores.surfaceContainerHighest,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: disponivel ? aoPressionarIniciar : null,
                icon: const Icon(Icons.center_focus_strong_rounded),
                label: Text(
                  disponivel ? 'Iniciar Pontuação' : 'Em Breve',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
