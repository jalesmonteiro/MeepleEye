import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:onnxruntime/onnxruntime.dart';
import '../modelos/metadados_modelos.dart';

/// Estrutura de dados contendo os tensores de saída do detector RF-DETR.
class ResultadoDetector {
  final List<List<double>> caixasDetetadas; // [N, 4] -> cx, cy, w, h normalizados
  final List<int> rotulosDetetados;        // [N]
  final List<double> pontuacoesConfianca;   // [N]
  final List<List<double>> mascaras;
  final List<Map<String, dynamic>> top5Deteccoes;
  final Map<String, dynamic> deteccaoEscolhida;

  const ResultadoDetector({
    required this.caixasDetetadas,
    required this.rotulosDetetados,
    required this.pontuacoesConfianca,
    required this.mascaras,
    this.top5Deteccoes = const [],
    this.deteccaoEscolhida = const {},
  });

  bool get possuiDeteccao => caixasDetetadas.isNotEmpty;
}

/// Estrutura de dados contendo as classificações das células cropped.
class ResultadoClassificadorLote {
  final List<List<double>> probabilidadesTerreno; // [lote, 8]
  final List<List<double>> probabilidadesCoroas;  // [lote, 4]
  final List<int> indicesTerrenoPreditos;          // [lote]
  final List<int> indicesCoroasPreditos;           // [lote]
  final List<List<double>> logitsTerreno;
  final List<List<double>> logitsCoroas;
  final List<String> nomesSaidasOnnx;

  const ResultadoClassificadorLote({
    required this.probabilidadesTerreno,
    required this.probabilidadesCoroas,
    required this.indicesTerrenoPreditos,
    required this.indicesCoroasPreditos,
    this.logitsTerreno = const [],
    this.logitsCoroas = const [],
    this.nomesSaidasOnnx = const [],
  });
}

/// Serviço responsável por gerenciar as sessões ONNXRuntime (`OrtSession`)
/// e executar as inferências reais do detector e do classificador de células.
class ServicoOnnx {
  OrtSession? _sessaoDetector;
  OrtSession? _sessaoClassificador;
  MetadadosModelos? _metadados;
  String? _caminhoDetector;
  bool _inicializado = false;
  String _mensagemStatusSessao = '';

  bool get inicializado => _inicializado;
  bool get possuiSessaoDetector => _sessaoDetector != null;
  bool get possuiSessaoClassificador => _sessaoClassificador != null;
  String get mensagemStatusSessao => _mensagemStatusSessao;

  /// Inicializa o ambiente ONNXRuntime e abre as duas sessões `OrtSession`.
  Future<void> inicializar({
    required String caminhoDetector,
    required String caminhoClassificador,
    required MetadadosModelos metadados,
  }) async {
    _metadados = metadados;
    _caminhoDetector = caminhoDetector;
    try {
      OrtEnv.instance.init();

      final sessaoOpcoes = OrtSessionOptions()
        ..setInterOpNumThreads(1)
        ..setIntraOpNumThreads(2)
        ..setSessionGraphOptimizationLevel(GraphOptimizationLevel.ortEnableBasic);

      final fileDet = File(caminhoDetector);
      if (await fileDet.exists()) {
        try {
          _sessaoDetector = OrtSession.fromFile(fileDet, sessaoOpcoes);
        } catch (e) {
          _sessaoDetector = null;
          throw Exception('Falha ao abrir OrtSession do detector em $caminhoDetector: $e');
        }
      } else {
        throw Exception('Arquivo do modelo detector não encontrado: $caminhoDetector');
      }

      final fileClass = File(caminhoClassificador);
      if (await fileClass.exists()) {
        try {
          _sessaoClassificador = OrtSession.fromFile(fileClass, sessaoOpcoes);
        } catch (e) {
          _sessaoClassificador = null;
          throw Exception('Falha ao abrir OrtSession do classificador em $caminhoClassificador: $e');
        }
      } else {
        throw Exception('Arquivo do modelo classificador não encontrado: $caminhoClassificador');
      }

      sessaoOpcoes.release();
      _inicializado = true;
      _mensagemStatusSessao = 'Sessões ONNX ativas e prontas.';
    } catch (e) {
      _inicializado = false;
      _mensagemStatusSessao = 'Erro ao inicializar motor ONNX: $e';
      rethrow;
    }
  }

