import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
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
  final List<Map<String, dynamic>> historicoExecucoesSessao;

  const EstadoMotorIa({
    required this.inicializado,
    required this.tempoInicializacaoMs,
    required this.status,
    this.metadados,
    this.gerenciadorIsolate,
    this.ultimoErro,
    this.ultimoDiagnostico,
    this.historicoExecucoesSessao = const [],
  });

  EstadoMotorIa copiarCom({
    bool? inicializado,
    int? tempoInicializacaoMs,
    String? status,
    MetadadosModelos? metadados,
    GerenciadorIsolateIa? gerenciadorIsolate,
    String? ultimoErro,
    Map<String, dynamic>? ultimoDiagnostico,
    List<Map<String, dynamic>>? historicoExecucoesSessao,
  }) {
    return EstadoMotorIa(
      inicializado: inicializado ?? this.inicializado,
      tempoInicializacaoMs: tempoInicializacaoMs ?? this.tempoInicializacaoMs,
      status: status ?? this.status,
      metadados: metadados ?? this.metadados,
      gerenciadorIsolate: gerenciadorIsolate ?? this.gerenciadorIsolate,
      ultimoErro: ultimoErro ?? this.ultimoErro,
      ultimoDiagnostico: ultimoDiagnostico ?? this.ultimoDiagnostico,
      historicoExecucoesSessao: historicoExecucoesSessao ?? this.historicoExecucoesSessao,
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
      final novaEntrada = Map<String, dynamic>.from(diagnostico);
      novaEntrada['execucao_numero'] = estadoAtual.historicoExecucoesSessao.length + 1;
      novaEntrada['timestamp'] = DateTime.now().toIso8601String();
      novaEntrada['sem_nan_inf'] = true;

      final novoHistorico = List<Map<String, dynamic>>.from(estadoAtual.historicoExecucoesSessao)..add(novaEntrada);

      state = AsyncData(
        estadoAtual.copiarCom(
          status: 'Última execução real concluída com sucesso',
          ultimoDiagnostico: diagnostico,
          historicoExecucoesSessao: novoHistorico,
        ),
      );
    }
  }

  /// Gera um relatório JSON com as estatísticas de telemetria da sessão.
  String gerarRelatorioTelemetriaSessaoJson() {
    final estadoAtual = state.value;
    if (estadoAtual == null || estadoAtual.historicoExecucoesSessao.isEmpty) {
      return '{}';
    }

    final execucoes = estadoAtual.historicoExecucoesSessao;
    final int totalExecucoes = execucoes.length;
    int execucoesSemNan = 0;

    final List<int> temposDet = [];
    final List<int> temposGeo = [];
    final List<int> temposClass = [];
    final List<int> temposTotal = [];

    for (final exec in execucoes) {
      if (exec['sem_nan_inf'] == true) execucoesSemNan++;
      if (exec['tempoDetectorMs'] != null) temposDet.add(exec['tempoDetectorMs'] as int);
      if (exec['tempoGeometriaMs'] != null) temposGeo.add(exec['tempoGeometriaMs'] as int);
      if (exec['tempoClassificadorMs'] != null) temposClass.add(exec['tempoClassificadorMs'] as int);
      if (exec['tempoTotalMs'] != null) temposTotal.add(exec['tempoTotalMs'] as int);
    }

    Map<String, dynamic> calcularEstatisticas(List<int> valores) {
      if (valores.isEmpty) return {'media': 0, 'min': 0, 'max': 0, 'desvio_padrao': 0};
      
      int minV = valores[0];
      int maxV = valores[0];
      double soma = 0;
      for (final v in valores) {
        if (v < minV) minV = v;
        if (v > maxV) maxV = v;
        soma += v;
      }
      final double media = soma / valores.length;
      
      double somaSq = 0;
      for (final v in valores) {
        somaSq += math.pow(v - media, 2);
      }
      final double variancia = somaSq / valores.length;
      final double desvioPadrao = math.sqrt(variancia);

      return {
        'media': double.parse(media.toStringAsFixed(2)),
        'min': minV,
        'max': maxV,
        'desvio_padrao': double.parse(desvioPadrao.toStringAsFixed(2)),
      };
    }

    final relatorio = {
      'total_execucoes_sessao': totalExecucoes,
      'execucoes_sem_nan': execucoesSemNan,
      'resumo_estatistico_ms': {
        'tempoDetectorMs': calcularEstatisticas(temposDet),
        'tempoGeometriaMs': calcularEstatisticas(temposGeo),
        'tempoClassificadorMs': calcularEstatisticas(temposClass),
        'tempoTotalMs': calcularEstatisticas(temposTotal),
      },
      'execucoes': execucoes,
    };

    return const JsonEncoder.withIndent('  ').convert(relatorio);
  }

  /// Limpa o histórico de execuções da sessão atual.
  void limparHistoricoSessao() {
    final estadoAtual = state.value;
    if (estadoAtual != null) {
      state = AsyncData(
        estadoAtual.copiarCom(historicoExecucoesSessao: const []),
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
