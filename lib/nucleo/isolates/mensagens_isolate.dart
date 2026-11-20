import 'dart:isolate';
import 'package:flutter/services.dart';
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
  final RootIsolateToken? rootIsolateToken;
  final String diretorioTemporario;

  const ComandoInicializar({
    required this.portaResposta,
    required this.metadados,
    required this.caminhoDetectorDisco,
    required this.caminhoClassificadorDisco,
    this.rootIsolateToken,
    required this.diretorioTemporario,
  });
}

class ComandoProcessarImagem extends ComandoIsolate {
  final SendPort portaResposta;
  final String caminhoImagem;
  final bool usaHarmonia;
  final bool usaReinoDoMeio;
  final bool modoDepuracao;

  const ComandoProcessarImagem({
    required this.portaResposta,
    required this.caminhoImagem,
    required this.usaHarmonia,
    required this.usaReinoDoMeio,
    this.modoDepuracao = false,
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

class RespostaProgressoEtapa extends RespostaIsolate {
  final int etapa;
  final bool concluida;
  final int tempoEtapaMs;
  final List<String> caminhosImagens;
  final String logsTexto;
  final String? jsonDiagnosticoEtapa1;
  final String? jsonDiagnosticoEtapa2;
  final String? jsonDiagnosticoEtapa3;
  final String? jsonDiagnosticoEtapa4;
  final String? erro;

  const RespostaProgressoEtapa({
    required this.etapa,
    required this.concluida,
    this.tempoEtapaMs = 0,
    this.caminhosImagens = const [],
    this.logsTexto = '',
    this.jsonDiagnosticoEtapa1,
    this.jsonDiagnosticoEtapa2,
    this.jsonDiagnosticoEtapa3,
    this.jsonDiagnosticoEtapa4,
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
