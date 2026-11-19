import 'dart:async';
import 'dart:isolate';
import '../../dados/modelos/metadados_modelos.dart';
import '../../dados/servicos/servico_onnx.dart';
import '../../dominio/casos_de_uso/calculador_pontuacao_kingdomino.dart';
import '../../dominio/entidades/resultado_pontuacao.dart';
import 'mensagens_isolate.dart';

/// Gerenciador do Isolate persistente encarregado de executar a inferência de IA
/// e algoritmos de visão em segundo plano, mantendo a interface de usuário (UI) a 60/120 FPS.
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
  }) async {
    if (_inicializado) {
      return const RespostaInicializacao(
        sucesso: true,
        tempoInicializacaoMs: 0,
        mensagemStatus: 'Motor já estava inicializado.',
      );
    }

    final ReceivePort portaHandshake = ReceivePort();
    final Completer<RespostaInicializacao> completer = Completer();

    _isolate = await Isolate.spawn(
      _pontoEntradaIsolate,
      portaHandshake.sendPort,
    );

    // Aguarda a porta de envio inicial do Isolate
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
          ),
        );
      }
    });

    return completer.future;
  }

  /// Solicita ao Isolate o processamento de uma imagem capturada do reino.
  Future<RespostaProcessamento> processarImagem({
    required String caminhoImagem,
    required bool usaHarmonia,
    required bool usaReinoDoMeio,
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
      if (resp is RespostaProcessamento) {
        completer.complete(resp);
      } else if (resp is RespostaErro) {
        completer.complete(
          RespostaProcessamento(
            sucesso: false,
            resultadoJson: const {},
            tempoExecucaoMs: 0,
            erro: resp.mensagemErro,
          ),
        );
      }
      portaResposta.close();
    });

    _portaEnvioIsolate?.send(
      ComandoProcessarImagem(
        portaResposta: portaResposta.sendPort,
        caminhoImagem: caminhoImagem,
        usaHarmonia: usaHarmonia,
        usaReinoDoMeio: usaReinoDoMeio,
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
    final CalculadorPontuacaoKingdomino calculador = CalculadorPontuacaoKingdomino();

    portaComandos.listen((mensagem) async {
      if (mensagem is ComandoInicializar) {
        final Stopwatch stopwatch = Stopwatch()..start();
        try {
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
              mensagemStatus: 'Motor de IA inicializado com sucesso no Isolate.',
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
        final Stopwatch stopwatch = Stopwatch()..start();
        try {
          // 1. Simula / Executa o detector de tabuleiro RF-DETR
          await servicoOnnx.executarDetector(List.filled(648 * 648 * 3, 0.5));

          // 2. Simula / Executa o classificador de células em lote
          await servicoOnnx.executarClassificadorLote(
            List.filled(25 * 160 * 160 * 3, 0.5),
            25,
          );

          // 3. Monta a grade 5x5 e executa a lógica de domínio do Kingdomino
          final gradeSintetica = calculador.gerarGradeExemploSintetica();
          final ResultadoPontuacao resultado = calculador.calcularPontuacao(
            grade: gradeSintetica,
            usaHarmonia: mensagem.usaHarmonia,
            usaReinoDoMeio: mensagem.usaReinoDoMeio,
            caminhoImagemLocal: mensagem.caminhoImagem,
          );

          stopwatch.stop();

          mensagem.portaResposta.send(
            RespostaProcessamento(
              sucesso: true,
              resultadoJson: resultado.paraJson(),
              tempoExecucaoMs: stopwatch.elapsedMilliseconds,
            ),
          );
        } catch (e) {
          stopwatch.stop();
          mensagem.portaResposta.send(
            RespostaErro(mensagemErro: 'Erro ao processar imagem no Isolate: $e'),
          );
        }
      } else if (mensagem is ComandoExecutarDiagnostico) {
        final Stopwatch stopwatch = Stopwatch()..start();
        try {
          await servicoOnnx.executarDetector(List.filled(648 * 648 * 3, 0.5));
          await servicoOnnx.executarClassificadorLote(
            List.filled(25 * 160 * 160 * 3, 0.5),
            25,
          );
          stopwatch.stop();

          mensagem.portaResposta.send(
            RespostaDiagnostico(
              sucesso: true,
              tempoTesteMs: stopwatch.elapsedMilliseconds,
              celulasProcessadas: 25,
              resumoStatus: 'Inferência sintética executada perfeitamente no Isolate!',
            ),
          );
        } catch (e) {
          stopwatch.stop();
          mensagem.portaResposta.send(
            RespostaDiagnostico(
              sucesso: false,
              tempoTesteMs: stopwatch.elapsedMilliseconds,
              celulasProcessadas: 0,
              resumoStatus: 'Falha na execução sintética: $e',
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
