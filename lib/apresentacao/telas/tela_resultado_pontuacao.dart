import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/tipo_terreno.dart';
import '../../nucleo/provedores/provedor_partida.dart';
import '../widgets/grade_auditoria_tabuleiro.dart';
import 'tela_captura_tabuleiro.dart';
import 'tela_escolha_jogo.dart';

/// Tela 3 — Resultado e Auditoria Visual Interativa da Pontuação.
class TelaResultadoPontuacao extends ConsumerWidget {
  const TelaResultadoPontuacao({super.key});

  void _exibirBottomSheetEdicaoCelula(
    BuildContext context,
    WidgetRef ref,
    CelulaTabuleiro celula,
  ) {
    TipoTerreno terrenoSelecionado = celula.terreno;
    int coroasSelecionadas = celula.quantidadeCoroas;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setStateModal) {
            final tema = Theme.of(context);
            final esquemaCores = tema.colorScheme;

            return Padding(
              padding: EdgeInsets.only(
                left: 24,
                right: 24,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: esquemaCores.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Icon(
                        Icons.edit_location_alt_rounded,
                        color: esquemaCores.primary,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Editar Célula [${celula.linha + 1}, ${celula.coluna + 1}]',
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Seleção de Tipo de Terreno
                  Text(
                    'Tipo de Terreno',
                    style: tema.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: TipoTerreno.values.map((terreno) {
                      final bool selecionado = terreno == terrenoSelecionado;
                      return ChoiceChip(
                        selected: selecionado,
                        avatar: Icon(
                          terreno.icone,
                          size: 18,
                          color: selecionado
                              ? Colors.white
                              : terreno.corPrincipal,
                        ),
                        label: Text(terreno.nomeExibicao),
                        selectedColor: terreno.corPrincipal,
                        labelStyle: TextStyle(
                          color: selecionado ? Colors.white : esquemaCores.onSurface,
                          fontWeight: FontWeight.bold,
                        ),
                        onSelected: (val) {
                          if (val) {
                            setStateModal(() {
                              terrenoSelecionado = terreno;
                            });
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),

                  // Seleção de Quantidade de Coroas (0 a 3)
                  Text(
                    'Quantidade de Coroas',
                    style: tema.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: List.generate(4, (idx) {
                      final bool selecionado = idx == coroasSelecionadas;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            selected: selecionado,
                            label: Center(
                              child: Text(
                                idx == 0 ? '0' : '👑 x$idx',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: selecionado
                                      ? Colors.white
                                      : esquemaCores.onSurface,
                                ),
                              ),
                            ),
                            selectedColor: Colors.amber.shade800,
                            onSelected: (val) {
                              if (val) {
                                setStateModal(() {
                                  coroasSelecionadas = idx;
                                });
                              }
                            },
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 28),

                  // Botão Salvar e Recalcular
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        ref.read(provedorPartida.notifier).atualizarCelulaManual(
                              celula.linha,
                              celula.coluna,
                              terrenoSelecionado,
                              coroasSelecionadas,
                            );
                        Navigator.of(context).pop();
                      },
                      icon: const Icon(Icons.check_rounded),
                      label: const Text('Salvar e Recalcular Placar'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;
    final estadoPartida = ref.watch(provedorPartida);
    final resultado = estadoPartida.ultimoResultado;

    if (resultado == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Resultado')),
        body: const Center(
          child: Text('Nenhum resultado processado.'),
        ),
      );
    }

    final int linhas = resultado.grade5x5.length;
    final int colunas = resultado.grade5x5.isNotEmpty ? resultado.grade5x5[0].length : 5;

    return Scaffold(
      appBar: AppBar(
        title: Text('Auditoria (${linhas}x$colunas)'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Placar Total com destaque em Material 3
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      esquemaCores.primary,
                      esquemaCores.tertiary,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: esquemaCores.primary.withValues(alpha: 0.3),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Text(
                      'PONTUAÇÃO TOTAL',
                      style: tema.textTheme.labelMedium?.copyWith(
                        color: esquemaCores.onPrimary.withValues(alpha: 0.8),
                        letterSpacing: 1.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${resultado.pontuacaoTotal}',
                      style: tema.textTheme.displayLarge?.copyWith(
                        color: esquemaCores.onPrimary,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    Text(
                      'Pontos Conquistados',
                      style: tema.textTheme.titleMedium?.copyWith(
                        color: esquemaCores.onPrimary.withValues(alpha: 0.9),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Imagem Auditável do Tabuleiro Retificado com AspectRatio 1:1 e InteractiveViewer (Zoom e Toque 1-Tap)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Tabuleiro Auditável (${linhas}x$colunas)',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Row(
                    children: [
                      Icon(
                        Icons.touch_app_rounded,
                        size: 16,
                        color: esquemaCores.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Toque para editar',
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: esquemaCores.primary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AspectRatio(
                  aspectRatio: 1.0,
                  child: Container(
                    color: Colors.black,
                    child: InteractiveViewer(
                      maxScale: 4.0,
                      minScale: 1.0,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          // Imagem de fundo do tabuleiro retificado em proporção 1:1
                          if (resultado.caminhoImagemLocal != null &&
                              File(resultado.caminhoImagemLocal!).existsSync())
                            Image.file(
                              File(resultado.caminhoImagemLocal!),
                              fit: BoxFit.fill,
                            )
                          else
                            Container(
                              color: esquemaCores.surfaceContainerHighest,
                              child: const Center(
                                child: Icon(
                                  Icons.grid_on_rounded,
                                  size: 80,
                                  color: Colors.white24,
                                ),
                              ),
                            ),

                          // Sobreposição auditável da grade e coroas com callback de toque
                          GradeAuditoriaTabuleiro(
                            grade5x5: resultado.grade5x5,
                            regioes: resultado.regioes,
                            aoTocarCelula: (l, c) {
                              final celula = resultado.grade5x5[l][c];
                              _exibirBottomSheetEdicaoCelula(context, ref, celula);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Detalhamento dos Bônus
              if (resultado.bonusHarmoniaAtivo || resultado.bonusReinoDoMeioAtivo) ...[
                Text(
                  'Bônus Especiais',
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (resultado.bonusHarmoniaAtivo)
                      Expanded(
                        child: _CardBonus(
                          titulo: 'Harmonia',
                          pontos: resultado.pontosBonusHarmonia,
                          conquistado: resultado.pontosBonusHarmonia > 0,
                        ),
                      ),
                    if (resultado.bonusHarmoniaAtivo && resultado.bonusReinoDoMeioAtivo)
                      const SizedBox(width: 12),
                    if (resultado.bonusReinoDoMeioAtivo)
                      Expanded(
                        child: _CardBonus(
                          titulo: 'Reino do Meio',
                          pontos: resultado.pontosBonusReinoDoMeio,
                          conquistado: resultado.pontosBonusReinoDoMeio > 0,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
              ],

              // Detalhamento de cada região pontuada
              Text(
                'Detalhamento por Território',
                style: tema.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),

              if (resultado.regioes.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Nenhuma região com coroas pontuou neste reino.'),
                  ),
                )
              else
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: resultado.regioes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final regiao = resultado.regioes[index];
                    return _ExtensaoListTileRegiao.itemRegiao(context, regiao);
                  },
                ),

              const SizedBox(height: 32),

              // Botões de Ação Inferiores
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).pushReplacement(
                          MaterialPageRoute(
                            builder: (context) => const TelaCapturaTabuleiro(),
                          ),
                        );
                      },
                      icon: const Icon(Icons.person_add_rounded),
                      label: const Text('Pontuar Outro Jogador'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(
                            builder: (context) => const TelaEscolhaJogo(),
                          ),
                          (route) => false,
                        );
                      },
                      icon: const Icon(Icons.restart_alt_rounded),
                      label: const Text('Nova Partida'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardBonus extends StatelessWidget {
  final String titulo;
  final int pontos;
  final bool conquistado;

  const _CardBonus({
    required this.titulo,
    required this.pontos,
    required this.conquistado,
  });

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: conquistado
            ? esquemaCores.secondaryContainer
            : esquemaCores.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(
            conquistado ? Icons.check_circle_rounded : Icons.cancel_outlined,
            color: conquistado
                ? esquemaCores.onSecondaryContainer
                : esquemaCores.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: tema.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  conquistado ? '+$pontos pontos' : 'Não conquistado',
                  style: tema.textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

extension _ExtensaoListTileRegiao on Card {
  static Widget itemRegiao(
      BuildContext context, dynamic regiao) {
    final tema = Theme.of(context);
    final TipoTerreno terreno = regiao.terreno;

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: terreno.corPrincipal.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                terreno.icone,
                color: terreno.corPrincipal,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    terreno.nomeExibicao,
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    '${regiao.quantidadeCelulas} terrenos × ${regiao.quantidadeCoroas} coroas',
                    style: tema.textTheme.bodySmall?.copyWith(
                      color: tema.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: regiao.pontos > 0
                    ? tema.colorScheme.primaryContainer
                    : tema.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${regiao.pontos} pts',
                style: tema.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: regiao.pontos > 0
                      ? tema.colorScheme.onPrimaryContainer
                      : tema.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
