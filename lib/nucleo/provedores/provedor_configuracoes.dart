import 'package:flutter_riverpod/flutter_riverpod.dart';

class EstadoConfiguracoes {
  final bool padraoBonusHarmonia;
  final bool padraoBonusReinoDoMeio;
  final bool exibirGuiaEnquadramento;
  final bool modoEscuro;

  const EstadoConfiguracoes({
    this.padraoBonusHarmonia = true,
    this.padraoBonusReinoDoMeio = true,
    this.exibirGuiaEnquadramento = true,
    this.modoEscuro = false,
  });

  EstadoConfiguracoes copiarCom({
    bool? padraoBonusHarmonia,
    bool? padraoBonusReinoDoMeio,
    bool? exibirGuiaEnquadramento,
    bool? modoEscuro,
  }) {
    return EstadoConfiguracoes(
      padraoBonusHarmonia: padraoBonusHarmonia ?? this.padraoBonusHarmonia,
      padraoBonusReinoDoMeio: padraoBonusReinoDoMeio ?? this.padraoBonusReinoDoMeio,
      exibirGuiaEnquadramento:
          exibirGuiaEnquadramento ?? this.exibirGuiaEnquadramento,
      modoEscuro: modoEscuro ?? this.modoEscuro,
    );
  }
}

class NotificadorConfiguracoes extends StateNotifier<EstadoConfiguracoes> {
  NotificadorConfiguracoes() : super(const EstadoConfiguracoes());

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
}

final provedorConfiguracoes =
    StateNotifierProvider<NotificadorConfiguracoes, EstadoConfiguracoes>((ref) {
  return NotificadorConfiguracoes();
});
