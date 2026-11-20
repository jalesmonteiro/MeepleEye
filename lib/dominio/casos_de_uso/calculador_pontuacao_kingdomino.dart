import '../entidades/celula_tabuleiro.dart';
import '../entidades/regiao_terreno.dart';
import '../entidades/resultado_pontuacao.dart';
import '../entidades/tipo_terreno.dart';

/// Caso de uso encarregado de calcular a pontuação de Kingdomino/Reinos de Dominó.
class CalculadorPontuacaoKingdomino {
  /// Executa o algoritmo de BFS/Flood-Fill para agrupar células contíguas do mesmo terreno.
  /// Suporta grades dinâmicas N x M (5x5, 6x6, 7x7, etc.).
  ResultadoPontuacao calcularPontuacao({
    required List<List<CelulaTabuleiro>> grade,
    required bool usaHarmonia,
    required bool usaReinoDoMeio,
    String? caminhoImagemLocal,
  }) {
    final int linhas = grade.length;
    final int colunas = grade.isNotEmpty ? grade[0].length : 0;

    if (linhas == 0 || colunas == 0) {
      return ResultadoPontuacao(
        pontuacaoTotal: 0,
        pontosTerritorios: 0,
        pontosBonusHarmonia: 0,
        pontosBonusReinoDoMeio: 0,
        regioes: const [],
        grade5x5: grade,
        bonusHarmoniaAtivo: usaHarmonia,
        bonusReinoDoMeioAtivo: usaReinoDoMeio,
        caminhoImagemLocal: caminhoImagemLocal,
        dataCalculo: DateTime.now(),
      );
    }

    final List<List<bool>> visitados = List.generate(
      linhas,
      (_) => List.filled(colunas, false),
    );

    final List<RegiaoTerreno> regioesCalculadas = [];

    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final celulaAtual = grade[l][c];

        // Ignora células já visitadas ou células vazias
        if (visitados[l][c] || celulaAtual.terreno == TipoTerreno.vazio) {
          continue;
        }

        // BFS para agrupar células contíguas do mesmo tipo de terreno
        final List<CelulaTabuleiro> celulasRegiao = [];
        final List<List<int>> fila = [
          [l, c]
        ];
        visitados[l][c] = true;

        while (fila.isNotEmpty) {
          final atual = fila.removeAt(0);
          final int lin = atual[0];
          final int col = atual[1];
          final celulaFila = grade[lin][col];

          celulasRegiao.add(celulaFila);

          // Vizinhos cardinais (Cima, Baixo, Esquerda, Direita)
          final List<List<int>> vizinhos = [
            [lin - 1, col],
            [lin + 1, col],
            [lin, col - 1],
            [lin, col + 1],
          ];

          for (final viz in vizinhos) {
            final int vl = viz[0];
            final int vc = viz[1];

            if (vl >= 0 && vl < linhas && vc >= 0 && vc < colunas) {
              if (!visitados[vl][vc] && grade[vl][vc].terreno == celulaAtual.terreno) {
                visitados[vl][vc] = true;
                fila.add([vl, vc]);
              }
            }
          }
        }

        // Cria a região com os pontos calculados
        final regiao = RegiaoTerreno.calcular(
          terreno: celulaAtual.terreno,
          celulas: celulasRegiao,
        );
        regioesCalculadas.add(regiao);
      }
    }

    // Pontos totais das regiões
    final int pontosTerritorios = regioesCalculadas.fold(0, (soma, r) => soma + r.pontos);

    // Validação de Bônus Harmonia (+5 pts): Tabuleiro completo sem células vazias
    bool harmoniaConquistada = false;
    if (usaHarmonia) {
      bool contemVazio = false;
      for (int l = 0; l < linhas; l++) {
        for (int c = 0; c < colunas; c++) {
          if (grade[l][c].terreno == TipoTerreno.vazio) {
            contemVazio = true;
            break;
          }
        }
      }
      harmoniaConquistada = !contemVazio;
    }
    final int pontosBonusHarmonia = harmoniaConquistada ? 5 : 0;

    // Validação de Bônus Reino do Meio (+10 pts): Castelo na célula central (para dimensões ímpares)
    bool reinoDoMeioConquistado = false;
    if (usaReinoDoMeio && linhas % 2 == 1 && colunas % 2 == 1) {
      final int centroLinha = linhas ~/ 2;
      final int centroColuna = colunas ~/ 2;
      if (grade[centroLinha][centroColuna].terreno == TipoTerreno.castelo) {
        reinoDoMeioConquistado = true;
      }
    }
    final int pontosBonusReinoDoMeio = reinoDoMeioConquistado ? 10 : 0;

    final int pontuacaoTotal = pontosTerritorios + pontosBonusHarmonia + pontosBonusReinoDoMeio;

    return ResultadoPontuacao(
      pontuacaoTotal: pontuacaoTotal,
      pontosTerritorios: pontosTerritorios,
      pontosBonusHarmonia: pontosBonusHarmonia,
      pontosBonusReinoDoMeio: pontosBonusReinoDoMeio,
      regioes: regioesCalculadas,
      grade5x5: grade,
      bonusHarmoniaAtivo: usaHarmonia,
      bonusReinoDoMeioAtivo: usaReinoDoMeio,
      caminhoImagemLocal: caminhoImagemLocal,
      dataCalculo: DateTime.now(),
    );
  }

  /// Gera um modelo de tabuleiro 5x5 estruturado e realista para testes ou demonstração inicial.
  List<List<CelulaTabuleiro>> gerarGradeExemploSintetica() {
    return [
      [
        const CelulaTabuleiro(linha: 0, coluna: 0, terreno: TipoTerreno.floresta, quantidadeCoroas: 1),
        const CelulaTabuleiro(linha: 0, coluna: 1, terreno: TipoTerreno.floresta, quantidadeCoroas: 1),
        const CelulaTabuleiro(linha: 0, coluna: 2, terreno: TipoTerreno.campo, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 0, coluna: 3, terreno: TipoTerreno.campo, quantidadeCoroas: 1),
        const CelulaTabuleiro(linha: 0, coluna: 4, terreno: TipoTerreno.lago, quantidadeCoroas: 2),
      ],
      [
        const CelulaTabuleiro(linha: 1, coluna: 0, terreno: TipoTerreno.floresta, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 1, coluna: 1, terreno: TipoTerreno.pantano, quantidadeCoroas: 1),
        const CelulaTabuleiro(linha: 1, coluna: 2, terreno: TipoTerreno.campo, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 1, coluna: 3, terreno: TipoTerreno.mina, quantidadeCoroas: 2),
        const CelulaTabuleiro(linha: 1, coluna: 4, terreno: TipoTerreno.lago, quantidadeCoroas: 0),
      ],
      [
        const CelulaTabuleiro(linha: 2, coluna: 0, terreno: TipoTerreno.pantano, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 2, coluna: 1, terreno: TipoTerreno.pantano, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 2, coluna: 2, terreno: TipoTerreno.castelo, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 3, coluna: 3, terreno: TipoTerreno.mina, quantidadeCoroas: 1),
        const CelulaTabuleiro(linha: 2, coluna: 4, terreno: TipoTerreno.lago, quantidadeCoroas: 1),
      ],
      [
        const CelulaTabuleiro(linha: 3, coluna: 0, terreno: TipoTerreno.pasto, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 3, coluna: 1, terreno: TipoTerreno.pasto, quantidadeCoroas: 1),
        const CelulaTabuleiro(linha: 3, coluna: 2, terreno: TipoTerreno.pasto, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 3, coluna: 3, terreno: TipoTerreno.mina, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 3, coluna: 4, terreno: TipoTerreno.lago, quantidadeCoroas: 0),
      ],
      [
        const CelulaTabuleiro(linha: 4, coluna: 0, terreno: TipoTerreno.pasto, quantidadeCoroas: 2),
        const CelulaTabuleiro(linha: 4, coluna: 1, terreno: TipoTerreno.pasto, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 4, coluna: 2, terreno: TipoTerreno.campo, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 4, coluna: 3, terreno: TipoTerreno.campo, quantidadeCoroas: 0),
        const CelulaTabuleiro(linha: 4, coluna: 4, terreno: TipoTerreno.campo, quantidadeCoroas: 1),
      ],
    ];
  }
}