  /// Recria uma nova sessão limpa para o detector RF-DETR evitando degradação de arena de memória.
  void _recriarSessaoDetector() {
    if (_caminhoDetector == null) return;
    try {
      _sessaoDetector?.release();
    } catch (_) {}
    _sessaoDetector = null;

    final sessaoOpcoes = OrtSessionOptions()
      ..setInterOpNumThreads(1)
      ..setIntraOpNumThreads(2);

    try {
      final fileDet = File(_caminhoDetector!);
      if (fileDet.existsSync()) {
        _sessaoDetector = OrtSession.fromFile(fileDet, sessaoOpcoes);
      }
    } finally {
      sessaoOpcoes.release();
    }
  }

  /// Executa a inferência real no detector de tabuleiro RF-DETR.
  Future<ResultadoDetector> executarDetector(Float32List tensorEntrada) async {
    if (_caminhoDetector != null) {
      _recriarSessaoDetector();
    }

    if (_sessaoDetector == null) {
      throw Exception('Sessão ONNX do detector de tabuleiro não foi inicializada.');
    }

    final copiaBuffer = Float32List.fromList(tensorEntrada);
    final dim = _metadados?.dimensaoDetector ?? 564;
    final dimMascara = _metadados?.dimensaoMascaraDetector ?? (dim ~/ 4);
    final OrtValue tensorInput = OrtValueTensor.createTensorWithDataList(
      copiaBuffer,
      [1, 3, dim, dim],
    );

    final OrtRunOptions runOptions = OrtRunOptions();
    final String nomeEntrada = _metadados?.nomeTensorEntradaDetector ?? 'input';

    List<OrtValue?>? outputs;
    try {
      outputs = _sessaoDetector!.run(
        runOptions,
        {nomeEntrada: tensorInput},
      );
    } finally {
      runOptions.release();
      tensorInput.release();
    }

    try {
      if (outputs.isEmpty) {
        throw Exception('Detector ONNX retornou lista nula ou vazia de tensores de saída.');
      }

      dynamic valDets;
      dynamic valLabels;
      dynamic valMasks;

      for (int i = 0; i < outputs.length; i++) {
        final outValue = outputs[i];
        if (outValue == null) continue;

        final val = outValue.value;
        if (val is List<dynamic> && val.isNotEmpty) {
          final firstBatch = val[0];
          if (firstBatch is List<dynamic> && firstBatch.isNotEmpty) {
            final firstElement = firstBatch[0];
            if (firstElement is List<dynamic>) {
              if (firstElement.length == 4) {
                valDets = val; // [1, Q, 4]
              } else if (firstElement.length <= 4 && firstElement.length != 4) {
                valLabels = val; // [1, Q, 1] ou [1, Q, 2]
              } else if (firstElement.length == dimMascara || firstElement.length == dimMascara * dimMascara) {
                valMasks = val; // [1, Q, dimMascara, dimMascara]
              }
            }
          }
        }
      }

      valDets ??= outputs.isNotEmpty ? outputs[0]?.value : null;
      valLabels ??= outputs.length > 1 ? outputs[1]?.value : null;
      valMasks ??= outputs.length > 2 ? outputs[2]?.value : null;

      if (valDets == null || valLabels == null) {
        throw Exception('Não foi possível extrair os tensores dets e labels do detector.');
      }

      final double limiar = _metadados?.limiarConfiancaDetector ?? 0.35;
      final int idxClasseAlvo = _metadados?.indiceClasseTabuleiro ?? 0;

      final List<dynamic> listaLabels = valLabels as List<dynamic>;
      final List<dynamic> batchLabels = listaLabels.isNotEmpty ? (listaLabels[0] as List<dynamic>) : [];
      final List<dynamic> listaDets = valDets as List<dynamic>;
      final List<dynamic> batchDets = listaDets.isNotEmpty ? (listaDets[0] as List<dynamic>) : [];
      final List<dynamic>? listaMasks = valMasks as List<dynamic>?;
      final List<dynamic>? batchMasks = listaMasks?.isNotEmpty == true ? (listaMasks![0] as List<dynamic>) : null;

      // Primeiro passe: Encontrar a maior área bruta para normalizar o cálculo de ranking
      double maiorAreaCandidatos = 0.0;
      final List<Map<String, dynamic>> candidatos = [];
      
      double maiorConfiancaEncontrada = -1.0;
      double maiorAreaEncontrada = -1.0;
      final List<Map<String, dynamic>> topDeteccoesBrutas = [];

      for (int i = 0; i < batchLabels.length; i++) {
        final row = batchLabels[i] as List<dynamic>;
        final double logitAlvo = (row.length > idxClasseAlvo ? row[idxClasseAlvo] : row[0] as num).toDouble();
        final double score = 1.0 / (1.0 + math.exp(-logitAlvo)); // Sigmoid

        int pixelsValidos = 0;
        List<double> mascaraFlatten = [];

        if (batchMasks != null && i < batchMasks.length) {
          final List<dynamic> maskDim = batchMasks[i] as List<dynamic>;
          for (final rowMask in maskDim) {
            if (rowMask is List<dynamic>) {
              for (final val in rowMask) {
                final double logitMascara = (val as num).toDouble();
                mascaraFlatten.add(logitMascara);
                if (logitMascara > 0.0) {
                  pixelsValidos++;
                }
              }
            } else if (rowMask is num) {
              final double logitMascara = rowMask.toDouble();
              mascaraFlatten.add(logitMascara);
              if (logitMascara > 0.0) {
                pixelsValidos++;
              }
            }
          }
        }

        final double areaRelativa = pixelsValidos / (dimMascara * dimMascara).toDouble();
        
        topDeteccoesBrutas.add({
          'confianca': score,
          'area': areaRelativa,
        });

        if (score > maiorConfiancaEncontrada) maiorConfiancaEncontrada = score;
        if (areaRelativa > maiorAreaEncontrada) maiorAreaEncontrada = areaRelativa;

        if (score >= limiar && areaRelativa >= 0.02) {
          candidatos.add({
            'indice': i,
            'confianca': score,
            'area': areaRelativa,
            'mascara': mascaraFlatten,
          });
          if (areaRelativa > maiorAreaCandidatos) {
            maiorAreaCandidatos = areaRelativa;
          }
        }
      }

      if (candidatos.isEmpty) {
        topDeteccoesBrutas.sort((a, b) => (b['confianca'] as double).compareTo(a['confianca'] as double));
        final top3 = topDeteccoesBrutas.take(3).map((e) => 'Conf: ${(e['confianca'] * 100).toStringAsFixed(1)}%, Área: ${(e['area'] * 100).toStringAsFixed(1)}%').toList();
        throw Exception(
          'Nenhum tabuleiro (${_metadados?.nomeClassePrincipal ?? "reino_principal"}) foi detectado com confiança >= $limiar e área de máscara >= 2%.\n'
          'Máximos encontrados: Confiança ${(maiorConfiancaEncontrada * 100).toStringAsFixed(1)}%, Área ${(maiorAreaEncontrada * 100).toStringAsFixed(1)}%.\n'
          'Top 3 brutas: $top3'
        );
      }

      // Segundo passe: Calcular ScoreRank (0.6 * areaNorm + 0.4 * proxCentroInferior)
      final List<Map<String, dynamic>> deteccoesRankeadas = [];

      for (final candidato in candidatos) {
        final int i = candidato['indice'] as int;
        final double area = candidato['area'] as double;
        final double confianca = candidato['confianca'] as double;
        final List<double> mascaraFlatten = candidato['mascara'] as List<double>;

        final List<dynamic> caixaRaw = batchDets[i] as List<dynamic>;
        final List<double> caixa = caixaRaw.map((e) => (e as num).toDouble()).toList();
        final double cx = caixa[0];
        final double cy = caixa[1];

        // Distância Euclidiana até o ponto (0.5, 0.9)
        final double dx = cx - 0.5;
        final double dy = cy - 0.9;
        final double dist = math.sqrt(dx * dx + dy * dy);
        final double distMax = math.sqrt(0.5 * 0.5 + 0.9 * 0.9);

        final double proximidade = (1.0 - (dist / distMax)).clamp(0.0, 1.0);
        final double areaNorm = maiorAreaCandidatos > 0 ? (area / maiorAreaCandidatos) : 1.0;

        final double scoreRank = (0.6 * areaNorm) + (0.4 * proximidade);

        deteccoesRankeadas.add({
          'indice_query': i,
          'confianca_sigmoid': double.parse(confianca.toStringAsFixed(6)),
          'caixa_cx_cy_w_h': caixa.map((v) => double.parse(v.toStringAsFixed(6))).toList(),
          'area_relativa_mascara': double.parse(area.toStringAsFixed(6)),
          'score_ranqueamento': double.parse(scoreRank.toStringAsFixed(6)),
          'mascara': mascaraFlatten,
          'score_rank_bruto': scoreRank,
        });
      }

      // Ordena decrescente por score_ranqueamento
      deteccoesRankeadas.sort((a, b) => (b['score_rank_bruto'] as double).compareTo(a['score_rank_bruto'] as double));

      final melhorDeteccao = deteccoesRankeadas.first;
      final List<double> melhorMascaraLogits = (melhorDeteccao['mascara'] as List<dynamic>).cast<double>();
      final List<double> melhorCaixa = (melhorDeteccao['caixa_cx_cy_w_h'] as List<dynamic>).cast<double>();
      final double melhorConfiancaSigmoid = melhorDeteccao['confianca_sigmoid'] as double;

      final List<Map<String, dynamic>> top5Deteccoes = deteccoesRankeadas
          .take(5)
          .map((item) => {
                'indice_query': item['indice_query'],
                'confianca_sigmoid': item['confianca_sigmoid'],
                'caixa_cx_cy_w_h': item['caixa_cx_cy_w_h'],
                'area_relativa_mascara': item['area_relativa_mascara'],
                'score_ranqueamento': item['score_ranqueamento'],
              })
          .toList();

      double maskMin = 0.0;
      double maskMax = 0.0;
      int maskPositivos = 0;
      List<double> linhaCentralMascara = [];

      if (melhorMascaraLogits.isNotEmpty) {
        maskMin = melhorMascaraLogits.reduce(math.min);
        maskMax = melhorMascaraLogits.reduce(math.max);
        maskPositivos = melhorMascaraLogits.where((v) => v > 0.0).length;

        final int startIdx = (dimMascara ~/ 2) * dimMascara;
        final int endIdx = startIdx + dimMascara;
        if (endIdx <= melhorMascaraLogits.length) {
          linhaCentralMascara = melhorMascaraLogits
              .sublist(startIdx, endIdx)
              .map((v) => double.parse(v.toStringAsFixed(4)))
              .toList();
        }
      }

      final Map<String, dynamic> deteccaoEscolhidaMap = {
        'confianca_sigmoid': melhorConfiancaSigmoid,
        'caixa_cx_cy_w_h': melhorCaixa,
        'mascara_${dimMascara}_min': double.parse(maskMin.toStringAsFixed(6)),
        'mascara_${dimMascara}_max': double.parse(maskMax.toStringAsFixed(6)),
        'mascara_${dimMascara}_positivos': maskPositivos,
        'mascara_${dimMascara}_linha_central': linhaCentralMascara,
      };

      return ResultadoDetector(
        caixasDetetadas: [melhorCaixa],
        rotulosDetetados: [idxClasseAlvo],
        pontuacoesConfianca: [melhorConfiancaSigmoid],
        mascaras: [melhorMascaraLogits],
        top5Deteccoes: top5Deteccoes,
        deteccaoEscolhida: deteccaoEscolhidaMap,
      );
    } finally {
      for (final out in outputs) {
        out?.release();
      }
    }
  }

