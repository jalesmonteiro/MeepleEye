import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:opencv_dart/opencv.dart' as cv;
import '../../dados/modelos/metadados_modelos.dart';
import '../../dados/servicos/servico_geometria.dart';
import '../../dados/servicos/servico_onnx.dart';
import '../../dominio/casos_de_uso/calculador_pontuacao_kingdomino.dart';
import '../../dominio/entidades/auditoria_pipeline.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/resultado_pontuacao.dart';
import '../../dominio/entidades/tipo_terreno.dart';
import 'mensagens_isolate.dart';

/// Gerenciador do Isolate persistente encarregado de executar o pipeline real
/// de visão computacional (OpenCV + ONNXRuntime) e gerar artefatos de depuração.
class GerenciadorIsolateIa {
  Isolate? _isolate;
  SendPort? _portaEnvioIsolate;
  bool _inicializado = false;

  bool get inicializado => _inicializado;

  /// Inicializa o Isolate em segundo plano e carrega o motor ONNX.
  Future<RespostaInicializacao> inicializar({
    required MetadadosModelos metadados,
    required String caminhoDetectorDisco,
    required String caminhoClassificadorDisco,
    required String diretorioTemporario,
  }) async {
    if (_inicializado) {
      return const RespostaInicializacao(
        sucesso: true,
        tempoInicializacaoMs: 0,
        mensagemStatus: 'Motor já estava inicializado.',
      );
    }

    final RootIsolateToken? token = RootIsolateToken.instance;
    final ReceivePort portaHandshake = ReceivePort();
    final Completer<RespostaInicializacao> completer = Completer();

    _isolate = await Isolate.spawn(
      _pontoEntradaIsolate,
      portaHandshake.sendPort,
    );

    portaHandshake.listen((mensagem) async {
      if (mensagem is SendPort) {
        _portaEnvioIsolate = mensagem;

        final ReceivePort portaRespostaInit = ReceivePort();
        portaRespostaInit.listen((resp) {
          if (resp is RespostaInicializacao) {
            _inicializado = resp.sucesso;
            completer.complete(resp);
          } else if (resp is RespostaErro) {
            completer.complete(
              RespostaInicializacao(
                sucesso: false,
                tempoInicializacaoMs: 0,
                mensagemStatus: resp.mensagemErro,
              ),
            );
          }
          portaRespostaInit.close();
        });

        _portaEnvioIsolate?.send(
          ComandoInicializar(
            portaResposta: portaRespostaInit.sendPort,
            metadados: metadados,
            caminhoDetectorDisco: caminhoDetectorDisco,
            caminhoClassificadorDisco: caminhoClassificadorDisco,
            rootIsolateToken: token,
            diretorioTemporario: diretorioTemporario,
          ),
        );
      }
    });

    return completer.future;
  }

  /// Solicita ao Isolate o processamento real da foto capturada (opcionalmente em modo de depuração passo a passo).
  Future<RespostaProcessamento> processarImagem({
    required String caminhoImagem,
    required bool usaHarmonia,
    required bool usaReinoDoMeio,
    bool modoDepuracao = false,
    void Function(RespostaProgressoEtapa progresso)? aoAtualizarProgresso,
  }) async {
    if (!_inicializado || _portaEnvioIsolate == null) {
      return const RespostaProcessamento(
        sucesso: false,
        resultadoJson: {},
        tempoExecucaoMs: 0,
        erro: 'Motor de IA não foi inicializado.',
      );
    }

    final ReceivePort portaResposta = ReceivePort();
    final Completer<RespostaProcessamento> completer = Completer();

    portaResposta.listen((resp) {
      if (resp is RespostaProgressoEtapa) {
        aoAtualizarProgresso?.call(resp);
      } else if (resp is RespostaProcessamento) {
        completer.complete(resp);
        portaResposta.close();
      } else if (resp is RespostaErro) {
        completer.complete(
          RespostaProcessamento(
            sucesso: false,
            resultadoJson: const {},
            tempoExecucaoMs: 0,
            erro: resp.mensagemErro,
          ),
        );
        portaResposta.close();
      }
    });

    _portaEnvioIsolate?.send(
      ComandoProcessarImagem(
        portaResposta: portaResposta.sendPort,
        caminhoImagem: caminhoImagem,
        usaHarmonia: usaHarmonia,
        usaReinoDoMeio: usaReinoDoMeio,
        modoDepuracao: modoDepuracao,
      ),
    );

    return completer.future;
  }

