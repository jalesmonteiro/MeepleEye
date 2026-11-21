import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

/// Modelo de metadados dos modelos ONNX de visão computacional.
class MetadadosModelos {
  final String nomeJogo;
  final String versaoModelo;
  final int dimensaoDetector;
  final int dimensaoMascaraDetector;
  final int dimensaoClassificador;
  final List<double> mediasRgb;
  final List<double> desviosRgb;
  final String nomeTensorEntradaDetector;
  final String nomeTensorEntradaClassificador;
  final List<String> tensoresSaidaDetector;
  final List<String> tensoresSaidaClassificador;
  final double limiarConfiancaDetector;
  final int indiceClasseTabuleiro;
  final String nomeClassePrincipal;
  final List<String> classesTerreno;
  final List<int> classesCoroas;
  final String arquivoDetector;
  final String arquivoClassificador;

  const MetadadosModelos({
    required this.nomeJogo,
    required this.versaoModelo,
    required this.dimensaoDetector,
    required this.dimensaoMascaraDetector,
    required this.dimensaoClassificador,
    required this.mediasRgb,
    required this.desviosRgb,
    required this.nomeTensorEntradaDetector,
    required this.nomeTensorEntradaClassificador,
    required this.tensoresSaidaDetector,
    required this.tensoresSaidaClassificador,
    required this.limiarConfiancaDetector,
    required this.indiceClasseTabuleiro,
    required this.nomeClassePrincipal,
    required this.classesTerreno,
    required this.classesCoroas,
    required this.arquivoDetector,
    required this.arquivoClassificador,
  });

  factory MetadadosModelos.doJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? detectorMap = json['detector'] as Map<String, dynamic>?;
    final Map<String, dynamic>? classificadorMap = json['classificador'] as Map<String, dynamic>?;

    final String versao = (json['versao_pipeline'] as String?) ??
        (json['versaoModelo'] as String?) ??
        '2.0.0';

    // Detector
    final int dimDet = (detectorMap?['tamanho_entrada'] as int?) ??
        (json['dimensaoDetector'] as int?) ??
        564;

    int dimMasc = dimDet ~/ 4;
    final List<dynamic>? saidasDet = detectorMap?['tensores_saida'] as List<dynamic>?;
    if (saidasDet != null) {
      for (final out in saidasDet) {
        if (out is Map<String, dynamic>) {
          final nomeOut = out['nome'] as String? ?? '';
          if (nomeOut.toLowerCase().contains('mask')) {
            final shape = out['formato'] as List<dynamic>?;
            if (shape != null && shape.length >= 3) {
              dimMasc = (shape[2] as num).toInt();
            }
          }
        }
      }
    }

