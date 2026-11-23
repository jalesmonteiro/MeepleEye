import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificadorFavoritos extends StateNotifier<Set<String>> {
  static const String _chavePrefs = 'jogos_favoritos';

  NotificadorFavoritos() : super({'kingdomino'}) {
    _carregarFavoritos();
  }

  Future<void> _carregarFavoritos() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lista = prefs.getStringList(_chavePrefs);
      if (lista != null) {
        state = lista.toSet();
      } else {
        state = {'kingdomino'};
        await prefs.setStringList(_chavePrefs, state.toList());
      }
    } catch (_) {
      // Em caso de falha na leitura dos favoritos, mantemos o padrão.
    }
  }

  Future<void> alternarFavorito(String gameId) async {
    final novoEstado = Set<String>.from(state);
    if (novoEstado.contains(gameId)) {
      novoEstado.remove(gameId);
    } else {
      novoEstado.add(gameId);
    }
    state = novoEstado;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_chavePrefs, novoEstado.toList());
    } catch (_) {}
  }

  bool ehFavorito(String gameId) => state.contains(gameId);
}

final provedorFavoritos =
    StateNotifierProvider<NotificadorFavoritos, Set<String>>((ref) {
  return NotificadorFavoritos();
});
