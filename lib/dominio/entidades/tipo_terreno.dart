import 'package:material_ui/material_ui.dart';

/// Tipos de terrenos suportados no jogo Kingdomino/Reinos de Dominó.
enum TipoTerreno {
  campo,
  floresta,
  lago,
  pantano,
  pasto,
  mina,
  castelo,
  vazio,
}

extension ExtensaoTipoTerreno on TipoTerreno {
  String get nomeExibicao {
    switch (this) {
      case TipoTerreno.campo:
        return 'Campo';
      case TipoTerreno.floresta:
        return 'Floresta';
      case TipoTerreno.lago:
        return 'Lago';
      case TipoTerreno.pantano:
        return 'Pântano';
      case TipoTerreno.pasto:
        return 'Pasto';
      case TipoTerreno.mina:
        return 'Mina';
      case TipoTerreno.castelo:
        return 'Castelo';
      case TipoTerreno.vazio:
        return 'Vazio';
    }
  }

  Color get corPrincipal {
    switch (this) {
      case TipoTerreno.campo:
        return const Color(0xFFFBC02D); // Amarelo Dourado
      case TipoTerreno.floresta:
        return const Color(0xFF2E7D32); // Verde Escuro
      case TipoTerreno.lago:
        return const Color(0xFF0288D1); // Azul Claro
      case TipoTerreno.pantano:
        return const Color(0xFF6A1B9A); // Roxo Pântano
      case TipoTerreno.pasto:
        return const Color(0xFF7CB342); // Verde Claro Pasto
      case TipoTerreno.mina:
        return const Color(0xFF424242); // Cinza Escuro Mina
      case TipoTerreno.castelo:
        return const Color(0xFFD84315); // Laranja avermelhado Castelo
      case TipoTerreno.vazio:
        return const Color(0xFFB0BEC5); // Cinza claro
    }
  }

  IconData get icone {
    switch (this) {
      case TipoTerreno.campo:
        return Icons.grass;
      case TipoTerreno.floresta:
        return Icons.park;
      case TipoTerreno.lago:
        return Icons.water;
      case TipoTerreno.pantano:
        return Icons.water_drop;
      case TipoTerreno.pasto:
        return Icons.agriculture;
      case TipoTerreno.mina:
        return Icons.hardware;
      case TipoTerreno.castelo:
        return Icons.fort;
      case TipoTerreno.vazio:
        return Icons.check_box_outline_blank;
    }
  }

  /// Mapeia os nomes das classes exportados pelo modelo Python para os enums de TipoTerreno.
  static TipoTerreno deTexto(String texto) {
    final limpo = texto.trim().toLowerCase();
    switch (limpo) {
      case 'deserto':
      case 'campo':
        return TipoTerreno.campo;
      case 'oceano':
      case 'lago':
        return TipoTerreno.lago;
      case 'planicie':
      case 'pasto':
        return TipoTerreno.pasto;
      case 'mineracao':
      case 'mina':
        return TipoTerreno.mina;
      case 'floresta':
        return TipoTerreno.floresta;
      case 'pantano':
      case 'pântano':
        return TipoTerreno.pantano;
      case 'castelo':
        return TipoTerreno.castelo;
      case 'vazio':
      default:
        return TipoTerreno.vazio;
    }
  }
}