  /// Executa um teste sintético de inferência para diagnosticar o desempenho no Isolate.
  Future<RespostaDiagnostico> executarDiagnostico() async {
    if (!_inicializado || _portaEnvioIsolate == null) {
      return const RespostaDiagnostico(
        sucesso: false,
        tempoTesteMs: 0,
        celulasProcessadas: 0,
        resumoStatus: 'Motor de IA inativo ou não inicializado.',
      );
    }

    final ReceivePort portaResposta = ReceivePort();
    final Completer<RespostaDiagnostico> completer = Completer();

    portaResposta.listen((resp) {
      if (resp is RespostaDiagnostico) {
        completer.complete(resp);
      } else {
        completer.complete(
          const RespostaDiagnostico(
            sucesso: false,
            tempoTesteMs: 0,
            celulasProcessadas: 0,
            resumoStatus: 'Erro durante execução do teste sintético.',
          ),
        );
      }
      portaResposta.close();
    });

    _portaEnvioIsolate?.send(
      ComandoExecutarDiagnostico(portaResposta: portaResposta.sendPort),
    );

    return completer.future;
  }

  /// Encerra o Isolate e libera recursos.
  Future<void> finalizar() async {
    _portaEnvioIsolate?.send(const ComandoFinalizar());
    _isolate?.kill(priority: Isolate.immediate);
    _isolate = null;
    _inicializado = false;
  }

