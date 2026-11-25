import 'dart:math';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/regiao_terreno.dart';
import '../../dominio/entidades/tipo_terreno.dart';
import '../../nucleo/provedores/provedor_configuracoes.dart';

/// Pintor customizado vetorial que desenha o fundo, as linhas de contorno das regiões
/// e o brilho perimetral no tabuleiro.
class PintorRegioesTabuleiro extends CustomPainter {
  final List<List<CelulaTabuleiro>> grade;
  final List<RegiaoTerreno>? regioes;
  final bool modoDepuracao;

  PintorRegioesTabuleiro({
    required this.grade,
    this.regioes,
    this.modoDepuracao = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (grade.isEmpty) return;

    final int linhas = grade.length;
    final int colunas = grade[0].length;
    final double larguraCelula = size.width / colunas;
    final double alturaCelula = size.height / linhas;

    if (modoDepuracao) {
      _pintarModoDepuracao(canvas, size, linhas, colunas, larguraCelula, alturaCelula);
    } else {
      _pintarModoNormal(canvas, size, linhas, colunas, larguraCelula, alturaCelula);
    }
  }

  /// Desenha a visualização de depuração (preenchimento completo e linhas de grade).
  void _pintarModoDepuracao(
    Canvas canvas,
    Size size,
    int linhas,
    int colunas,
    double larguraCelula,
    double alturaCelula,
  ) {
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

    // Desenhar contornos de conexão entre células
    const double espessura = 4.0;
    final Paint paintContorno = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square
      ..strokeWidth = espessura;

    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final celula = grade[l][c];
        paintContorno.color = celula.terreno.corPrincipal;

        const double inset = espessura / 2;
        final double topo = l * alturaCelula + inset;
        final double base = (l + 1) * alturaCelula - inset;
        final double esq = c * larguraCelula + inset;
        final double dir = (c + 1) * larguraCelula - inset;

        if (l == 0 || grade[l - 1][c].terreno != celula.terreno) {
          canvas.drawLine(Offset(esq, topo), Offset(dir, topo), paintContorno);
        }
        if (l == linhas - 1 || grade[l + 1][c].terreno != celula.terreno) {
          canvas.drawLine(Offset(esq, base), Offset(dir, base), paintContorno);
        }
        if (c == 0 || grade[l][c - 1].terreno != celula.terreno) {
          canvas.drawLine(Offset(esq, topo), Offset(esq, base), paintContorno);
        }
        if (c == colunas - 1 || grade[l][c + 1].terreno != celula.terreno) {
          canvas.drawLine(Offset(dir, topo), Offset(dir, base), paintContorno);
        }
      }
    }
  }

  /// Desenha a visualização limpa do Modo Normal (película translúcida e contorno perimetral externo com brilho).
  void _pintarModoNormal(
    Canvas canvas,
    Size size,
    int linhas,
    int colunas,
    double larguraCelula,
    double alturaCelula,
  ) {
    // 1. Mapeamento de cada célula (l, c) para o índice da região no BFS
    final List<List<int>> matrizIdRegioes = List.generate(
      linhas,
      (_) => List.filled(colunas, -1),
    );

    if (regioes != null) {
      for (int r = 0; r < regioes!.length; r++) {
        for (final cel in regioes![r].celulas) {
          if (cel.linha >= 0 &&
              cel.linha < linhas &&
              cel.coluna >= 0 &&
              cel.coluna < colunas) {
            matrizIdRegioes[cel.linha][cel.coluna] = r;
          }
        }
      }
    }

    // 2. Preenchimento translúcido sutil (opacidade ~0.14) por célula
    final Paint paintPelicula = Paint()..style = PaintingStyle.fill;
    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final celula = grade[l][c];
        if (celula.terreno == TipoTerreno.vazio) continue;

        final Rect rect = Rect.fromLTWH(
          c * larguraCelula,
          l * alturaCelula,
          larguraCelula,
          alturaCelula,
        );

        paintPelicula.color = celula.terreno.corPrincipal.withValues(alpha: 0.14);
        canvas.drawRect(rect, paintPelicula);
      }
    }

    // 3. Desenho do contorno externo (apenas no perímetro externo de cada região)
    const double espessuraNitida = 2.5;
    const double espessuraBrilho = 5.0;

    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final celula = grade[l][c];
        if (celula.terreno == TipoTerreno.vazio) continue;

        final int idRegiaoAtual = matrizIdRegioes[l][c];

        Color corBorda = celula.terreno.corPrincipal;
        if (celula.terreno == TipoTerreno.castelo) {
          corBorda = const Color(0xFFFFD700); // Dourado brilhante para o castelo
        }

        final Paint paintBrilho = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = espessuraBrilho
          ..color = corBorda.withValues(alpha: 0.75)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

        final Paint paintNitido = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = espessuraNitida
          ..color = corBorda;

        final double topo = l * alturaCelula;
        final double base = (l + 1) * alturaCelula;
        final double esq = c * larguraCelula;
        final double dir = (c + 1) * larguraCelula;

        // Borda Superior
        final bool eBordaSuperior =
            (l == 0) || (matrizIdRegioes[l - 1][c] != idRegiaoAtual);
        if (eBordaSuperior) {
          final p1 = Offset(esq, topo);
          final p2 = Offset(dir, topo);
          canvas.drawLine(p1, p2, paintBrilho);
          canvas.drawLine(p1, p2, paintNitido);
        }

        // Borda Inferior
        final bool eBordaInferior =
            (l == linhas - 1) || (matrizIdRegioes[l + 1][c] != idRegiaoAtual);
        if (eBordaInferior) {
          final p1 = Offset(esq, base);
          final p2 = Offset(dir, base);
          canvas.drawLine(p1, p2, paintBrilho);
          canvas.drawLine(p1, p2, paintNitido);
        }

        // Borda Esquerda
        final bool eBordaEsquerda =
            (c == 0) || (matrizIdRegioes[l][c - 1] != idRegiaoAtual);
        if (eBordaEsquerda) {
          final p1 = Offset(esq, topo);
          final p2 = Offset(esq, base);
          canvas.drawLine(p1, p2, paintBrilho);
          canvas.drawLine(p1, p2, paintNitido);
        }

        // Borda Direita
        final bool eBordaDireita =
            (c == colunas - 1) || (matrizIdRegioes[l][c + 1] != idRegiaoAtual);
        if (eBordaDireita) {
          final p1 = Offset(dir, topo);
          final p2 = Offset(dir, base);
          canvas.drawLine(p1, p2, paintBrilho);
          canvas.drawLine(p1, p2, paintNitido);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant PintorRegioesTabuleiro oldDelegate) => true;
}

