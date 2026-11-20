import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/card_jogo.dart';
import 'tela_bancada_depuracao.dart';
import 'tela_configuracoes.dart';

/// Tela inicial do aplicativo onde o jogador escolhe o jogo a ser pontuado.
class TelaEscolhaJogo extends ConsumerWidget {
  const TelaEscolhaJogo({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: esquemaCores.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.remove_red_eye_rounded,
                color: esquemaCores.onPrimaryContainer,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'MeepleEye',
              style: tema.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Configurações',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const TelaConfiguracoes(),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Banner de Boas-Vindas acolhedor
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      esquemaCores.primaryContainer,
                      esquemaCores.secondaryContainer,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Assistente de Pontuação',
                      style: tema.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: esquemaCores.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Aponte a câmera para o tabuleiro e obtenha a pontuação final calculada por visão computacional.',
                      style: tema.textTheme.bodyMedium?.copyWith(
                        color: esquemaCores.onPrimaryContainer.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'Selecione o Jogo',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: esquemaCores.onSurface,
                ),
              ),
              const SizedBox(height: 14),

              // Card Principal Ativo: Reinos de Dominó (Kingdomino) -> Navega para a Bancada de Depuração
              CardJogo(
                titulo: 'Reinos de Dominó',
                subtitulo: 'Compatível com Kingdomino',
                descricao:
                    'Pontuação instantânea de reinos 5x5 através de inteligência artificial local com bancada de auditoria.',
                icone: Icons.castle_rounded,
                disponivel: true,
                tagDisponibilidade: 'Ativo',
                tagsBonus: const ['Harmonia (+5 pts)', 'Reino do Meio (+10 pts)'],
                aoPressionarIniciar: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const TelaBancadaDepuracao(),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),

              // Cards Bloqueados / Expansões Futuras
              const CardJogo(
                titulo: 'Queima de Dragões',
                subtitulo: 'Compatível com Dragomino',
                descricao:
                    'Contagem automática de ovos de dragão e correspondência de terrenos para pequenos cavaleiros.',
                icone: Icons.egg_rounded,
                disponivel: false,
                tagDisponibilidade: 'Em Breve',
              ),
              const SizedBox(height: 16),
              const CardJogo(
                titulo: 'Era de Ouro',
                subtitulo: 'Compatível com Queendomino',
                descricao:
                    'Suporte completo a torres, cavaleiros, impostos e construção de edifícios reais.',
                icone: Icons.king_bed_rounded,
                disponivel: false,
                tagDisponibilidade: 'Em Breve',
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}
