import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EstadoConfiguracoes {
  final bool padraoBonusHarmonia;
  final bool padraoBonusReinoDoMeio;
  final bool exibirGuiaEnquadramento;
  final bool modoEscuro;
  final bool usarBancadaDepuracao;

  const EstadoConfiguracoes({
    this.padraoBonusHarmonia = true,
    this.padraoBonusReinoDoMeio = true,
    this.exibirGuiaEnquadramento = true,
    this.modoEscuro = false,
    this.usarBancadaDepuracao = false,
  });

  /// O modo de depuração visual do tabuleiro é ativado/desativado junto ao Modo Desenvolvedor.
  bool get modoDepuracao => usarBancadaDepuracao;

  EstadoConfiguracoes copiarCom({
    bool? padraoBonusHarmonia,
    bool? padraoBonusReinoDoMeio,
    bool? exibirGuiaEnquadramento,
    bool? modoEscuro,
    bool? usarBancadaDepuracao,
  }) {
    return EstadoConfiguracoes(
      padraoBonusHarmonia: padraoBonusHarmonia ?? this.padraoBonusHarmonia,
      padraoBonusReinoDoMeio: padraoBonusReinoDoMeio ?? this.padraoBonusReinoDoMeio,
      exibirGuiaEnquadramento:
          exibirGuiaEnquadramento ?? this.exibirGuiaEnquadramento,
      modoEscuro: modoEscuro ?? this.modoEscuro,
      usarBancadaDepuracao: usarBancadaDepuracao ?? this.usarBancadaDepuracao,
    );
  }
}

class NotificadorConfiguracoes extends StateNotifier<EstadoConfiguracoes> {
  static const String _chaveBancada = 'usar_bancada_depuracao';

  NotificadorConfiguracoes() : super(const EstadoConfiguracoes()) {
    _carregarConfiguracoes();
  }

  Future<void> _carregarConfiguracoes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final usarBancada = prefs.getBool(_chaveBancada) ?? false;
      state = state.copiarCom(
        usarBancadaDepuracao: usarBancada,
      );
    } catch (_) {}
  }

  void alternarBonusHarmonia(bool valor) {
    state = state.copiarCom(padraoBonusHarmonia: valor);
  }

  void alternarBonusReinoDoMeio(bool valor) {
    state = state.copiarCom(padraoBonusReinoDoMeio: valor);
  }

  void alternarGuiaEnquadramento(bool valor) {
    state = state.copiarCom(exibirGuiaEnquadramento: valor);
  }

  void alternarModoEscuro(bool valor) {
    state = state.copiarCom(modoEscuro: valor);
  }

  Future<void> alternarUsarBancadaDepuracao(bool valor) async {
    state = state.copiarCom(usarBancadaDepuracao: valor);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_chaveBancada, valor);
    } catch (_) {}
  }
}

final provedorConfiguracoes =
    StateNotifierProvider<NotificadorConfiguracoes, EstadoConfiguracoes>((ref) {
  return NotificadorConfiguracoes();
});

final provedorModoDepuracao = Provider<bool>((ref) {
  return ref.watch(provedorConfiguracoes).modoDepuracao;
});