/// Helper para cálculo de segmentos horizontais de uma região
class _SegmentoHorizontal {
  final int linha;
  final int colunaInicio;
  final int colunaFim;

  const _SegmentoHorizontal({
    required this.linha,
    required this.colunaInicio,
    required this.colunaFim,
  });

  int get largura => colunaFim - colunaInicio + 1;
  double get centroColuna => (colunaInicio + colunaFim) / 2.0;
}

/// Widget que posiciona e renderiza as pílulas flutuantes de pontuação sobre cada região pontuável.
class PilulasPontuacaoRegioes extends StatelessWidget {
  final List<RegiaoTerreno> regioes;
  final int totalLinhas;
  final int totalColunas;

  const PilulasPontuacaoRegioes({
    super.key,
    required this.regioes,
    required this.totalLinhas,
    required this.totalColunas,
  });

  /// Calcula o ponto médio inteligente dentro da região mais larga (evitando buracos em L ou U).
  Offset _calcularCentroPilula(RegiaoTerreno regiao) {
    if (regiao.celulas.isEmpty || totalLinhas == 0 || totalColunas == 0) {
      return const Offset(0.5, 0.5);
    }

    double somaLinhas = 0;
    double somaColunas = 0;
    for (final cel in regiao.celulas) {
      somaLinhas += cel.linha;
      somaColunas += cel.coluna;
    }
    final double centroideLinha = somaLinhas / regiao.celulas.length;
    final double centroideColuna = somaColunas / regiao.celulas.length;

    final Map<int, List<int>> colunasPorLinha = {};
    for (final cel in regiao.celulas) {
      colunasPorLinha.putIfAbsent(cel.linha, () => []).add(cel.coluna);
    }

    final List<_SegmentoHorizontal> segmentos = [];

    for (final entrada in colunasPorLinha.entries) {
      final int l = entrada.key;
      final List<int> cols = entrada.value..sort();

      int inicio = cols[0];
      int fim = cols[0];

      for (int i = 1; i < cols.length; i++) {
        if (cols[i] == fim + 1) {
          fim = cols[i];
        } else {
          segmentos.add(_SegmentoHorizontal(
            linha: l,
            colunaInicio: inicio,
            colunaFim: fim,
          ));
          inicio = cols[i];
          fim = cols[i];
        }
      }
      segmentos.add(_SegmentoHorizontal(
        linha: l,
        colunaInicio: inicio,
        colunaFim: fim,
      ));
    }

    if (segmentos.isEmpty) {
      return Offset(
        (centroideColuna + 0.5) / totalColunas,
        (centroideLinha + 0.5) / totalLinhas,
      );
    }

    int maxLargura = 0;
    for (final seg in segmentos) {
      if (seg.largura > maxLargura) {
        maxLargura = seg.largura;
      }
    }

    final candidatos = segmentos.where((seg) => seg.largura == maxLargura).toList();

    _SegmentoHorizontal melhorSegmento = candidatos[0];
    double menorDistancia = double.infinity;

    for (final seg in candidatos) {
      final double midCol = seg.centroColuna;
      final double midLin = seg.linha.toDouble();
      final double dist = (midCol - centroideColuna) * (midCol - centroideColuna) +
          (midLin - centroideLinha) * (midLin - centroideLinha);

      if (dist < menorDistancia) {
        menorDistancia = dist;
        melhorSegmento = seg;
      }
    }

    final double posX = (melhorSegmento.centroColuna + 0.5) / totalColunas;
    final double posY = (melhorSegmento.linha + 0.5) / totalLinhas;

    return Offset(posX, posY);
  }