    final List<double> medias = (detectorMap?['media_normalizacao_rgb'] as List<dynamic>?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
        (json['mediasRgb'] as List<dynamic>?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
        const [0.485, 0.456, 0.406];

    final List<double> desvios = (detectorMap?['desvio_normalizacao_rgb'] as List<dynamic>?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
        (json['desviosRgb'] as List<dynamic>?)
            ?.map((e) => (e as num).toDouble())
            .toList() ??
        const [0.229, 0.224, 0.225];

    final double limiarConf = (detectorMap?['limiar_confianca'] as num?)?.toDouble() ??
        (json['limiarConfiancaDetector'] as num?)?.toDouble() ??
        0.35;

    final Map<String, dynamic>? mapaClasses = detectorMap?['mapa_classes'] as Map<String, dynamic>?;
    final String classePrincipal = (mapaClasses?['principal'] as String?) ?? 'tabuleiro';

    final int idxClasseTab = (detectorMap?['indice_classe_principal'] as int?) ??
        (detectorMap?['indice_classe_tabuleiro'] as int?) ??
        (json['indiceClasseTabuleiro'] as int?) ??
        0;

    final String arqDetNome = (detectorMap?['arquivo'] as String?) ??
        (json['arquivoDetector'] as String?) ??
        'melhor_detector_d3_mobile_20q_int8.onnx';
    final String arqDet = arqDetNome.startsWith('assets/')
        ? arqDetNome
        : 'assets/modelos/$arqDetNome';

    final String tensorInDet = (detectorMap?['tensores_entrada'] as List<dynamic>?)?.isNotEmpty == true
        ? (detectorMap!['tensores_entrada'][0]['nome'] as String? ?? 'input')
        : (json['nomeTensorEntradaDetector'] as String? ?? 'input');

    final List<String> tensoresOutDet = (detectorMap?['tensores_saida'] as List<dynamic>?)
            ?.map((e) => (e as Map<String, dynamic>)['nome'] as String? ?? '')
            .where((s) => s.isNotEmpty)
            .toList() ??
        const ['dets', 'labels', 'masks'];

    // Classificador
    final int dimClass = (classificadorMap?['tamanho_entrada'] as int?) ??
        (json['dimensaoClassificador'] as int?) ??
        160;

    final List<String> terrenos = (classificadorMap?['classes_terreno'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        (json['classesTerreno'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [
          'castelo',
          'deserto',
          'floresta',
          'mineracao',
          'oceano',
          'pantano',
          'planicie',
          'vazio'
        ];

    final List<int> coroas = (classificadorMap?['classes_coroas'] as List<dynamic>?)
            ?.map((e) => (e as num).toInt())
            .toList() ??
        (json['classesCoroas'] as List<dynamic>?)
            ?.map((e) => (e as num).toInt())
            .toList() ??
        const [0, 1, 2, 3];

    final String arqClassNome = (classificadorMap?['arquivo'] as String?) ??
        (json['arquivoClassificador'] as String?) ??
        'melhor_classificador_fase1_fp32.onnx';
    final String arqClass = arqClassNome.startsWith('assets/')
        ? arqClassNome
        : 'assets/modelos/$arqClassNome';

    final String tensorInClass = (classificadorMap?['tensores_entrada'] as List<dynamic>?)?.isNotEmpty == true
        ? (classificadorMap!['tensores_entrada'][0]['nome'] as String? ?? 'imagem')
        : (json['nomeTensorEntradaClassificador'] as String? ?? 'imagem');

    final List<String> tensoresOutClass = (classificadorMap?['tensores_saida'] as List<dynamic>?)
            ?.map((e) => (e as Map<String, dynamic>)['nome'] as String? ?? '')
            .where((s) => s.isNotEmpty)
            .toList() ??
        const ['logits_terreno', 'logits_coroas'];

    return MetadadosModelos(
      nomeJogo: (json['nomeJogo'] as String?) ?? 'Kingdomino',
      versaoModelo: versao,
      dimensaoDetector: dimDet,
      dimensaoMascaraDetector: dimMasc,
      dimensaoClassificador: dimClass,
      mediasRgb: medias,
      desviosRgb: desvios,
      nomeTensorEntradaDetector: tensorInDet,
      nomeTensorEntradaClassificador: tensorInClass,
      tensoresSaidaDetector: tensoresOutDet,
      tensoresSaidaClassificador: tensoresOutClass,
      limiarConfiancaDetector: limiarConf,
      indiceClasseTabuleiro: idxClasseTab,
      nomeClassePrincipal: classePrincipal,
      classesTerreno: terrenos,
      classesCoroas: coroas,
      arquivoDetector: arqDet,
      arquivoClassificador: arqClass,
    );
  }

  Map<String, dynamic> paraJson() {
    return {
      'nomeJogo': nomeJogo,
      'versaoModelo': versaoModelo,
      'dimensaoDetector': dimensaoDetector,
      'dimensaoMascaraDetector': dimensaoMascaraDetector,
      'dimensaoClassificador': dimensaoClassificador,
      'mediasRgb': mediasRgb,
      'desviosRgb': desviosRgb,
      'nomeTensorEntradaDetector': nomeTensorEntradaDetector,
      'nomeTensorEntradaClassificador': nomeTensorEntradaClassificador,
      'tensoresSaidaDetector': tensoresSaidaDetector,
      'tensoresSaidaClassificador': tensoresSaidaClassificador,
      'limiarConfiancaDetector': limiarConfiancaDetector,
      'indiceClasseTabuleiro': indiceClasseTabuleiro,
      'nomeClassePrincipal': nomeClassePrincipal,
      'classesTerreno': classesTerreno,
      'classesCoroas': classesCoroas,
      'arquivoDetector': arquivoDetector,
      'arquivoClassificador': arquivoClassificador,
    };
  }

  static Future<MetadadosModelos> carregarDosAssets(String caminho) async {
    try {
      final String conteudoJson = await rootBundle.loadString(caminho);
      final Map<String, dynamic> mapa = jsonDecode(conteudoJson) as Map<String, dynamic>;
      return MetadadosModelos.doJson(mapa);
    } catch (e) {
      return const MetadadosModelos(
        nomeJogo: 'Kingdomino',
        versaoModelo: '2.0.0',
        dimensaoDetector: 564,
        dimensaoMascaraDetector: 141,
        dimensaoClassificador: 160,
        mediasRgb: [0.485, 0.456, 0.406],
        desviosRgb: [0.229, 0.224, 0.225],
        nomeTensorEntradaDetector: 'input',
        nomeTensorEntradaClassificador: 'imagem',
        tensoresSaidaDetector: ['dets', 'labels', 'masks'],
        tensoresSaidaClassificador: ['logits_terreno', 'logits_coroas'],
        limiarConfiancaDetector: 0.35,
        indiceClasseTabuleiro: 0,
        nomeClassePrincipal: 'tabuleiro',
        classesTerreno: [
          'castelo',
          'deserto',
          'floresta',
          'mineracao',
          'oceano',
          'pantano',
          'planicie',
          'vazio'
        ],
        classesCoroas: [0, 1, 2, 3],
        arquivoDetector: 'assets/modelos/melhor_detector_d3_mobile_20q_int8.onnx',
        arquivoClassificador: 'assets/modelos/melhor_classificador_fase1_fp32.onnx',
      );
    }
  }
}
