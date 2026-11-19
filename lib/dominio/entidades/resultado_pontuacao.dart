import 'celula_tabuleiro.dart';
import 'regiao_terreno.dart';

/// Resultado completo da auditoria e pontuação de uma partida/tabuleiro.
class ResultadoPontuacao {
  final int pontuacaoTotal;
  final int pontosTerritorios;
  final int pontosBonusHarmonia;
  final int pontosBonusReinoDoMeio;
  final List<RegiaoTerreno> regioes;
  final List<List<CelulaTabuleiro>> grade5x5;
  final bool bonusHarmoniaAtivo;
  final bool bonusReinoDoMeioAtivo;
  final String? caminhoImagemLocal;
  final DateTime dataCalculo;

  const ResultadoPontuacao({
    required this.pontuacaoTotal,
    required this.pontosTerritorios,
    required this.pontosBonusHarmonia,
    required this.pontosBonusReinoDoMeio,
    required this.regioes,
    required this.grade5x5,
    required this.bonusHarmoniaAtivo,
    required this.bonusReinoDoMeioAtivo,
    this.caminhoImagemLocal,
    required this.dataCalculo,
  });

  Map<String, dynamic> paraJson() {
    return {
      'pontuacaoTotal': pontuacaoTotal,
      'pontosTerritorios': pontosTerritorios,
      'pontosBonusHarmonia': pontosBonusHarmonia,
      'pontosBonusReinoDoMeio': pontosBonusReinoDoMeio,
      'regioes': regioes.map((r) => r.paraJson()).toList(),
      'grade5x5': grade5x5.map((l) => l.map((c) => c.paraJson()).toList()).toList(),
      'bonusHarmoniaAtivo': bonusHarmoniaAtivo,
      'bonusReinoDoMeioAtivo': bonusReinoDoMeioAtivo,
      'caminhoImagemLocal': caminhoImagemLocal,
      'dataCalculo': dataCalculo.toIso8601String(),
    };
  }
}
