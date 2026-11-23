import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../dominio/casos_de_uso/calculador_pontuacao_kingdomino.dart';
import '../../dominio/entidades/auditoria_pipeline.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/resultado_pontuacao.dart';
import '../../dominio/entidades/tipo_terreno.dart';
import '../isolates/mensagens_isolate.dart';
import 'provedor_motor_ia.dart';

class EstadoPartida {
  final bool usaHarmonia;
  final bool usaReinoDoMeio;
  final bool processando;
  final String statusProcessamento;
  final ResultadoPontuacao? ultimoResultado;
  final String? erro;

  const EstadoPartida({
    this.usaHarmonia = true,
    this.usaReinoDoMeio = true,
    this.processando = false,
    this.statusProcessamento = '',
    this.ultimoResultado,
    this.erro,
  });

  EstadoPartida copiarCom({
    bool? usaHarmonia,
    bool? usaReinoDoMeio,
    bool? processando,
    String? statusProcessamento,
    ResultadoPontuacao? ultimoResultado,
    bool limparUltimoResultado = false,
    String? erro,
    bool limparErro = false,
  }) {
    return EstadoPartida(
      usaHarmonia: usaHarmonia ?? this.usaHarmonia,
      usaReinoDoMeio: usaReinoDoMeio ?? this.usaReinoDoMeio,
      processando: processando ?? this.processando,
      statusProcessamento: statusProcessamento ?? this.statusProcessamento,
      ultimoResultado: limparUltimoResultado
          ? null
          : (ultimoResultado ?? this.ultimoResultado),
      erro: limparErro ? null : (erro ?? this.erro),
    );
  }
}

class NotificadorPartida extends StateNotifier<EstadoPartida> {
  final Ref ref;

  NotificadorPartida(this.ref) : super(const EstadoPartida());

  void definirBonusHarmonia(bool ativo) {
    state = state.copiarCom(usaHarmonia: ativo);
    _recalcularScoreComNovosBonus();
  }

  void definirBonusReinoDoMeio(bool ativo) {
    state = state.copiarCom(usaReinoDoMeio: ativo);
    _recalcularScoreComNovosBonus();
  }

  void _recalcularScoreComNovosBonus() {
    final res = state.ultimoResultado;
    if (res != null) {
      final calculador = ref.read(provedorCalculadorPontuacao);
      final novoRes = calculador.calcularPontuacao(
        grade: res.grade5x5,
        usaHarmonia: state.usaHarmonia,
        usaReinoDoMeio: state.usaReinoDoMeio,
        caminhoImagemLocal: res.caminhoImagemLocal,
      );
      state = state.copiarCom(ultimoResultado: novoRes);
    }
  }

  void limparResultado() {
    state = state.copiarCom(
      processando: false,
      limparUltimoResultado: true,
      limparErro: true,
      statusProcessamento: '',
    );
  }

  Future<bool> processarFotoTabuleiro(String caminhoImagem) async {
    state = state.copiarCom(
      processando: true,
      statusProcessamento: 'Analisando seu reino...',
      ultimoResultado: null,
      erro: null,
    );

    final estadoIa = ref.read(provedorMotorIa).value;
    if (estadoIa == null || estadoIa.gerenciadorIsolate == null) {
      state = state.copiarCom(
        processando: false,
        erro: 'Motor de visão computacional ainda não está pronto.',
      );
      return false;
    }

    final resposta = await estadoIa.gerenciadorIsolate!.processarImagem(
      caminhoImagem: caminhoImagem,
      usaHarmonia: state.usaHarmonia,
      usaReinoDoMeio: state.usaReinoDoMeio,
    );

    if (resposta.sucesso) {
      final mapa = resposta.resultadoJson;

      if (mapa['diagnosticoExecucao'] != null) {
        ref.read(provedorMotorIa.notifier).registrarDiagnosticoExecucaoReal(
              mapa['diagnosticoExecucao'] as Map<String, dynamic>,
            );
      }

      final resultado = _converterJsonEmResultadoPontuacao(mapa);

      state = state.copiarCom(
        processando: false,
        ultimoResultado: resultado,
      );
      return true;
    } else {
      state = state.copiarCom(
        processando: false,
        erro: resposta.erro ?? 'Falha ao processar imagem.',
      );
      return false;
    }
  }

