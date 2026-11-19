import 'package:material_ui/material_ui.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/tipo_terreno.dart';

/// Widget customizado que desenha a grade 5x5 e as marcações auditáveis sobre a foto do reino.
class GradeAuditoriaTabuleiro extends StatelessWidget {
  final List<List<CelulaTabuleiro>> grade5x5;

  const GradeAuditoriaTabuleiro({
    super.key,
    required this.grade5x5,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1.0,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final double larguraTotal = constraints.maxWidth;
          final double alturaTotal = constraints.maxHeight;
          final int linhas = grade5x5.length;
          final int colunas = grade5x5.isNotEmpty ? grade5x5[0].length : 5;

          final double larguraCelula = larguraTotal / colunas;
          final double alturaCelula = alturaTotal / linhas;

          final List<Widget> celulasWidgets = [];

          for (int l = 0; l < linhas; l++) {
            for (int c = 0; c < colunas; c++) {
              final celula = grade5x5[l][c];
              celulasWidgets.add(
                Positioned(
                  left: c * larguraCelula,
                  top: l * alturaCelula,
                  width: larguraCelula,
                  height: alturaCelula,
                  child: Container(
                    margin: const EdgeInsets.all(1.5),
                    decoration: BoxDecoration(
                      color: celula.terreno.corPrincipal.withValues(alpha: 0.35),
                      border: Border.all(
                        color: celula.terreno.corPrincipal,
                        width: 2.0,
                      ),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Stack(
                      children: [
                        // Rótulo do tipo de terreno no centro
                        Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                celula.terreno.icone,
                                color: Colors.white,
                                size: 18,
                                shadows: const [
                                  Shadow(
                                    blurRadius: 4.0,
                                    color: Colors.black87,
                                  ),
                                ],
                              ),
                              Text(
                                celula.terreno.nomeExibicao,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  shadows: [
                                    Shadow(
                                      blurRadius: 4.0,
                                      color: Colors.black,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        // Badge de Coroas no canto superior direito
                        if (celula.quantidadeCoroas > 0)
                          Positioned(
                            top: 2,
                            right: 2,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade700,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black45,
                                    blurRadius: 3,
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    '👑',
                                    style: TextStyle(fontSize: 10),
                                  ),
                                  Text(
                                    ' ${celula.quantidadeCoroas}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        // Coordenada discreta no canto inferior esquerdo
                        Positioned(
                          bottom: 2,
                          left: 2,
                          child: Text(
                            '${l + 1},${c + 1}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 8,
                              fontWeight: FontWeight.w600,
                              shadows: const [
                                Shadow(blurRadius: 2, color: Colors.black),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }
          }

          return Stack(
            children: celulasWidgets,
          );
        },
      ),
    );
  }
}
