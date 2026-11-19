import 'tipo_terreno.dart';

/// Representa uma célula individual na grade 5x5 do tabuleiro.
class CelulaTabuleiro {
  final int linha;
  final int coluna;
  final TipoTerreno terreno;
  final int quantidadeCoroas;
  final double confiancaTerreno;
  final double confiancaCoroas;
  final bool visitada;

  const CelulaTabuleiro({
    required this.linha,
    required this.coluna,
    required this.terreno,
    this.quantidadeCoroas = 0,
    this.confiancaTerreno = 1.0,
    this.confiancaCoroas = 1.0,
    this.visitada = false,
  });

  CelulaTabuleiro copiarCom({
    int? linha,
    int? coluna,
    TipoTerreno? terreno,
    int? quantidadeCoroas,
    double? confiancaTerreno,
    double? confiancaCoroas,
    bool? visitada,
  }) {
    return CelulaTabuleiro(
      linha: linha ?? this.linha,
      coluna: coluna ?? this.coluna,
      terreno: terreno ?? this.terreno,
      quantidadeCoroas: quantidadeCoroas ?? this.quantidadeCoroas,
      confiancaTerreno: confiancaTerreno ?? this.confiancaTerreno,
      confiancaCoroas: confiancaCoroas ?? this.confiancaCoroas,
      visitada: visitada ?? this.visitada,
    );
  }

  Map<String, dynamic> paraJson() {
    return {
      'linha': linha,
      'coluna': coluna,
      'terreno': terreno.name,
      'quantidadeCoroas': quantidadeCoroas,
      'confiancaTerreno': confiancaTerreno,
      'confiancaCoroas': confiancaCoroas,
    };
  }

  factory CelulaTabuleiro.doJson(Map<String, dynamic> json) {
    return CelulaTabuleiro(
      linha: json['linha'] as int,
      coluna: json['coluna'] as int,
      terreno: ExtensaoTipoTerreno.deTexto(json['terreno'] as String? ?? ''),
      quantidadeCoroas: json['quantidadeCoroas'] as int? ?? 0,
      confiancaTerreno: (json['confiancaTerreno'] as num?)?.toDouble() ?? 1.0,
      confiancaCoroas: (json['confiancaCoroas'] as num?)?.toDouble() ?? 1.0,
    );
  }
}