  /// Executa o pipeline completo em modo de depuração passo a passo, salvando o ResultadoPontuacao real e retornando a AuditoriaPipeline.
  Future<AuditoriaPipeline?> processarFotoTabuleiroParaDepuracao(
    String caminhoImagem, {
    void Function(RespostaProgressoEtapa progresso)? aoAtualizarProgresso,
  }) async {
    state = state.copiarCom(
      processando: true,
      statusProcessamento: 'Gerando artefatos de depuração...',
      ultimoResultado: null,
      erro: null,
    );

    final estadoIa = ref.read(provedorMotorIa).value;
    if (estadoIa == null || estadoIa.gerenciadorIsolate == null) {
      state = state.copiarCom(
        processando: false,
        erro: 'Motor de IA inativo.',
      );
      return null;
    }

    final resposta = await estadoIa.gerenciadorIsolate!.processarImagem(
      caminhoImagem: caminhoImagem,
      usaHarmonia: state.usaHarmonia,
      usaReinoDoMeio: state.usaReinoDoMeio,
      modoDepuracao: true,
      aoAtualizarProgresso: aoAtualizarProgresso,
    );

    if (resposta.sucesso) {
      final mapa = resposta.resultadoJson;

      if (mapa['diagnosticoExecucao'] != null) {
        ref.read(provedorMotorIa.notifier).registrarDiagnosticoExecucaoReal(
              mapa['diagnosticoExecucao'] as Map<String, dynamic>,
            );
      }

      final resultado = _converterJsonEmResultadoPontuacao(mapa);

      state = state.copiarCom(
        processando: false,
        ultimoResultado: resultado,
      );

      if (mapa['auditoriaPipeline'] != null) {
        final mapaAudit = mapa['auditoriaPipeline'] as Map<String, dynamic>;
        return AuditoriaPipeline.doJson(mapaAudit);
      }
    } else {
      state = state.copiarCom(
        processando: false,
        erro: resposta.erro ?? 'Falha ao processar imagem para depuração.',
      );
    }
    return null;
  }

  /// Permite a edição manual de uma célula da grade (1-Toque) e recalcula instantaneamente a pontuação.
  void atualizarCelulaManual(
    int linha,
    int coluna,
    TipoTerreno novoTerreno,
    int novasCoroas,
  ) {
    final resultadoAtual = state.ultimoResultado;
    if (resultadoAtual == null) return;

    final List<List<CelulaTabuleiro>> novaGrade = resultadoAtual.grade5x5.map((l) {
      return l.map((c) => c).toList();
    }).toList();

    if (linha >= 0 &&
        linha < novaGrade.length &&
        coluna >= 0 &&
        coluna < novaGrade[linha].length) {
      novaGrade[linha][coluna] = novaGrade[linha][coluna].copiarCom(
        terreno: novoTerreno,
        quantidadeCoroas: novasCoroas,
      );

      final calculador = ref.read(provedorCalculadorPontuacao);
      final novoResultado = calculador.calcularPontuacao(
        grade: novaGrade,
        usaHarmonia: resultadoAtual.bonusHarmoniaAtivo,
        usaReinoDoMeio: resultadoAtual.bonusReinoDoMeioAtivo,
        caminhoImagemLocal: resultadoAtual.caminhoImagemLocal,
      );

      state = state.copiarCom(ultimoResultado: novoResultado);
    }
  }

  ResultadoPontuacao _converterJsonEmResultadoPontuacao(Map<String, dynamic> json) {
    final bool bonusHarmoniaAtivo = json['bonusHarmoniaAtivo'] as bool? ?? true;
    final bool bonusReinoDoMeioAtivo = json['bonusReinoDoMeioAtivo'] as bool? ?? true;
    final String? caminhoImg = json['caminhoImagemLocal'] as String?;

    final List<dynamic>? rawGrade = json['grade5x5'] as List<dynamic>?;
    final List<List<CelulaTabuleiro>> gradeReconstruida = [];

    if (rawGrade != null && rawGrade.isNotEmpty) {
      for (final rawLinha in rawGrade) {
        final List<CelulaTabuleiro> linha = [];
        for (final rawCel in (rawLinha as List<dynamic>)) {
          linha.add(CelulaTabuleiro.doJson(rawCel as Map<String, dynamic>));
        }
        gradeReconstruida.add(linha);
      }
    }

    final calculador = ref.read(provedorCalculadorPontuacao);

    if (gradeReconstruida.isNotEmpty) {
      return calculador.calcularPontuacao(
        grade: gradeReconstruida,
        usaHarmonia: bonusHarmoniaAtivo,
        usaReinoDoMeio: bonusReinoDoMeioAtivo,
        caminhoImagemLocal: caminhoImg,
      );
    }

    final gradeSintetica = calculador.gerarGradeExemploSintetica();
    return calculador.calcularPontuacao(
      grade: gradeSintetica,
      usaHarmonia: bonusHarmoniaAtivo,
      usaReinoDoMeio: bonusReinoDoMeioAtivo,
      caminhoImagemLocal: caminhoImg,
    );
  }
}

final provedorCalculadorPontuacao = Provider((ref) {
  return CalculadorPontuacaoKingdomino();
});

final provedorPartida =
    StateNotifierProvider<NotificadorPartida, EstadoPartida>((ref) {
  return NotificadorPartida(ref);
});