  /// Executa a inferência real no classificador de células célula por célula (síncrono para liberar RAM).
  Future<ResultadoClassificadorLote> executarClassificadorLote(
    Float32List tensorEntradaLote,
    int tamanhoLote,
  ) async {
    if (_sessaoClassificador == null || tamanhoLote <= 0) {
      throw Exception('Sessão ONNX do classificador não foi inicializada ou tamanho de lote inválido ($tamanhoLote).');
    }

    try {
      final dim = _metadados?.dimensaoClassificador ?? 160;
      final int tamanhoCelulaFloats = 3 * dim * dim;

      final List<List<double>> probTerrenos = [];
      final List<List<double>> probCoroas = [];
      final List<int> indTerrenos = [];
      final List<int> indCoroas = [];
      final List<List<double>> logitsTerrenoOut = [];
      final List<List<double>> logitsCoroasOut = [];
      final List<String> nomesSaidasOnnx = _metadados?.tensoresSaidaClassificador ?? ['logits_terreno', 'logits_coroas'];

      final String nomeEntrada = _metadados?.nomeTensorEntradaClassificador ?? 'imagem';

      for (int i = 0; i < tamanhoLote; i++) {
        final int startOffset = i * tamanhoCelulaFloats;
        final int endOffset = startOffset + tamanhoCelulaFloats;
        
        // Isola o sub-buffer para não ser corrompido ou referenciado incorretamente no ponteiro nativo
        final List<double> subList = tensorEntradaLote.sublist(startOffset, endOffset);
        final Float32List tensorSingleCell = Float32List.fromList(subList);

        final OrtValue tensorInput = OrtValueTensor.createTensorWithDataList(
          tensorSingleCell,
          [1, 3, dim, dim],
        );

        final OrtRunOptions runOptions = OrtRunOptions();
        List<OrtValue?>? outputs;

        try {
          outputs = _sessaoClassificador!.run(
            runOptions,
            {nomeEntrada: tensorInput},
          );
        } finally {
          runOptions.release();
          tensorInput.release();
        }

        if (outputs.isEmpty) {
          for (final out in outputs) {
            out?.release();
          }
          throw Exception('Classificador ONNX retornou saídas nulas na célula $i.');
        }

        dynamic valTerreno;
        dynamic valCoroas;

        try {
          for (int k = 0; k < outputs.length; k++) {
            final outVal = outputs[k];
            if (outVal == null) continue;
            final val = outVal.value;
            if (val is List<dynamic> && val.isNotEmpty) {
              final firstRow = val[0];
              if (firstRow is List<dynamic>) {
                if (firstRow.length == 8) {
                  valTerreno = val; // [1, 8]
                } else if (firstRow.length == 4) {
                  valCoroas = val; // [1, 4]
                }
              }
            }
          }

          valTerreno ??= outputs.isNotEmpty ? outputs[0]?.value : null;
          valCoroas ??= outputs.length > 1 ? outputs[1]?.value : null;
        } finally {
          for (final out in outputs) {
            out?.release();
          }
        }

        if (valTerreno == null || valCoroas == null) {
          throw Exception('Não foi possível extrair logits_terreno ou logits_coroas na célula $i.');
        }

        final List<dynamic> batchTerreno = valTerreno as List<dynamic>;
        final List<dynamic> batchCoroas = valCoroas as List<dynamic>;

        final List<dynamic> rowTerreno = batchTerreno.isNotEmpty ? (batchTerreno[0] as List<dynamic>) : List.filled(8, 0.0);
        final List<dynamic> rowCoroas = batchCoroas.isNotEmpty ? (batchCoroas[0] as List<dynamic>) : List.filled(4, 0.0);

        final List<double> logitsT = rowTerreno.map((e) => (e as num).toDouble()).toList();
        final List<double> logitsC = rowCoroas.map((e) => (e as num).toDouble()).toList();

        final List<double> probsT = calcularSoftmax(logitsT);
        final List<double> probsC = calcularSoftmax(logitsC);

        final int bestT = _obterArgmax(probsT);
        final int bestC = _obterArgmax(probsC);

        probTerrenos.add(probsT);
        probCoroas.add(probsC);
        indTerrenos.add(bestT);
        indCoroas.add(bestC);
        logitsTerrenoOut.add(logitsT);
        logitsCoroasOut.add(logitsC);
      }

      return ResultadoClassificadorLote(
        probabilidadesTerreno: probTerrenos,
        probabilidadesCoroas: probCoroas,
        indicesTerrenoPreditos: indTerrenos,
        indicesCoroasPreditos: indCoroas,
        logitsTerreno: logitsTerrenoOut,
        logitsCoroas: logitsCoroasOut,
        nomesSaidasOnnx: nomesSaidasOnnx,
      );
    } catch (e) {
      rethrow;
    }
  }

  int _obterArgmax(List<double> lista) {
    if (lista.isEmpty) return 0;
    int maiorIdx = 0;
    double maiorVal = lista[0];
    for (int i = 1; i < lista.length; i++) {
      if (lista[i] > maiorVal) {
        maiorVal = lista[i];
        maiorIdx = i;
      }
    }
    return maiorIdx;
  }

  /// Converte logits em probabilidades numéricas (Softmax).
  List<double> calcularSoftmax(List<double> logits) {
    if (logits.isEmpty) return [];
    final double maxLogit = logits.reduce(math.max);
    final List<double> exps = logits.map((l) => math.exp(l - maxLogit)).toList();
    final double somaExps = exps.reduce((a, b) => a + b);
    return exps.map((e) => e / somaExps).toList();
  }

  /// Libera todas as sessões e recursos ativos no ONNXRuntime.
  Future<void> liberarRecursos() async {
    try {
      _sessaoDetector?.release();
      _sessaoDetector = null;
      _sessaoClassificador?.release();
      _sessaoClassificador = null;
      _inicializado = false;
    } catch (_) {}
  }
}
