import 'celula_tabuleiro.dart';
import 'tipo_terreno.dart';

/// Representa uma região contígua de mesmo terreno no tabuleiro.
class RegiaoTerreno {
  final TipoTerreno terreno;
  final int quantidadeCelulas;
  final int quantidadeCoroas;
  final int pontos;
  final List<CelulaTabuleiro> celulas;

  const RegiaoTerreno({
    required this.terreno,
    required this.quantidadeCelulas,
    required this.quantidadeCoroas,
    required this.pontos,
    required this.celulas,
  });

  factory RegiaoTerreno.calcular({
    required TipoTerreno terreno,
    required List<CelulaTabuleiro> celulas,
  }) {
    final int coroas = celulas.fold(0, (soma, c) => soma + c.quantidadeCoroas);
    final int celulasQtd = celulas.length;
    final int totalPontos = celulasQtd * coroas;

    return RegiaoTerreno(
      terreno: terreno,
      quantidadeCelulas: celulasQtd,
      quantidadeCoroas: coroas,
      pontos: totalPontos,
      celulas: List.unmodifiable(celulas),
    );
  }

  Map<String, dynamic> paraJson() {
    return {
      'terreno': terreno.name,
      'quantidadeCelulas': quantidadeCelulas,
      'quantidadeCoroas': quantidadeCoroas,
      'pontos': pontos,
      'celulas': celulas.map((c) => c.paraJson()).toList(),
    };
  }
}