  /// Ponto de entrada do Isolate em segundo plano.
  static void _pontoEntradaIsolate(SendPort sendPortHandshake) {
    final ReceivePort portaComandos = ReceivePort();
    sendPortHandshake.send(portaComandos.sendPort);

    final ServicoOnnx servicoOnnx = ServicoOnnx();
    final ServicoGeometria servicoGeometria = ServicoGeometria();
    final CalculadorPontuacaoKingdomino calculador = CalculadorPontuacaoKingdomino();

    MetadadosModelos? metadadosAtual;
    String? diretorioTempIsolate;

    portaComandos.listen((mensagem) async {
      if (mensagem is ComandoInicializar) {
        final Stopwatch stopwatch = Stopwatch()..start();
        try {
          if (mensagem.rootIsolateToken != null) {
            BackgroundIsolateBinaryMessenger.ensureInitialized(
              mensagem.rootIsolateToken!,
            );
          }
          diretorioTempIsolate = mensagem.diretorioTemporario;
          metadadosAtual = mensagem.metadados;

          await servicoOnnx.inicializar(
            caminhoDetector: mensagem.caminhoDetectorDisco,
            caminhoClassificador: mensagem.caminhoClassificadorDisco,
            metadados: mensagem.metadados,
          );
          stopwatch.stop();

          mensagem.portaResposta.send(
            RespostaInicializacao(
              sucesso: true,
              tempoInicializacaoMs: stopwatch.elapsedMilliseconds,
              mensagemStatus: 'Motor de IA e sessões ONNX inicializados no Isolate.',
            ),
          );
        } catch (e) {
          stopwatch.stop();
          mensagem.portaResposta.send(
            RespostaErro(
              mensagemErro: 'Falha ao inicializar sessões ONNX no Isolate: $e',
            ),
          );
        }
      } else if (mensagem is ComandoProcessarImagem) {
        final Stopwatch cronometroTotal = Stopwatch()..start();
        final Stopwatch cronometroEtapa = Stopwatch();
        int etapaAtual = 1;
        cv.Mat? matOriginal;
        cv.Mat? imagemRetificadaMat;
        try {
          final metadados = metadadosAtual ?? const MetadadosModelos(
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

          // ETAPA 1: Detector RF-DETR
          etapaAtual = 1;
          if (mensagem.modoDepuracao) {
            mensagem.portaResposta.send(
              const RespostaProgressoEtapa(etapa: 1, concluida: false),
            );
          }

          matOriginal = cv.imread(mensagem.caminhoImagem);
          if (matOriginal.isEmpty) {
            throw Exception('Não foi possível ler o arquivo de imagem: ${mensagem.caminhoImagem}');
          }

          cronometroEtapa.reset();
          cronometroEtapa.start();
          final Float32List tensorDetInput = servicoGeometria.preprocessarImagemDetector(
            matOriginal,
            dimensaoDetector: metadados.dimensaoDetector,
            mediasRgb: metadados.mediasRgb,
            desviosRgb: metadados.desviosRgb,
          );

          final resultadoDet = await servicoOnnx.executarDetector(tensorDetInput);
          cronometroEtapa.stop();
          final int tempoDetectorMs = cronometroEtapa.elapsedMilliseconds;

          final List<double> caixaNorm = resultadoDet.possuiDeteccao
              ? resultadoDet.caixasDetetadas.first
              : [0.5, 0.5, 0.8, 0.8];
          final List<double> mascaraOut = (resultadoDet.possuiDeteccao && resultadoDet.mascaras.isNotEmpty)
              ? resultadoDet.mascaras.first
              : [];
          final double confiancaDet = resultadoDet.possuiDeteccao
              ? resultadoDet.pontuacoesConfianca.first
              : 0.0;

          String caminhoImgDetDebug = '';
          String logsDetectorStr = '';
          String jsonDiagEtapa1 = '';

          if (mensagem.modoDepuracao) {
            caminhoImgDetDebug = servicoGeometria.gerarImagemDebugDetector(
              matOriginal: matOriginal,
              caixaNormalizada: caixaNorm,
              mascaraFlatten: mascaraOut,
              dimensaoMascara: metadados.dimensaoMascaraDetector,
              confianca: confiancaDet,
              diretorioTemporario: diretorioTempIsolate ?? '',
            );

            double maskMin = 0.0;
            double maskMax = 0.0;
            if (mascaraOut.isNotEmpty) {
              maskMin = mascaraOut.reduce(math.min);
              maskMax = mascaraOut.reduce(math.max);
            }

            final int dimDet = metadados.dimensaoDetector;
            final int tamanhoCanalDet = dimDet * dimDet;

            // Cálculo das estatísticas do tensor de entrada do detector [1, 3, dimDet, dimDet]
            double detMin = tensorDetInput[0];
            double detMax = tensorDetInput[0];
            double somaDet = 0.0;
            double somaSqDet = 0.0;
            final int totalFloatsDet = tensorDetInput.length;

            for (int i = 0; i < totalFloatsDet; i++) {
              final double val = tensorDetInput[i];
              if (val < detMin) detMin = val;
              if (val > detMax) detMax = val;
              somaDet += val;
              somaSqDet += val * val;
            }

            final double mediaDet = somaDet / totalFloatsDet;
            final double varianciaDet = math.max(0.0, (somaSqDet / totalFloatsDet) - (mediaDet * mediaDet));
            final double desvioDet = math.sqrt(varianciaDet);

            final double r0 = double.parse(tensorDetInput[0].toStringAsFixed(6));
            final double g0 = double.parse(tensorDetInput[tamanhoCanalDet].toStringAsFixed(6));
            final double b0 = double.parse(tensorDetInput[2 * tamanhoCanalDet].toStringAsFixed(6));

            final int idxCentralDet = (dimDet ~/ 2) * dimDet + (dimDet ~/ 2);
            final double rC = double.parse(tensorDetInput[idxCentralDet].toStringAsFixed(6));
            final double gC = double.parse(tensorDetInput[tamanhoCanalDet + idxCentralDet].toStringAsFixed(6));
            final double bC = double.parse(tensorDetInput[2 * tamanhoCanalDet + idxCentralDet].toStringAsFixed(6));

            final Map<String, dynamic> mapaDiagnosticoEtapa1 = {
              'dimensoes_imagem_original': [matOriginal.cols, matOriginal.rows],
              'tensor_entrada_detector': {
                'shape': [1, 3, dimDet, dimDet],
                'min': double.parse(detMin.toStringAsFixed(6)),
                'max': double.parse(detMax.toStringAsFixed(6)),
                'media': double.parse(mediaDet.toStringAsFixed(6)),
                'desvio': double.parse(desvioDet.toStringAsFixed(6)),
                'pixel_0_0_rgb': [r0, g0, b0],
                'pixel_central_rgb': [rC, gC, bC],
              },
              'top_5_deteccoes': resultadoDet.top5Deteccoes,
              'deteccao_escolhida': resultadoDet.deteccaoEscolhida,
            };

            jsonDiagEtapa1 = const JsonEncoder.withIndent('  ').convert(mapaDiagnosticoEtapa1);

            logsDetectorStr = '''
DETECTOR RF-DETR (Modelo FP16 ${metadados.dimensaoDetector}x${metadados.dimensaoDetector})
Classe Alvo: ${metadados.nomeClassePrincipal} (Índice ${metadados.indiceClasseTabuleiro})
Limiar de Confiança: ${metadados.limiarConfiancaDetector}

Detecção Escolhida:
  - Confiança (após Sigmoid): ${(confiancaDet * 100).toStringAsFixed(2)}%
  - Caixa Delimitadora [cx, cy, w, h]: ${caixaNorm.map((v) => v.toStringAsFixed(4)).toList()}
  - Máscara de Segmentação: ${mascaraOut.length} elementos (${metadados.dimensaoMascaraDetector}x${metadados.dimensaoMascaraDetector})
  - Amplitude do Tensor de Máscara: Min = ${maskMin.toStringAsFixed(3)}, Max = ${maskMax.toStringAsFixed(3)}
  - Tempo de Inferência: $tempoDetectorMs ms
''';

            mensagem.portaResposta.send(
              RespostaProgressoEtapa(
                etapa: 1,
                concluida: true,
                tempoEtapaMs: tempoDetectorMs,
                caminhosImagens: [caminhoImgDetDebug],
                logsTexto: logsDetectorStr,
                jsonDiagnosticoEtapa1: jsonDiagEtapa1,
              ),
            );
          }

          // ETAPA 2: Cantos e Homografia
          etapaAtual = 2;
          if (mensagem.modoDepuracao) {
            mensagem.portaResposta.send(
              const RespostaProgressoEtapa(etapa: 2, concluida: false),
            );
          }

          cronometroEtapa.reset();
          cronometroEtapa.start();
          final resHomografia = await servicoGeometria.extrairETransformarTabuleiro(
            matOriginal: matOriginal,
            mascaraFlatten: mascaraOut,
            dimensaoMascara: metadados.dimensaoMascaraDetector,
            caixaNormalizada: caixaNorm,
            diretorioTemporario: diretorioTempIsolate ?? '',
            modoDepuracao: mensagem.modoDepuracao,
          );
          imagemRetificadaMat = resHomografia.imagemRetificadaMat;
          cronometroEtapa.stop();
          final int tempoHomografiaMs = cronometroEtapa.elapsedMilliseconds;

          String logsGeometriaStr = '';
          String jsonDiagEtapa2 = '';
          if (mensagem.modoDepuracao) {
            final matRet = resHomografia.imagemRetificadaMat;
            final bytesRet = matRet.data;
            final cols = matRet.cols;
            final rows = matRet.rows;

            final int b0 = bytesRet[0];
            final int g0 = bytesRet[1];
            final int r0 = bytesRet[2];

            final int cx = cols ~/ 2;
            final int cy = rows ~/ 2;
            final int idxC = (cy * cols + cx) * 3;
            final int bC = bytesRet[idxC];
            final int gC = bytesRet[idxC + 1];
            final int rC = bytesRet[idxC + 2];

            double sumB = 0, sumG = 0, sumR = 0;
            final int totalPixels = cols * rows;
            for (int i = 0; i < totalPixels; i++) {
              sumB += bytesRet[i * 3];
              sumG += bytesRet[i * 3 + 1];
              sumR += bytesRet[i * 3 + 2];
            }
            final double meanB = double.parse((sumB / totalPixels).toStringAsFixed(2));
            final double meanG = double.parse((sumG / totalPixels).toStringAsFixed(2));
            final double meanR = double.parse((sumR / totalPixels).toStringAsFixed(2));

            final List<List<double>> verticesMap = resHomografia.vertices.map((pt) => [
              double.parse(pt.x.toStringAsFixed(2)),
              double.parse(pt.y.toStringAsFixed(2))
            ]).toList();

            final Map<String, dynamic> mapaDiagEtapa2 = {
              'quantidade_pontos_contorno': resHomografia.quantidadePontosContorno,
              'metodo_ajuste_cantos': resHomografia.metodoUsado,
              'vertices_4_cantos': verticesMap,
              'dimensoes_homografia_preliminar': [980, 980],
              'grade_estimada': [resHomografia.linhas, resHomografia.colunas],
              'dimensoes_homografia_final': [cols, rows],
              'amostra_retificada': {
                'pixel_0_0_bgr': [b0, g0, r0],
                'pixel_central_bgr': [bC, gC, rC],
                'media_canais_bgr': [meanB, meanG, meanR],
              }
            };
            jsonDiagEtapa2 = const JsonEncoder.withIndent('  ').convert(mapaDiagEtapa2);

            logsGeometriaStr = '''
CANTOS E HOMOGRAFIA TOP-DOWN (OpenCV RANSAC / Huber)
Método Geométrico Aplicado: ${resHomografia.metodoUsado}
Quantidade de Pontos no Contorno Externa: ${resHomografia.quantidadePontosContorno}

Vértices dos 4 Cantos Detectados:
  0: Superior Esquerdo (SE) -> (${resHomografia.vertices[0].x.toStringAsFixed(1)}, ${resHomografia.vertices[0].y.toStringAsFixed(1)})
  1: Superior Direito  (SD) -> (${resHomografia.vertices[1].x.toStringAsFixed(1)}, ${resHomografia.vertices[1].y.toStringAsFixed(1)})
  2: Inferior Direito  (ID) -> (${resHomografia.vertices[2].x.toStringAsFixed(1)}, ${resHomografia.vertices[2].y.toStringAsFixed(1)})
  3: Inferior Esquerdo (IE) -> (${resHomografia.vertices[3].x.toStringAsFixed(1)}, ${resHomografia.vertices[3].y.toStringAsFixed(1)})

Transformação Perspectiva (getPerspectiveTransform + warpPerspective):
  - Resolução da Imagem Retificada: ${cols}x$rows RGB
  - Tempo de Processamento: $tempoHomografiaMs ms
''';

            mensagem.portaResposta.send(
              RespostaProgressoEtapa(
                etapa: 2,
                concluida: true,
                tempoEtapaMs: tempoHomografiaMs,
                caminhosImagens: [
                  resHomografia.caminhoImagemCantosDebug,
                  resHomografia.caminhoImagemRetificada,
                ],
                logsTexto: logsGeometriaStr,
                jsonDiagnosticoEtapa2: jsonDiagEtapa2,
              ),
            );
          }

          // ETAPA 3: Grade e Recortes
          etapaAtual = 3;
          if (mensagem.modoDepuracao) {
            mensagem.portaResposta.send(
              const RespostaProgressoEtapa(etapa: 3, concluida: false),
            );
          }

          cronometroEtapa.reset();
          cronometroEtapa.start();
          final resFatiamento = servicoGeometria.estimarEFatiarGrade(
            matRetificada: resHomografia.imagemRetificadaMat,
            mediasRgb: metadados.mediasRgb,
            desviosRgb: metadados.desviosRgb,
            dimensaoClassificador: metadados.dimensaoClassificador,
            modoDepuracao: mensagem.modoDepuracao,
            diretorioTemporario: diretorioTempIsolate ?? '',
            linhasMapeadas: resHomografia.linhas,
            colunasMapeadas: resHomografia.colunas,
          );
          cronometroEtapa.stop();
          final int tempoFatiamentoMs = cronometroEtapa.elapsedMilliseconds;
          final int totalCelulas = resFatiamento.linhas * resFatiamento.colunas;

          if (mensagem.modoDepuracao) {
            mensagem.portaResposta.send(
              RespostaProgressoEtapa(
                etapa: 3,
                concluida: true,
                tempoEtapaMs: tempoFatiamentoMs,
                caminhosImagens: [
                  resFatiamento.caminhoImagemGradeDebug,
                  resFatiamento.caminhoAmostraCelulasDebug,
                  resFatiamento.caminhoCamada0Debug,
                  resFatiamento.caminhoCamada1Debug,
                  resFatiamento.caminhoCamada2Debug,
                ],
                logsTexto: resFatiamento.logsFatiamento,
                jsonDiagnosticoEtapa3: resFatiamento.jsonDiagnosticoEtapa3,
              ),
            );
          }

          // ETAPA 4: Classificador e Placar
          etapaAtual = 4;
          if (mensagem.modoDepuracao) {
            mensagem.portaResposta.send(
              const RespostaProgressoEtapa(etapa: 4, concluida: false),
            );
          }

          cronometroEtapa.reset();
          cronometroEtapa.start();
          final resClassificador = await servicoOnnx.executarClassificadorLote(
            resFatiamento.tensorEntradaLote,
            totalCelulas,
          );
          cronometroEtapa.stop();
          final int tempoClassificadorMs = cronometroEtapa.elapsedMilliseconds;

          final List<List<CelulaTabuleiro>> gradeReal = [];
          int cellIndex = 0;
          final StringBuffer sbLogsClass = StringBuffer();

          if (mensagem.modoDepuracao) {
            sbLogsClass.writeln('CLASSIFICAÇÃO DE CÉLULAS (${resFatiamento.linhas}x${resFatiamento.colunas} = $totalCelulas células)');
            sbLogsClass.writeln('Tempo total de classificação (batch=1): $tempoClassificadorMs ms\n');
            sbLogsClass.writeln('  [L, C] | Terreno Predito  | Conf. % | Coroas | Conf. %');
            sbLogsClass.writeln('---------|------------------|---------|--------|--------');
          }

          for (int l = 0; l < resFatiamento.linhas; l++) {
            final List<CelulaTabuleiro> linhaCelulas = [];
            for (int c = 0; c < resFatiamento.colunas; c++) {
              final int idxTerreno = cellIndex < resClassificador.indicesTerrenoPreditos.length
                  ? resClassificador.indicesTerrenoPreditos[cellIndex]
                  : 7;
              final int idxCoroas = cellIndex < resClassificador.indicesCoroasPreditos.length
                  ? resClassificador.indicesCoroasPreditos[cellIndex]
                  : 0;

              String nomeTerrenoStr = idxTerreno < metadados.classesTerreno.length
                  ? metadados.classesTerreno[idxTerreno]
                  : 'vazio';
              int qtdCoroasVal = idxCoroas < metadados.classesCoroas.length
                  ? metadados.classesCoroas[idxCoroas]
                  : 0;

              final double confT = cellIndex < resClassificador.probabilidadesTerreno.length
                  ? resClassificador.probabilidadesTerreno[cellIndex][idxTerreno]
                  : 1.0;
              final double confC = cellIndex < resClassificador.probabilidadesCoroas.length
                  ? resClassificador.probabilidadesCoroas[cellIndex][idxCoroas]
                  : 1.0;

              if (resFatiamento.celulaVaziaPorBordaPreta[cellIndex]) {
                nomeTerrenoStr = 'vazio';
                qtdCoroasVal = 0;
              }

              if (nomeTerrenoStr == 'castelo' || nomeTerrenoStr == 'vazio') {
                qtdCoroasVal = 0;
              }

              final celula = CelulaTabuleiro(
                linha: l,
                coluna: c,
                terreno: ExtensaoTipoTerreno.deTexto(nomeTerrenoStr),
                quantidadeCoroas: qtdCoroasVal,
                confiancaTerreno: confT,
                confiancaCoroas: confC,
              );
              linhaCelulas.add(celula);

              if (mensagem.modoDepuracao) {
                sbLogsClass.writeln(
                  '  [${l + 1}, ${c + 1}] | ${celula.terreno.nomeExibicao.padRight(16)} | ${(confT * 100).toStringAsFixed(1).padLeft(6)}% |   x$qtdCoroasVal   | ${(confC * 100).toStringAsFixed(1).padLeft(6)}%',
                );
              }

              cellIndex++;
            }
            gradeReal.add(linhaCelulas);
          }

          if (mensagem.modoDepuracao) {
            final int idxCentral = ((resFatiamento.linhas ~/ 2) * resFatiamento.colunas) + (resFatiamento.colunas ~/ 2);
            if (idxCentral < resClassificador.probabilidadesTerreno.length) {
              final probsCentralT = resClassificador.probabilidadesTerreno[idxCentral];
              final probsCentralC = resClassificador.probabilidadesCoroas[idxCentral];
              sbLogsClass.writeln('\nAuditoria Célula Central [3, 3] (Castelo):');
              sbLogsClass.writeln('  Probabilidades Terreno (8 classes): ${probsCentralT.map((v) => "${(v * 100).toStringAsFixed(1)}%").toList()}');
              sbLogsClass.writeln('  Probabilidades Coroas (4 classes): ${probsCentralC.map((v) => "${(v * 100).toStringAsFixed(1)}%").toList()}');
            }
          }

          final ResultadoPontuacao resultado = calculador.calcularPontuacao(
            grade: gradeReal,
            usaHarmonia: mensagem.usaHarmonia,
            usaReinoDoMeio: mensagem.usaReinoDoMeio,
            caminhoImagemLocal: resHomografia.caminhoImagemRetificada,
          );

          cronometroTotal.stop();

          String jsonDiagEtapa4 = '';
          if (mensagem.modoDepuracao) {
            final List<Map<String, dynamic>> celulasDetalhadas = [];
            int cIdx = 0;
            for (int l = 0; l < resFatiamento.linhas; l++) {
              for (int c = 0; c < resFatiamento.colunas; c++) {
                final celula = gradeReal[l][c];
                final List<double> logitsT = resClassificador.logitsTerreno[cIdx]
                    .map((v) => double.parse(v.toStringAsFixed(4)))
                    .toList();
                final List<double> logitsC = resClassificador.logitsCoroas[cIdx]
                    .map((v) => double.parse(v.toStringAsFixed(4)))
                    .toList();

                celulasDetalhadas.add({
                  'posicao': [l, c],
                  'logits_terreno': logitsT,
                  'terreno_predito': celula.terreno.name,
                  'confianca_terreno': double.parse(celula.confiancaTerreno.toStringAsFixed(4)),
                  'logits_coroas': logitsC,
                  'coroas_preditas': celula.quantidadeCoroas,
                  'confianca_coroas': double.parse(celula.confiancaCoroas.toStringAsFixed(4)),
                });
                cIdx++;
              }
            }

            final Map<String, dynamic> mapaDiagEtapa4 = {
              'nomes_saidas_onnx': resClassificador.nomesSaidasOnnx,
              'shape_logits_terreno': [totalCelulas, 8],
              'shape_logits_coroas': [totalCelulas, 4],
              'celulas_detalhadas': celulasDetalhadas,
              'pontuacao_total': resultado.pontuacaoTotal,
            };
            jsonDiagEtapa4 = const JsonEncoder.withIndent('  ').convert(mapaDiagEtapa4);
          }

          final Map<String, dynamic> resultadoJsonFinal = resultado.paraJson();
          final int tempoGeometriaMs = tempoHomografiaMs + tempoFatiamentoMs;

          final Map<String, dynamic> diagExec = {
            'sucesso': true,
            'confiancaDetector': (confiancaDet * 100).toStringAsFixed(1),
            'pontosContorno': resHomografia.quantidadePontosContorno,
            'metodoHomografia': resHomografia.metodoUsado,
            'gradeDetectada': '${resFatiamento.linhas}x${resFatiamento.colunas}',
            'tempoDetectorMs': tempoDetectorMs,
            'tempoGeometriaMs': tempoGeometriaMs,
            'tempoClassificadorMs': tempoClassificadorMs,
            'tempoTotalMs': cronometroTotal.elapsedMilliseconds,
          };
          resultadoJsonFinal['diagnosticoExecucao'] = diagExec;

          if (mensagem.modoDepuracao) {
            final auditoria = AuditoriaPipeline(
              caminhoImagemDetector: caminhoImgDetDebug,
              logsDetector: logsDetectorStr,
              jsonDiagnosticoEtapa1: jsonDiagEtapa1,
              caminhoImagemCantos: resHomografia.caminhoImagemCantosDebug,
              caminhoImagemRetificada: resHomografia.caminhoImagemRetificada,
              logsGeometria: logsGeometriaStr,
              jsonDiagnosticoEtapa2: jsonDiagEtapa2,
              caminhoImagemGrade: resFatiamento.caminhoImagemGradeDebug,
              caminhoAmostraCelulas: resFatiamento.caminhoAmostraCelulasDebug,
              caminhoCamada0: resFatiamento.caminhoCamada0Debug,
              caminhoCamada1: resFatiamento.caminhoCamada1Debug,
              caminhoCamada2: resFatiamento.caminhoCamada2Debug,
              logsFatiamento: resFatiamento.logsFatiamento,
              jsonDiagnosticoEtapa3: resFatiamento.jsonDiagnosticoEtapa3,
              logsClassificador: sbLogsClass.toString(),
              jsonDiagnosticoEtapa4: jsonDiagEtapa4,
              dataHora: DateTime.now(),
            );
            resultadoJsonFinal['auditoriaPipeline'] = auditoria.paraJson();

            mensagem.portaResposta.send(
              RespostaProgressoEtapa(
                etapa: 4,
                concluida: true,
                tempoEtapaMs: tempoClassificadorMs,
                caminhosImagens: const [],
                logsTexto: sbLogsClass.toString(),
                jsonDiagnosticoEtapa4: jsonDiagEtapa4,
              ),
            );
          }

          mensagem.portaResposta.send(
            RespostaProcessamento(
              sucesso: true,
              resultadoJson: resultadoJsonFinal,
              tempoExecucaoMs: cronometroTotal.elapsedMilliseconds,
            ),
          );
        } catch (e) {
          cronometroTotal.stop();
          if (mensagem.modoDepuracao) {
            mensagem.portaResposta.send(
              RespostaProgressoEtapa(
                etapa: etapaAtual,
                concluida: false,
                erro: 'Erro na etapa $etapaAtual: $e',
              ),
            );
          }
          mensagem.portaResposta.send(
            RespostaErro(mensagemErro: 'Erro na etapa $etapaAtual: $e'),
          );
        } finally {
          try {
            matOriginal?.dispose();
          } catch (_) {}
          try {
            imagemRetificadaMat?.dispose();
          } catch (_) {}
        }
      } else if (mensagem is ComandoExecutarDiagnostico) {
        final Stopwatch stopwatch = Stopwatch()..start();
        try {
          final int dimDetDiag = metadadosAtual?.dimensaoDetector ?? 564;
          await servicoOnnx.executarDetector(Float32List(1 * 3 * dimDetDiag * dimDetDiag));
          await servicoOnnx.executarClassificadorLote(
            Float32List(25 * 3 * 160 * 160),
            25,
          );
          stopwatch.stop();

          mensagem.portaResposta.send(
            RespostaDiagnostico(
              sucesso: true,
              tempoTesteMs: stopwatch.elapsedMilliseconds,
              celulasProcessadas: 25,
              resumoStatus: 'Inferência de diagnóstico executada com sucesso!',
            ),
          );
        } catch (e) {
          stopwatch.stop();
          mensagem.portaResposta.send(
            RespostaDiagnostico(
              sucesso: false,
              tempoTesteMs: stopwatch.elapsedMilliseconds,
              celulasProcessadas: 0,
              resumoStatus: 'Falha no teste sintético: $e',
            ),
          );
        }
      } else if (mensagem is ComandoFinalizar) {
        await servicoOnnx.liberarRecursos();
        portaComandos.close();
      }
    });
  }
}
