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

  /// Desenha a visualização limpa do Modo Normal (névoa translúcida e contorno perimetral recortado 100% por dentro do território).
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

    // Atribui ID único para qualquer célula não-vazia isolada (ex.: castelo ou região fora da lista BFS)
    int contadorIdUnico = regioes != null ? regioes!.length : 0;
    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        if (grade[l][c].terreno != TipoTerreno.vazio && matrizIdRegioes[l][c] == -1) {
          matrizIdRegioes[l][c] = contadorIdUnico++;
        }
      }
    }

    // Agrupa todas as células por território/ID único
    final Map<int, List<CelulaTabuleiro>> territoriosPorId = {};
    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final int id = matrizIdRegioes[l][c];
        if (id != -1) {
          territoriosPorId.putIfAbsent(id, () => []).add(grade[l][c]);
        }
      }
    }

    // 2. Pintar cada território de forma isolada usando clipPath (garante bordas estritamente internas)
    for (final entrada in territoriosPorId.entries) {
      final int idTerritorio = entrada.key;
      final List<CelulaTabuleiro> celulasTerritorio = entrada.value;
      if (celulasTerritorio.isEmpty) continue;

      final TipoTerreno terreno = celulasTerritorio.first.terreno;

      // Construção do Path completo da região
      final Path caminhoTerritorio = Path();
      for (final cel in celulasTerritorio) {
        caminhoTerritorio.addRect(
          Rect.fromLTWH(
            cel.coluna * larguraCelula,
            cel.linha * alturaCelula,
            larguraCelula,
            alturaCelula,
          ),
        );
      }

      canvas.save();
      canvas.clipPath(caminhoTerritorio);

      // Névoa translúcida (opacidade 0.30)
      final Paint paintPelicula = Paint()
        ..style = PaintingStyle.fill
        ..color = terreno.corPrincipal.withValues(alpha: 0.30);
      canvas.drawPath(caminhoTerritorio, paintPelicula);

      // Construção do Path do perímetro externo do território
      final Path caminhoPerimetro = Path();

      for (final cel in celulasTerritorio) {
        final int l = cel.linha;
        final int c = cel.coluna;

        final double topo = l * alturaCelula;
        final double base = (l + 1) * alturaCelula;
        final double esq = c * larguraCelula;
        final double dir = (c + 1) * larguraCelula;

        // Borda Superior
        if (l == 0 || matrizIdRegioes[l - 1][c] != idTerritorio) {
          caminhoPerimetro.moveTo(esq, topo);
          caminhoPerimetro.lineTo(dir, topo);
        }
        // Borda Inferior
        if (l == linhas - 1 || matrizIdRegioes[l + 1][c] != idTerritorio) {
          caminhoPerimetro.moveTo(esq, base);
          caminhoPerimetro.lineTo(dir, base);
        }
        // Borda Esquerda
        if (c == 0 || matrizIdRegioes[l][c - 1] != idTerritorio) {
          caminhoPerimetro.moveTo(esq, topo);
          caminhoPerimetro.lineTo(esq, base);
        }
        // Borda Direita
        if (c == colunas - 1 || matrizIdRegioes[l][c + 1] != idTerritorio) {
          caminhoPerimetro.moveTo(dir, topo);
          caminhoPerimetro.lineTo(dir, base);
        }
      }

      final Color corBorda = terreno.corPrincipal;

      // Desenho do brilho e borda estritamente por dentro do território via clipPath
      // strokeWidth = 10.0 cortado por metade resulta em 5.0px de brilho estritamente interno
      final Paint paintBrilho = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square
        ..strokeJoin = StrokeJoin.miter
        ..strokeWidth = 10.0
        ..color = corBorda.withValues(alpha: 0.75)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

      // strokeWidth = 6.0 cortado por metade resulta em 3.0px de borda nítida estritamente interna
      final Paint paintNitido = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.square
        ..strokeJoin = StrokeJoin.miter
        ..strokeWidth = 6.0
        ..color = corBorda;

      canvas.drawPath(caminhoPerimetro, paintBrilho);
      canvas.drawPath(caminhoPerimetro, paintNitido);

      canvas.restore();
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

/// Widget que posiciona e renderiza as pílulas flutuantes de pontuação sobre cada região pontuável
/// com medição exata, clamp rigoroso e sistema anti-sobreposição.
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

  /// Medição exata aproximada das dimensões reais da pílula usando TextPainter.
  static Size medirTamanhoPilula({
    required RegiaoTerreno regiao,
    required int dimensaoGrade,
  }) {
    double fonteLinha1 = 11.0;
    double fonteLinha2 = 12.0;
    double tamanhoIcone = 12.5;
    double paddingH = 7.0;
    double paddingV = 4.0;

    if (dimensaoGrade >= 7) {
      fonteLinha1 = 9.0;
      fonteLinha2 = 10.0;
      tamanhoIcone = 10.0;
      paddingH = 5.0;
      paddingV = 3.0;
    } else if (dimensaoGrade == 6) {
      fonteLinha1 = 10.0;
      fonteLinha2 = 11.0;
      tamanhoIcone = 11.0;
      paddingH = 6.0;
      paddingV = 3.5;
    }

    final tpLinha1 = TextPainter(
      text: TextSpan(
        text: '${regiao.quantidadeCelulas}   × ${regiao.quantidadeCoroas} 👑',
        style: TextStyle(
          fontSize: fonteLinha1,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final double larguraLinha1 = tpLinha1.width + tamanhoIcone;

    final tpLinha2 = TextPainter(
      text: TextSpan(
        text: '= ${regiao.pontos} pts',
        style: TextStyle(
          fontSize: fonteLinha2,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final double larguraLinha2 = tpLinha2.width;

    final double larguraConteudo = max(larguraLinha1, larguraLinha2);
    final double alturaConteudo = tpLinha1.height + tpLinha2.height + 2.0;

    final double larguraTotal = larguraConteudo + (paddingH * 2) + 4.0;
    final double alturaTotal = alturaConteudo + (paddingV * 2) + 2.0;

    return Size(larguraTotal, alturaTotal);
  }

  /// Calcula o centro inteligente da região no segmento horizontal mais largo.
  Offset _calcularCentroSegmentoMaisLargo(RegiaoTerreno regiao) {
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

  /// Gera a lista ordenada de pontos candidatos em pixels para o posicionamento da pílula.
  List<Offset> _gerarPontosCandidatos({
    required RegiaoTerreno regiao,
    required double larguraTotal,
    required double alturaTotal,
  }) {
    final double larguraCelula = larguraTotal / totalColunas;
    final double alturaCelula = alturaTotal / totalLinhas;

    // Centroide da região em pixels
    double somaX = 0;
    double somaY = 0;
    for (final cel in regiao.celulas) {
      somaX += (cel.coluna + 0.5) * larguraCelula;
      somaY += (cel.linha + 0.5) * alturaCelula;
    }
    final double centroideX = somaX / regiao.celulas.length;
    final double centroideY = somaY / regiao.celulas.length;

    // Candidato 1: Centro do segmento mais largo
    final Offset centroSegmentoRel = _calcularCentroSegmentoMaisLargo(regiao);
    final Offset cand1 = Offset(
      centroSegmentoRel.dx * larguraTotal,
      centroSegmentoRel.dy * alturaTotal,
    );

    final List<Offset> candidatos = [cand1];

    // Candidatos seguintes: Centro de cada célula individual da região, ordenados pela distância ao centroide
    final List<Offset> celulasPontos = regiao.celulas.map((cel) {
      return Offset(
        (cel.coluna + 0.5) * larguraCelula,
        (cel.linha + 0.5) * alturaCelula,
      );
    }).toList();

    celulasPontos.sort((a, b) {
      final double distA = (a.dx - centroideX) * (a.dx - centroideX) +
          (a.dy - centroideY) * (a.dy - centroideY);
      final double distB = (b.dx - centroideX) * (b.dx - centroideX) +
          (b.dy - centroideY) * (b.dy - centroideY);
      return distA.compareTo(distB);
    });

    for (final ptn in celulasPontos) {
      // Evita duplicar o candidato 1 se estiver muito próximo
      if ((ptn.dx - cand1.dx).abs() > 4.0 || (ptn.dy - cand1.dy).abs() > 4.0) {
        candidatos.add(ptn);
      }
    }

    return candidatos;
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
        const double margemBorda = 4.0;

        // 1. Filtrar regiões pontuáveis e ordenar da MENOR para a MAIOR quantidade de células
        final List<RegiaoTerreno> regioesPontuaveis = regioes.where((r) {
          return r.terreno != TipoTerreno.vazio &&
              r.terreno != TipoTerreno.castelo &&
              r.quantidadeCoroas > 0;
        }).toList();

        regioesPontuaveis.sort((a, b) => a.celulas.length.compareTo(b.celulas.length));

        final List<Rect> rectsAlocados = [];
        final Map<RegiaoTerreno, Rect> mapaPosicionamento = {};

        // 2. Alocação gulosa de posições sem sobreposição
        for (final regiao in regioesPontuaveis) {
          final Size tamanhoPilula = medirTamanhoPilula(
            regiao: regiao,
            dimensaoGrade: dimensaoGrade,
          );
          final double wPill = tamanhoPilula.width;
          final double hPill = tamanhoPilula.height;

          final List<Offset> candidatos = _gerarPontosCandidatos(
            regiao: regiao,
            larguraTotal: larguraTotal,
            alturaTotal: alturaTotal,
          );

          Rect? melhorRect;

          for (final cand in candidatos) {
            final double leftUnclamped = cand.dx - wPill / 2;
            final double topUnclamped = cand.dy - hPill / 2;

            final double leftClamped = leftUnclamped.clamp(
              margemBorda,
              max(margemBorda, larguraTotal - wPill - margemBorda),
            );
            final double topClamped = topUnclamped.clamp(
              margemBorda,
              max(margemBorda, alturaTotal - hPill - margemBorda),
            );

            final Rect rectCand = Rect.fromLTWH(leftClamped, topClamped, wPill, hPill);

            // Verifica colisão com rects já alocados (considerando folga mínima de 4.0px total -> inflate 2.0px)
            final bool colide = rectsAlocados.any(
              (r) => r.inflate(2.0).overlaps(rectCand.inflate(2.0)),
            );

            if (!colide) {
              melhorRect = rectCand;
              break;
            }
          }

          // 3. Fallback de repulsão iterativa caso haja colisão inevitável
          if (melhorRect == null) {
            final Offset candPadrao = candidatos[0];
            final double leftUnclamped = candPadrao.dx - wPill / 2;
            final double topUnclamped = candPadrao.dy - hPill / 2;

            double currentLeft = leftUnclamped.clamp(
              margemBorda,
              max(margemBorda, larguraTotal - wPill - margemBorda),
            );
            double currentTop = topUnclamped.clamp(
              margemBorda,
              max(margemBorda, alturaTotal - hPill - margemBorda),
            );

            Rect rectAtual = Rect.fromLTWH(currentLeft, currentTop, wPill, hPill);

            // Loop de resolução de repulsão física (até 25 iterações)
            for (int iter = 0; iter < 25; iter++) {
              bool houveColisao = false;

              for (final outro in rectsAlocados) {
                final Rect r1 = rectAtual.inflate(2.0);
                final Rect r2 = outro.inflate(2.0);

                if (r1.overlaps(r2)) {
                  houveColisao = true;

                  final double penX = min(r1.right, r2.right) - max(r1.left, r2.left);
                  final double penY = min(r1.bottom, r2.bottom) - max(r1.top, r2.top);

                  double shiftX = 0;
                  double shiftY = 0;

                  if (penX < penY) {
                    shiftX = (rectAtual.center.dx >= outro.center.dx ? 1 : -1) * (penX / 2 + 1.0);
                  } else {
                    shiftY = (rectAtual.center.dy >= outro.center.dy ? 1 : -1) * (penY / 2 + 1.0);
                  }

                  currentLeft += shiftX;
                  currentTop += shiftY;

                  // Re-aplica o clamp rigoroso dentro do tabuleiro
                  currentLeft = currentLeft.clamp(
                    margemBorda,
                    max(margemBorda, larguraTotal - wPill - margemBorda),
                  );
                  currentTop = currentTop.clamp(
                    margemBorda,
                    max(margemBorda, alturaTotal - hPill - margemBorda),
                  );

                  rectAtual = Rect.fromLTWH(currentLeft, currentTop, wPill, hPill);
                }
              }

              if (!houveColisao) break;
            }

            melhorRect = rectAtual;
          }

          rectsAlocados.add(melhorRect);
          mapaPosicionamento[regiao] = melhorRect;
        }

        // 4. Construção dos widgets Positioned com as coordenadas calculadas
        final List<Widget> widgetsPilulas = [];

        for (final entrada in mapaPosicionamento.entries) {
          final regiao = entrada.key;
          final rect = entrada.value;

          widgetsPilulas.add(
            Positioned(
              key: ValueKey('pilula_${regiao.terreno.name}_${regiao.celulas.first.linha}_${regiao.celulas.first.coluna}'),
              left: rect.left,
              top: rect.top,
              width: rect.width,
              height: rect.height,
              child: _PilulaPontuacao(
                regiao: regiao,
                dimensaoGrade: dimensaoGrade,
              ),
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: widgetsPilulas,
        );
      },
    );
  }
}

/// Pílula de pontuação em 2 linhas (compacta, com bom contraste e destaque dourado para o total).
class _PilulaPontuacao extends StatelessWidget {
  final RegiaoTerreno regiao;
  final int dimensaoGrade;

  const _PilulaPontuacao({
    required this.regiao,
    required this.dimensaoGrade,
  });

  @override
  Widget build(BuildContext context) {
    double fonteLinha1 = 11.0;
    double fonteLinha2 = 12.0;
    double tamanhoIcone = 12.5;
    EdgeInsets paddingPilula = const EdgeInsets.symmetric(horizontal: 7, vertical: 4);

    if (dimensaoGrade >= 7) {
      fonteLinha1 = 9.0;
      fonteLinha2 = 10.0;
      tamanhoIcone = 10.0;
      paddingPilula = const EdgeInsets.symmetric(horizontal: 5, vertical: 3);
    } else if (dimensaoGrade == 6) {
      fonteLinha1 = 10.0;
      fonteLinha2 = 11.0;
      tamanhoIcone = 11.0;
      paddingPilula = const EdgeInsets.symmetric(horizontal: 6, vertical: 3.5);
    }

    final Color corIcone = _corIconeSobreFundoEscuro(regiao.terreno);

    return Container(
      padding: paddingPilula,
      decoration: BoxDecoration(
        color: const Color(0xD918181B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Colors.white30,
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Linha 1: <celulas> <icone> × <coroas> 👑
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${regiao.quantidadeCelulas}',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: fonteLinha1,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                regiao.terreno.icone,
                size: tamanhoIcone,
                color: corIcone,
              ),
              Text(
                ' × ${regiao.quantidadeCoroas} ',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: fonteLinha1,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
              Text(
                '👑',
                style: TextStyle(
                  fontSize: fonteLinha1 * 0.9,
                  height: 1.1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 1),
          // Linha 2: = <pontos> pts
          Text(
            '= ${regiao.pontos} pts',
            style: TextStyle(
              color: const Color(0xFFFFD700),
              fontSize: fonteLinha2,
              fontWeight: FontWeight.bold,
              height: 1.1,
            ),
          ),
        ],
      ),
    );
  }

  Color _corIconeSobreFundoEscuro(TipoTerreno terreno) {
    final hsl = HSLColor.fromColor(terreno.corPrincipal);
    if (terreno == TipoTerreno.mina) {
      return hsl.withLightness(max(hsl.lightness, 0.72)).toColor();
    }
    return hsl
        .withLightness(max(hsl.lightness, 0.62))
        .withSaturation(min(1.0, max(hsl.saturation, 0.65)))
        .toColor();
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
