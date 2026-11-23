import 'package:material_ui/material_ui.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/regiao_terreno.dart';
import '../../dominio/entidades/tipo_terreno.dart';

/// Pintor customizado vetorial que desenha o fundo, as linhas sutis internas, os contornos 
/// espessos externos das regiões e os selos de pontuação agregados por região.
class _PintorRegioesTabuleiro extends CustomPainter {
  final List<List<CelulaTabuleiro>> grade;
  final List<RegiaoTerreno>? regioes;
  
  _PintorRegioesTabuleiro(this.grade, [this.regioes]);

  @override
  void paint(Canvas canvas, Size size) {
    if (grade.isEmpty) return;
    
    final int linhas = grade.length;
    final int colunas = grade[0].length;
    final double larguraCelula = size.width / colunas;
    final double alturaCelula = size.height / linhas;

    // Pintar fundo das células e linhas finas internas
    final Paint paintFundo = Paint()..style = PaintingStyle.fill;
    final Paint paintLinhaFina = Paint()
      ..style = PaintingStyle.stroke
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1.0;

    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final celula = grade[l][c];
        final Rect rect = Rect.fromLTWH(
          c * larguraCelula,
          l * alturaCelula,
          larguraCelula,
          alturaCelula,
        );
        
        paintFundo.color = celula.terreno.corPrincipal.withValues(alpha: 0.28);
        canvas.drawRect(rect, paintFundo);
        canvas.drawRect(rect, paintLinhaFina);
      }
    }

    // Desenhar contornos espessos conectando os territórios
    const double espessura = 4.0;
    final Paint paintContorno = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square
      ..strokeWidth = espessura;

    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final celula = grade[l][c];
        paintContorno.color = celula.terreno.corPrincipal;
        
        // Offset de recuo (inset) para que o traço inteiro fique estritamente dentro da própria célula
        const double inset = espessura / 2;
        final double topo = l * alturaCelula + inset;
        final double base = (l + 1) * alturaCelula - inset;
        final double esq = c * larguraCelula + inset;
        final double dir = (c + 1) * larguraCelula - inset;

        // Borda Superior
        if (l == 0 || grade[l - 1][c].terreno != celula.terreno) {
          canvas.drawLine(Offset(esq, topo), Offset(dir, topo), paintContorno);
        }
        // Borda Inferior
        if (l == linhas - 1 || grade[l + 1][c].terreno != celula.terreno) {
          canvas.drawLine(Offset(esq, base), Offset(dir, base), paintContorno);
        }
        // Borda Esquerda
        if (c == 0 || grade[l][c - 1].terreno != celula.terreno) {
          canvas.drawLine(Offset(esq, topo), Offset(esq, base), paintContorno);
        }
        // Borda Direita
        if (c == colunas - 1 || grade[l][c + 1].terreno != celula.terreno) {
          canvas.drawLine(Offset(dir, topo), Offset(dir, base), paintContorno);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorRegioesTabuleiro oldDelegate) => true;
}

/// Widget customizado com arquitetura em duas camadas (pintura vetorial + grade invisível de toque).
class GradeAuditoriaTabuleiro extends StatelessWidget {
  final List<List<CelulaTabuleiro>> grade5x5;
  final List<RegiaoTerreno>? regioes;
  final void Function(int linha, int coluna)? aoTocarCelula;

  const GradeAuditoriaTabuleiro({
    super.key,
    required this.grade5x5,
    this.regioes,
    this.aoTocarCelula,
  });

  @override
  Widget build(BuildContext context) {
    if (grade5x5.isEmpty) return const SizedBox();

    final int linhas = grade5x5.length;
    final int colunas = grade5x5[0].length;

    return AspectRatio(
      aspectRatio: 1.0,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Camada 1: Pintura Vetorial (sem interceptar toques)
          IgnorePointer(
            child: CustomPaint(
              painter: _PintorRegioesTabuleiro(grade5x5, regioes),
              size: Size.infinite,
            ),
          ),

          // Camada 2: Grade Uniforme de Rótulos e Eventos de Toque
          Column(
            children: List.generate(linhas, (l) {
              return Expanded(
                child: Row(
                  children: List.generate(colunas, (c) {
                    final celula = grade5x5[l][c];

                    return Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: aoTocarCelula != null
                              ? () => aoTocarCelula!(l, c)
                              : null,
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Etiqueta Incondicional (Canto superior esquerdo)
                              Positioned(
                                top: 4,
                                left: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.62),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        celula.terreno.icone,
                                        color: Colors.white,
                                        size: 14,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        celula.terreno.nomeExibicao,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // Selo Compacto de Coroas (Canto superior direito)
                              if (celula.quantidadeCoroas > 0)
                                Positioned(
                                  top: 4,
                                  right: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.amber.shade800,
                                      borderRadius: BorderRadius.circular(4),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Colors.black54,
                                          blurRadius: 2,
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      '👑${celula.quantidadeCoroas}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
