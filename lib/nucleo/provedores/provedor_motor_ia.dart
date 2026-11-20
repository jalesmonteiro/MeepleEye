import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../../dados/modelos/metadados_modelos.dart';
import '../../dados/repositorios/repositorio_modelos.dart';
import '../isolates/gerenciador_isolate_ia.dart';

/// Estado contendo as métricas e o status do motor de IA rodando no Isolate.
class EstadoMotorIa {
  final bool inicializado;
  final int tempoInicializacaoMs;
  final String status;
  final MetadadosModelos? metadados;
  final GerenciadorIsolateIa? gerenciadorIsolate;
  final String? ultimoErro;
  final Map<String, dynamic>? ultimoDiagnostico;

  const EstadoMotorIa({
    required this.inicializado,
    required this.tempoInicializacaoMs,
    required this.status,
    this.metadados,
    this.gerenciadorIsolate,
    this.ultimoErro,
    this.ultimoDiagnostico,
  });

  EstadoMotorIa copiarCom({
    bool? inicializado,
    int? tempoInicializacaoMs,
    String? status,
    MetadadosModelos? metadados,
    GerenciadorIsolateIa? gerenciadorIsolate,
    String? ultimoErro,
    Map<String, dynamic>? ultimoDiagnostico,
  }) {
    return EstadoMotorIa(
      inicializado: inicializado ?? this.inicializado,
      tempoInicializacaoMs: tempoInicializacaoMs ?? this.tempoInicializacaoMs,
      status: status ?? this.status,
      metadados: metadados ?? this.metadados,
      gerenciadorIsolate: gerenciadorIsolate ?? this.gerenciadorIsolate,
      ultimoErro: ultimoErro ?? this.ultimoErro,
      ultimoDiagnostico: ultimoDiagnostico ?? this.ultimoDiagnostico,
    );
  }
}

/// Provedor `AsyncNotifier` que inicializa o Isolate de IA silenciosamente assim que o app abre.
class NotificadorMotorIa extends AsyncNotifier<EstadoMotorIa> {
  @override
  Future<EstadoMotorIa> build() async {
    return await _inicializarMotor();
  }

  Future<EstadoMotorIa> _inicializarMotor() async {
    final Stopwatch cronometro = Stopwatch()..start();

    try {
      // 1. Carrega os metadados dos modelos a partir dos assets
      final metadados = await MetadadosModelos.carregarDosAssets(
        'assets/modelos/metadados_modelos.json',
      );

      // 2. Garante que os modelos ONNX existam no armazenamento local para a sessão nativa
      final caminhoDetector =
          await RepositorioModelos.copiarAssetParaArmazenamentoLocal(
        metadados.arquivoDetector,
      );

      final caminhoClassificador =
          await RepositorioModelos.copiarAssetParaArmazenamentoLocal(
        metadados.arquivoClassificador,
      );

      // 3. Obtém o diretório temporário na thread principal (Main UI Thread)
      final dirTemp = await getTemporaryDirectory();

      // 4. Inicializa o Isolate persistente em segundo plano
      final gerenciador = GerenciadorIsolateIa();
      final resultadoInit = await gerenciador.inicializar(
        metadados: metadados,
        caminhoDetectorDisco: caminhoDetector,
        caminhoClassificadorDisco: caminhoClassificador,
        diretorioTemporario: dirTemp.path,
      );

      cronometro.stop();

      return EstadoMotorIa(
        inicializado: resultadoInit.sucesso,
        tempoInicializacaoMs: resultadoInit.tempoInicializacaoMs > 0
            ? resultadoInit.tempoInicializacaoMs
            : cronometro.elapsedMilliseconds,
        status: resultadoInit.sucesso
            ? 'Motor ONNX Ativo e Pronto (Isolate)'
            : 'Erro na inicialização',
        metadados: metadados,
        gerenciadorIsolate: gerenciador,
        ultimoErro: resultadoInit.sucesso ? null : resultadoInit.mensagemStatus,
      );
    } catch (e) {
      cronometro.stop();
      return EstadoMotorIa(
        inicializado: false,
        tempoInicializacaoMs: cronometro.elapsedMilliseconds,
        status: 'Falha de inicialização: $e',
        ultimoErro: e.toString(),
      );
    }
  }

  /// Registra no estado as métricas reais de diagnóstico vinda da última análise de imagem.
  void registrarDiagnosticoExecucaoReal(Map<String, dynamic> diagnostico) {
    final estadoAtual = state.value;
    if (estadoAtual != null) {
      state = AsyncData(
        estadoAtual.copiarCom(
          status: 'Última execução real concluída com sucesso',
          ultimoDiagnostico: diagnostico,
        ),
      );
    }
  }

  /// Executa um teste sintético de inferência disparando solicitação para o Isolate.
  Future<void> executarTesteSintetico() async {
    final estadoAtual = state.value;
    if (estadoAtual == null ||
        !estadoAtual.inicializado ||
        estadoAtual.gerenciadorIsolate == null) {
      return;
    }

    state = AsyncData(
      estadoAtual.copiarCom(status: 'Executando teste sintético no Isolate...'),
    );

    final resultadoDiag =
        await estadoAtual.gerenciadorIsolate!.executarDiagnostico();

    state = AsyncData(
      estadoAtual.copiarCom(
        status: resultadoDiag.sucesso
            ? 'Teste sintético concluído com sucesso!'
            : 'Falha no teste sintético',
        ultimoDiagnostico: {
          'sucesso': resultadoDiag.sucesso,
          'tempoTesteMs': resultadoDiag.tempoTesteMs,
          'celulasProcessadas': resultadoDiag.celulasProcessadas,
          'resumoStatus': resultadoDiag.resumoStatus,
        },
      ),
    );
  }
}

final provedorMotorIa =
    AsyncNotifierProvider<NotificadorMotorIa, EstadoMotorIa>(() {
  return NotificadorMotorIa();
});
