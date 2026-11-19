import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../dominio/casos_de_uso/calculador_pontuacao_kingdomino.dart';
import '../../dominio/entidades/resultado_pontuacao.dart';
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
    String? erro,
  }) {
    return EstadoPartida(
      usaHarmonia: usaHarmonia ?? this.usaHarmonia,
      usaReinoDoMeio: usaReinoDoMeio ?? this.usaReinoDoMeio,
      processando: processando ?? this.processando,
      statusProcessamento: statusProcessamento ?? this.statusProcessamento,
      ultimoResultado: ultimoResultado ?? this.ultimoResultado,
      erro: erro ?? this.erro,
    );
  }
}

class NotificadorPartida extends StateNotifier<EstadoPartida> {
  final Ref ref;

  NotificadorPartida(this.ref) : super(const EstadoPartida());

  void definirBonusHarmonia(bool ativo) {
    state = state.copiarCom(usaHarmonia: ativo);
  }

  void definirBonusReinoDoMeio(bool ativo) {
    state = state.copiarCom(usaReinoDoMeio: ativo);
  }

  Future<bool> processarFotoTabuleiro(String caminhoImagem) async {
    state = state.copiarCom(
      processando: true,
      statusProcessamento: 'Analisando seu reino...',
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
      final resultado = _converterJsonEmResultadoPontuacao(mapa, caminhoImagem);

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

  ResultadoPontuacao _converterJsonEmResultadoPontuacao(
    Map<String, dynamic> json,
    String caminhoImagem,
  ) {
    final bool bonusHarmoniaAtivo = json['bonusHarmoniaAtivo'] as bool? ?? true;
    final bool bonusReinoDoMeioAtivo = json['bonusReinoDoMeioAtivo'] as bool? ?? true;

    final calculador = ref.read(provedorCalculadorPontuacao);
    final grade5x5 = calculador.gerarGradeExemploSintetica();
    final resultado = calculador.calcularPontuacao(
      grade: grade5x5,
      usaHarmonia: bonusHarmoniaAtivo,
      usaReinoDoMeio: bonusReinoDoMeioAtivo,
      caminhoImagemLocal: caminhoImagem,
    );

    return resultado;
  }
}

final provedorCalculadorPontuacao = Provider((ref) {
  return CalculadorPontuacaoKingdomino();
});

final provedorPartida =
    StateNotifierProvider<NotificadorPartida, EstadoPartida>((ref) {
  return NotificadorPartida(ref);
});