  @override
  Widget build(BuildContext context) {
    if (regioes.isEmpty || totalLinhas == 0 || totalColunas == 0) {
      return const SizedBox();
    }

    final int dimensaoGrade = max(totalLinhas, totalColunas);

    return LayoutBuilder(
      builder: (context, constraints) {
        final double larguraTotal = constraints.maxWidth;
        final double alturaTotal = constraints.maxHeight;

        final List<Widget> pilulas = [];

        for (final regiao in regioes) {
          // Oculta pílulas para castelo, vazio e regiões sem coroas
          if (regiao.terreno == TipoTerreno.vazio ||
              regiao.terreno == TipoTerreno.castelo ||
              regiao.quantidadeCoroas <= 0) {
            continue;
          }

          final Offset offsetRelativo = _calcularCentroPilula(regiao);

          final double posX = offsetRelativo.dx * larguraTotal;
          final double posY = offsetRelativo.dy * alturaTotal;

          pilulas.add(
            _PilulaPontuacaoPosicionada(
              key: ValueKey('pilula_${regiao.terreno.name}_${regiao.celulas.first.linha}_${regiao.celulas.first.coluna}'),
              regiao: regiao,
              centroX: posX,
              centroY: posY,
              larguraTotal: larguraTotal,
              alturaTotal: alturaTotal,
              dimensaoGrade: dimensaoGrade,
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: pilulas,
        );
      },
    );
  }
}

/// Pílula de pontuação individual posicionada com clamp nas bordas do tabuleiro.
class _PilulaPontuacaoPosicionada extends StatelessWidget {
  final RegiaoTerreno regiao;
  final double centroX;
  final double centroY;
  final double larguraTotal;
  final double alturaTotal;
  final int dimensaoGrade;

  const _PilulaPontuacaoPosicionada({
    super.key,
    required this.regiao,
    required this.centroX,
    required this.centroY,
    required this.larguraTotal,
    required this.alturaTotal,
    required this.dimensaoGrade,
  });

  @override
  Widget build(BuildContext context) {
    // Dimensionamento responsivo por tamanho de grade (5x5, 6x6, 7x7)
    double tamanhoFonte = 11.5;
    double tamanhoIcone = 13.0;
    EdgeInsets paddingPilula = const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5);

    if (dimensaoGrade >= 7) {
      tamanhoFonte = 9.0;
      tamanhoIcone = 10.5;
      paddingPilula = const EdgeInsets.symmetric(horizontal: 4, vertical: 2);
    } else if (dimensaoGrade == 6) {
      tamanhoFonte = 10.0;
      tamanhoIcone = 11.5;
      paddingPilula = const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5);
    }

    final childPilula = Container(
      padding: paddingPilula,
      decoration: BoxDecoration(
        color: const Color(0xCC18181B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.white24,
          width: 1.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${regiao.quantidadeCelulas}',
            style: TextStyle(
              color: Colors.white,
              fontSize: tamanhoFonte,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(width: 2),
          Icon(
            regiao.terreno.icone,
            size: tamanhoIcone,
            color: regiao.terreno.corPrincipal,
          ),
          Text(
            ' × ${regiao.quantidadeCoroas} ',
            style: TextStyle(
              color: Colors.white,
              fontSize: tamanhoFonte,
              fontWeight: FontWeight.bold,
            ),
          ),
          const Text(
            '👑',
            style: TextStyle(fontSize: 10),
          ),
          Text(
            ' = ${regiao.pontos} pts',
            style: TextStyle(
              color: const Color(0xFFFFD700),
              fontSize: tamanhoFonte,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );

    // Usa FractionalTranslation para centralizar a pílula exatamente em (centroX, centroY) e aplicar clamp
    return Positioned(
      left: centroX.clamp(30.0, max(30.0, larguraTotal - 30.0)),
      top: centroY.clamp(16.0, max(16.0, alturaTotal - 16.0)),
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: childPilula,
      ),
    );
  }
}

/// Widget principal do tabuleiro com arquitetura em camadas (visualização perimetral + pílulas + grade de toque).
class GradeAuditoriaTabuleiro extends ConsumerWidget {
  final List<List<CelulaTabuleiro>> grade5x5;
  final List<RegiaoTerreno>? regioes;
  final void Function(int linha, int coluna)? aoTocarCelula;
  final bool? modoDepuracao;

  const GradeAuditoriaTabuleiro({
    super.key,
    required this.grade5x5,
    this.regioes,
    this.aoTocarCelula,
    this.modoDepuracao,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (grade5x5.isEmpty) return const SizedBox();

    final bool modoDepuracaoAtivo =
        modoDepuracao ?? ref.watch(provedorModoDepuracao);

    final int linhas = grade5x5.length;
    final int colunas = grade5x5[0].length;

    return AspectRatio(
      aspectRatio: 1.0,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Camada 1: Desenho Vetorial e Pílulas Flutuantes (Ignorando toques para não bloquear a grade)
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: PintorRegioesTabuleiro(
                    grade: grade5x5,
                    regioes: regioes,
                    modoDepuracao: modoDepuracaoAtivo,
                  ),
                  size: Size.infinite,
                ),
                if (!modoDepuracaoAtivo)
                  PilulasPontuacaoRegioes(
                    regioes: regioes ?? const [],
                    totalLinhas: linhas,
                    totalColunas: colunas,
                  ),
              ],
            ),
          ),

          // Camada 2: Rótulos Individuais de Depuração (apenas se modoDepuracao == true)
          if (modoDepuracaoAtivo)
            IgnorePointer(
              child: Column(
                children: List.generate(linhas, (l) {
                  return Expanded(
                    child: Row(
                      children: List.generate(colunas, (c) {
                        final celula = grade5x5[l][c];

                        return Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              // Etiqueta (Canto superior esquerdo)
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
                              // Badge de Coroas (Canto superior direito)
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
                        );
                      }),
                    ),
                  );
                }),
              ),
            ),

          // Camada 3: Grade de toque transparente ativa em AMBOS os modos
          Column(
            children: List.generate(linhas, (l) {
              return Expanded(
                child: Row(
                  children: List.generate(colunas, (c) {
                    return Expanded(
                      child: Material(
                        type: MaterialType.transparency,
                        child: InkWell(
                          onTap: aoTocarCelula != null
                              ? () => aoTocarCelula!(l, c)
                              : null,
                          child: const SizedBox.expand(),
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
