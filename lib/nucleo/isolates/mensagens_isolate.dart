import 'dart:isolate';
import '../../dados/modelos/metadados_modelos.dart';

/// Classe base de mensagens enviadas para o Isolate de IA.
abstract class ComandoIsolate {
  const ComandoIsolate();
}

class ComandoInicializar extends ComandoIsolate {
  final SendPort portaResposta;
  final MetadadosModelos metadados;
  final String caminhoDetectorDisco;
  final String caminhoClassificadorDisco;

  const ComandoInicializar({
    required this.portaResposta,
    required this.metadados,
    required this.caminhoDetectorDisco,
    required this.caminhoClassificadorDisco,
  });
}

class ComandoProcessarImagem extends ComandoIsolate {
  final SendPort portaResposta;
  final String caminhoImagem;
  final bool usaHarmonia;
  final bool usaReinoDoMeio;

  const ComandoProcessarImagem({
    required this.portaResposta,
    required this.caminhoImagem,
    required this.usaHarmonia,
    required this.usaReinoDoMeio,
  });
}

class ComandoExecutarDiagnostico extends ComandoIsolate {
  final SendPort portaResposta;

  const ComandoExecutarDiagnostico({required this.portaResposta});
}

class ComandoFinalizar extends ComandoIsolate {
  const ComandoFinalizar();
}

/// Classe base de respostas enviadas pelo Isolate de IA.
abstract class RespostaIsolate {
  const RespostaIsolate();
}

class RespostaInicializacao extends RespostaIsolate {
  final bool sucesso;
  final int tempoInicializacaoMs;
  final String mensagemStatus;

  const RespostaInicializacao({
    required this.sucesso,
    required this.tempoInicializacaoMs,
    required this.mensagemStatus,
  });
}

class RespostaProcessamento extends RespostaIsolate {
  final bool sucesso;
  final Map<String, dynamic> resultadoJson;
  final int tempoExecucaoMs;
  final String? erro;

  const RespostaProcessamento({
    required this.sucesso,
    required this.resultadoJson,
    required this.tempoExecucaoMs,
    this.erro,
  });
}

class RespostaDiagnostico extends RespostaIsolate {
  final bool sucesso;
  final int tempoTesteMs;
  final int celulasProcessadas;
  final String resumoStatus;

  const RespostaDiagnostico({
    required this.sucesso,
    required this.tempoTesteMs,
    required this.celulasProcessadas,
    required this.resumoStatus,
  });
}

class RespostaErro extends RespostaIsolate {
  final String mensagemErro;

  const RespostaErro({required this.mensagemErro});
}
