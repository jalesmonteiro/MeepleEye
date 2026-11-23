import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../nucleo/provedores/provedor_configuracoes.dart';
import '../../nucleo/provedores/provedor_favoritos.dart';
import 'tela_bancada_depuracao.dart';
import 'tela_pontuacao_kingdomino.dart';
import 'tela_configuracoes.dart';

class _InfoJogo {
  final String id;
  final String title;
  final String thumbPath;
  final String bannerPath;
  final VoidCallback Function(BuildContext context, bool usarBancada) getOnTapCard;

  const _InfoJogo({
    required this.id,
    required this.title,
    required this.thumbPath,
    required this.bannerPath,
    required this.getOnTapCard,
  });
}

class TelaEscolhaJogo extends ConsumerWidget {
  const TelaEscolhaJogo({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favoritos = ref.watch(provedorFavoritos);
    final config = ref.watch(provedorConfiguracoes);

    final todosJogos = [
      _InfoJogo(
        id: 'azul',
        title: 'Azul',
        thumbPath: 'assets/games/azul_thumb.jpg',
        bannerPath: 'assets/games/azul_banner.webp',
        getOnTapCard: (context, usarBancada) => () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Em breve: Suporte para pontuação de Azul!'),
              duration: Duration(seconds: 2),
            ),
          );
        },
      ),
      _InfoJogo(
        id: 'carcassonne',
        title: 'Carcassonne',
        thumbPath: 'assets/games/carcassonne_thumb.jpg',
        bannerPath: 'assets/games/carcassonne_banner.webp',
        getOnTapCard: (context, usarBancada) => () {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Em breve: Suporte para pontuação de Carcassonne!'),
              duration: Duration(seconds: 2),
            ),
          );
        },
      ),
      _InfoJogo(
        id: 'kingdomino',
        title: 'Kingdomino',
        thumbPath: 'assets/games/kingdomino_thumb.jpg',
        bannerPath: 'assets/games/kingdomino_banner.webp',
        getOnTapCard: (context, usarBancada) => () {
          if (usarBancada) {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const TelaBancadaDepuracao(),
              ),
            );
          } else {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const TelaPontuacaoKingdomino(),
              ),
            );
          }
        },
      ),
    ];

    // Ordena para que os jogos favoritos apareçam no topo
    final jogosOrdenados = List<_InfoJogo>.from(todosJogos)
      ..sort((a, b) {
        final aFav = favoritos.contains(a.id);
        final bFav = favoritos.contains(b.id);
        if (aFav && !bFav) return -1;
        if (!aFav && bFav) return 1;
        return 0;
      });

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage('assets/ui/bg.jpg'),
            fit: BoxFit.cover,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(context),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 20.0),
                  child: Column(
                    children: [
                      _buildBanner(),
                      const SizedBox(height: 32),
                      ...jogosOrdenados.map((jogo) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 20.0),
                          child: _buildGameItem(
                            context: context,
                            ref: ref,
                            id: jogo.id,
                            title: jogo.title,
                            thumbPath: jogo.thumbPath,
                            bannerPath: jogo.bannerPath,
                            isFavorite: favoritos.contains(jogo.id),
                            onTapCard: jogo.getOnTapCard(context, config.usarBancadaDepuracao),
                          ),
                        );
                      }),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Stack(
      alignment: Alignment.centerRight,
      children: [
        Image.asset(
          'assets/ui/header.webp',
          width: double.infinity,
          fit: BoxFit.fitWidth,
          errorBuilder: (context, error, stackTrace) {
            return Container(
              height: 70,
              color: Colors.brown.shade800,
            );
          },
        ),
        Positioned(
          right: 12,
          top: 8,
          bottom: 8,
          child: _BotaoConfiguracoes(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const TelaConfiguracoes()),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildBanner() {
    return Image.asset(
      'assets/ui/mensagem.webp',
      fit: BoxFit.contain,
      width: double.infinity,
      errorBuilder: (context, error, stackTrace) {
        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF3E5AB),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: const Color(0xFFC4A470), width: 2),
          ),
          child: const Row(
            children: [
              Icon(Icons.camera_alt, color: Color(0xFF8B5A2B), size: 36),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Poupe tempo e foque na diversão!\nBasta apontar a câmera para o tabuleiro final e tirar uma foto para calcular os pontos instantaneamente.',
                  style: TextStyle(color: Color(0xFF5D4037)),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildGameItem({
    required BuildContext context,
    required WidgetRef ref,
    required String id,
    required String title,
    required String thumbPath,
    required String bannerPath,
    required bool isFavorite,
    required VoidCallback onTapCard,
  }) {
    final bgImagePath = isFavorite
        ? 'assets/ui/bg_fav.webp'
        : 'assets/ui/list_item_default_bg.webp';

    return Container(
      decoration: BoxDecoration(
        image: DecorationImage(
          image: AssetImage(bgImagePath),
          fit: BoxFit.fill,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black38,
            offset: Offset(0, 4),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onTapCard,
            child: Padding(
              padding: EdgeInsets.only(
                left: isFavorite ? 22 : 18,
                right: isFavorite ? 22 : 18,
                top: isFavorite ? 16 : 14,
                bottom: isFavorite ? 8 : 14,
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          offset: Offset(1, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        thumbPath,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) {
                          return Container(
                            color: Colors.brown.shade400,
                            child: const Icon(Icons.casino, color: Colors.white),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'LilitaOne',
                        fontSize: 26,
                        color: Color(0xFFFFF0D4),
                        shadows: [
                          Shadow(offset: Offset(1.5, 1.5), color: Colors.black54),
                        ],
                      ),
                    ),
                  ),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      ref.read(provedorFavoritos.notifier).alternarFavorito(id);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Image.asset(
                        isFavorite
                            ? 'assets/icons/ic_star_active.webp'
                            : 'assets/icons/ic_star_inactive.webp',
                        width: 38,
                        height: 38,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return Icon(
                            isFavorite ? Icons.star : Icons.star_border,
                            color: isFavorite
                                ? const Color(0xFFFFD700)
                                : const Color(0xFF4A2B18),
                            size: 38,
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isFavorite)
            InkWell(
              onTap: onTapCard,
              child: Container(
                height: 195, // Ajuste conforme a altura desejada do quadro
                width: double.infinity,
                margin: const EdgeInsets.only(
                  left: 10,   // Reduzido de 24 para encostar na moldura esquerda
                  right: 10,  // Reduzido de 24 para encostar na moldura direita
                  top: 18,    // Ajuste para começar logo abaixo da barra divisória de madeira
                  bottom: 20, // Reduzido de 20 para encostar na moldura inferior
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: Image.asset(
                    bannerPath,
                    fit: BoxFit.cover, // Preenche toda a área do Container sem sobras
                    alignment: Alignment.center,
                    errorBuilder: (context, error, stackTrace) {
                      return Container(
                        color: Colors.brown.shade300,
                        child: Center(
                          child: Text(
                            '$title FAVORITO',
                            style: const TextStyle(
                              fontFamily: 'LilitaOne',
                              fontSize: 24,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _BotaoConfiguracoes extends StatefulWidget {
  final VoidCallback onTap;

  const _BotaoConfiguracoes({required this.onTap});

  @override
  State<_BotaoConfiguracoes> createState() => _BotaoConfiguracoesState();
}

class _BotaoConfiguracoesState extends State<_BotaoConfiguracoes> {
  bool _pressionado = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressionado = true),
      onTapUp: (_) {
        setState(() => _pressionado = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressionado = false),
      child: Image.asset(
        _pressionado
            ? 'assets/btn/btn_conf_active.webp'
            : 'assets/btn/btn_conf_inactive.webp',
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) {
          return const Icon(Icons.settings, color: Color(0xFFFFF0D4), size: 30);
        },
      ),
    );
  }
}
