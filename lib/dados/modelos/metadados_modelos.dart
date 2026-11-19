import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

/// Modelo de metadados dos modelos ONNX de visão computacional.
class MetadadosModelos {
  final String nomeJogo;
  final String versaoModelo;
  final int dimensaoDetector;
  final int dimensaoClassificador;
  final List<double> mediasRgb;
  final List<double> desviosRgb;
  final String nomeTensorEntradaDetector;
  final String nomeTensorEntradaClassificador;
  final List<String> tensoresSaidaDetector;
  final List<String> tensoresSaidaClassificador;
  final double limiarConfiancaDetector;
  final List<String> classesTerreno;
  final List<int> classesCoroas;
  final String arquivoDetector;
  final String arquivoClassificador;

  const MetadadosModelos({
    required this.nomeJogo,
    required this.versaoModelo,
    required this.dimensaoDetector,
    required this.dimensaoClassificador,
    required this.mediasRgb,
    required this.desviosRgb,
    required this.nomeTensorEntradaDetector,
    required this.nomeTensorEntradaClassificador,
    required this.tensoresSaidaDetector,
    required this.tensoresSaidaClassificador,
    required this.limiarConfiancaDetector,
    required this.classesTerreno,
    required this.classesCoroas,
    required this.arquivoDetector,
    required this.arquivoClassificador,
  });

  factory MetadadosModelos.doJson(Map<String, dynamic> json) {
    return MetadadosModelos(
      nomeJogo: json['nomeJogo'] as String? ?? 'Kingdomino',
      versaoModelo: json['versaoModelo'] as String? ?? '1.0.0',
      dimensaoDetector: json['dimensaoDetector'] as int? ?? 648,
      dimensaoClassificador: json['dimensaoClassificador'] as int? ?? 160,
      mediasRgb: (json['mediasRgb'] as List<dynamic>?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const [0.485, 0.456, 0.406],
      desviosRgb: (json['desviosRgb'] as List<dynamic>?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const [0.229, 0.224, 0.225],
      nomeTensorEntradaDetector:
          json['nomeTensorEntradaDetector'] as String? ?? 'input',
      nomeTensorEntradaClassificador:
          json['nomeTensorEntradaClassificador'] as String? ?? 'input',
      tensoresSaidaDetector: (json['tensoresSaidaDetector'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['dets', 'labels', 'masks'],
      tensoresSaidaClassificador:
          (json['tensoresSaidaClassificador'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const ['logits_terreno', 'logits_coroas'],
      limiarConfiancaDetector:
          (json['limiarConfiancaDetector'] as num?)?.toDouble() ?? 0.5,
      classesTerreno: (json['classesTerreno'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [
            'campo',
            'floresta',
            'lago',
            'pântano',
            'pasto',
            'mina',
            'castelo',
            'vazio'
          ],
      classesCoroas: (json['classesCoroas'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [0, 1, 2, 3],
      arquivoDetector: json['arquivoDetector'] as String? ??
          'assets/modelos/detector_tabuleiro_rfdetr_fp16.onnx',
      arquivoClassificador: json['arquivoClassificador'] as String? ??
          'assets/modelos/classificador_celulas_fp16.onnx',
    );
  }

  Map<String, dynamic> paraJson() {
    return {
      'nomeJogo': nomeJogo,
      'versaoModelo': versaoModelo,
      'dimensaoDetector': dimensaoDetector,
      'dimensaoClassificador': dimensaoClassificador,
      'mediasRgb': mediasRgb,
      'desviosRgb': desviosRgb,
      'nomeTensorEntradaDetector': nomeTensorEntradaDetector,
      'nomeTensorEntradaClassificador': nomeTensorEntradaClassificador,
      'tensoresSaidaDetector': tensoresSaidaDetector,
      'tensoresSaidaClassificador': tensoresSaidaClassificador,
      'limiarConfiancaDetector': limiarConfiancaDetector,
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
      // Retorna metadados padrão caso ocorra algum imprevisto no carregamento do asset
      return const MetadadosModelos(
        nomeJogo: 'Kingdomino',
        versaoModelo: '1.0.0-fp16',
        dimensaoDetector: 648,
        dimensaoClassificador: 160,
        mediasRgb: [0.485, 0.456, 0.406],
        desviosRgb: [0.229, 0.224, 0.225],
        nomeTensorEntradaDetector: 'input',
        nomeTensorEntradaClassificador: 'input',
        tensoresSaidaDetector: ['dets', 'labels', 'masks'],
        tensoresSaidaClassificador: ['logits_terreno', 'logits_coroas'],
        limiarConfiancaDetector: 0.5,
        classesTerreno: [
          'campo',
          'floresta',
          'lago',
          'pântano',
          'pasto',
          'mina',
          'castelo',
          'vazio'
        ],
        classesCoroas: [0, 1, 2, 3],
        arquivoDetector: 'assets/modelos/detector_tabuleiro_rfdetr_fp16.onnx',
        arquivoClassificador: 'assets/modelos/classificador_celulas_fp16.onnx',
      );
    }
  }
}
