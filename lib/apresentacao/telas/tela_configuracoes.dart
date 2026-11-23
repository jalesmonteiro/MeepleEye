import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../nucleo/provedores/provedor_configuracoes.dart';
import '../../nucleo/provedores/provedor_motor_ia.dart';
import '../../nucleo/provedores/provedor_partida.dart';
import '../widgets/modal_processamento.dart';
import 'tela_depuracao_pipeline.dart';

/// Tela 4 — Configurações do Usuário e Diagnóstico Técnico Oculto com Depuração Passo a Passo.
class TelaConfiguracoes extends ConsumerWidget {
  const TelaConfiguracoes({super.key});

  void _copiarTelemetriaSessao(BuildContext context, WidgetRef ref) {
    final notificador = ref.read(provedorMotorIa.notifier);
    final jsonString = notificador.gerarRelatorioTelemetriaSessaoJson();
    
    if (jsonString != '{}') {
      Clipboard.setData(ClipboardData(text: jsonString));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Relatório de telemetria copiado para a área de transferência!'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
    }
  }

  void _exibirBottomSheetDiagnostico(
    BuildContext context,
    Map<String, dynamic> diag,
  ) {
    final tema = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tema.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(
                    Icons.science_rounded,
                    color: tema.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Resultado da Inferência Sintética',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Status'),
                subtitle: Text(diag['resumoStatus'] as String? ?? 'Sucesso'),
                trailing: Icon(
                  diag['sucesso'] == true
                      ? Icons.check_circle_rounded
                      : Icons.error_rounded,
                  color: diag['sucesso'] == true
                      ? Colors.green
                      : Colors.red,
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Tempo de Teste no Isolate'),
                subtitle: Text('${diag['tempoTesteMs']} ms'),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Células Processadas em Lote'),
                subtitle: Text('${diag['celulasProcessadas']} células (5x5)'),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Fechar'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _iniciarDepuracaoPassoAPasso(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final ImagePicker picker = ImagePicker();
    final XFile? foto = await picker.pickImage(source: ImageSource.gallery);
    if (foto == null) return;

    if (context.mounted) {
      ModalProcessamento.exibir(context, mensagem: 'Gerando artefatos de depuração...');
    }

    final notificadorPartida = ref.read(provedorPartida.notifier);
    final auditoria = await notificadorPartida.processarFotoTabuleiroParaDepuracao(foto.path);

    if (context.mounted) {
      ModalProcessamento.fechar(context);

      if (auditoria != null) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => TelaDepuracaoPipeline(auditoria: auditoria),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Falha ao gerar auditoria técnica do pipeline.'),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;
    final config = ref.watch(provedorConfiguracoes);
    final notificadorConfig = ref.read(provedorConfiguracoes.notifier);
    final estadoIaAsync = ref.watch(provedorMotorIa);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Configurações'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Seção Preferências Gerais do Jogador
            Text(
              'Preferências do Jogador',
              style: tema.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: esquemaCores.primary,
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: config.padraoBonusHarmonia,
              onChanged: notificadorConfig.alternarBonusHarmonia,
              title: const Text('Bônus Harmonia (+5 pts) por padrão'),
              subtitle: const Text(
                'Considerar reino 5x5 completo ativado no início de cada partida',
              ),
            ),
            const Divider(),
            SwitchListTile(
              value: config.padraoBonusReinoDoMeio,
              onChanged: notificadorConfig.alternarBonusReinoDoMeio,
              title: const Text('Bônus Reino do Meio (+10 pts) por padrão'),
              subtitle: const Text(
                'Considerar castelo no centro [2][2] ativado por padrão',
              ),
            ),
            const Divider(),
            SwitchListTile(
              value: config.exibirGuiaEnquadramento,
              onChanged: notificadorConfig.alternarGuiaEnquadramento,
              title: const Text('Guia Visual de Enquadramento'),
              subtitle: const Text(
                'Exibe a moldura na câmera orientando o alinhamento do reino',
              ),
            ),
            const Divider(),
            SwitchListTile(
              value: config.usarBancadaDepuracao,
              onChanged: notificadorConfig.alternarUsarBancadaDepuracao,
              title: const Text('Modo Desenvolvedor (Bancada de Depuração)'),
              subtitle: const Text(
                'Ao selecionar o jogo, abre a bancada de testes. Se desativado, abre a captura por câmera.',
              ),
            ),
            const SizedBox(height: 24),

            // Seção Diagnóstico Técnico Recolhida / Discreta
            Theme(
              data: tema.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: Icon(
                  Icons.developer_mode_rounded,
                  color: esquemaCores.secondary,
                ),
                title: Text(
                  'Diagnóstico Técnico (Desenvolvedor)',
                  style: tema.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: esquemaCores.onSurface,
                  ),
                ),
                subtitle: const Text('Status do motor ONNX e auditoria passo a passo'),
                childrenPadding: const EdgeInsets.all(16),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  estadoIaAsync.when(
                    data: (estadoIa) {
                      final diag = estadoIa.ultimoDiagnostico;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: estadoIa.inicializado
                                  ? Colors.green.withValues(alpha: 0.1)
                                  : Colors.red.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: estadoIa.inicializado
                                    ? Colors.green
                                    : Colors.red,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  estadoIa.inicializado
                                      ? Icons.memory_rounded
                                      : Icons.warning_rounded,
                                  color: estadoIa.inicializado
                                      ? Colors.green.shade700
                                      : Colors.red,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Status: ${estadoIa.status}',
                                        style: tema.textTheme.bodyMedium
                                            ?.copyWith(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        'Tempo de Inicialização: ${estadoIa.tempoInicializacaoMs} ms',
                                        style: tema.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Botão de Ação: Depurar Foto Passo a Passo
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: () => _iniciarDepuracaoPassoAPasso(context, ref),
                              icon: const Icon(Icons.bug_report_rounded),
                              label: const Text('Depurar Foto Passo a Passo'),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                backgroundColor: esquemaCores.tertiary,
                                foregroundColor: esquemaCores.onTertiary,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          if (diag != null && diag.containsKey('confiancaDetector')) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: esquemaCores.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Métricas da Última Execução Real:',
                                    style: tema.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: esquemaCores.primary,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text('• Confiança RF-DETR: ${diag['confiancaDetector']}%'),
                                  Text('• Métodos Cantos: ${diag['metodoHomografia']} (${diag['pontosContorno']} pts contorno)'),
                                  Text('• Grade Estimada: ${diag['gradeDetectada']}'),
                                  Text('• Tempo Detector: ${diag['tempoDetectorMs']} ms'),
                                  Text('• Tempo Homografia/Geometria: ${diag['tempoGeometriaMs']} ms'),
                                  Text('• Tempo Classificador Lote: ${diag['tempoClassificadorMs']} ms'),
                                  Text('• Tempo Pipeline Total: ${diag['tempoTotalMs']} ms'),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            
                            // Módulo de Telemetria de Sessão
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Execuções registradas na sessão: ${estadoIa.historicoExecucoesSessao.length}',
                                    style: tema.textTheme.bodyMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: esquemaCores.primary,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: estadoIa.historicoExecucoesSessao.isNotEmpty 
                                      ? () => ref.read(provedorMotorIa.notifier).limparHistoricoSessao()
                                      : null,
                                  icon: const Icon(Icons.delete_outline_rounded),
                                  tooltip: 'Limpar Histórico',
                                ),
                              ],
                            ),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: estadoIa.historicoExecucoesSessao.isNotEmpty
                                    ? () => _copiarTelemetriaSessao(context, ref)
                                    : null,
                                icon: const Icon(Icons.copy_all_rounded),
                                label: const Text('Copiar Tempos da Sessão (JSON)'),
                              ),
                            ),
                            const SizedBox(height: 24),
                          ],
                          if (estadoIa.metadados != null) ...[
                            Text(
                              'Metadados Carregados:',
                              style: tema.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '• Jogo: ${estadoIa.metadados!.nomeJogo} (${estadoIa.metadados!.versaoModelo})',
                            ),
                            Text(
                              '• Entrada Detector: [1, 3, ${estadoIa.metadados!.dimensaoDetector}, ${estadoIa.metadados!.dimensaoDetector}]',
                            ),
                            Text(
                              '• Entrada Classificador: [lote, 3, ${estadoIa.metadados!.dimensaoClassificador}, ${estadoIa.metadados!.dimensaoClassificador}]',
                            ),
                            Text(
                              '• Classes Terreno (${estadoIa.metadados!.classesTerreno.length}): ${estadoIa.metadados!.classesTerreno.join(", ")}',
                            ),
                            Text(
                              '• Classes Coroas: ${estadoIa.metadados!.classesCoroas.join(", ")}',
                            ),
                            const SizedBox(height: 20),
                          ],
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await ref
                                    .read(provedorMotorIa.notifier)
                                    .executarTesteSintetico();
                                final novoEstado =
                                    ref.read(provedorMotorIa).value;
                                if (novoEstado?.ultimoDiagnostico != null &&
                                    context.mounted) {
                                  _exibirBottomSheetDiagnostico(
                                    context,
                                    novoEstado!.ultimoDiagnostico!,
                                  );
                                }
                              },
                              icon: const Icon(Icons.play_arrow_rounded),
                              label: const Text(
                                'Executar teste sintético de inferência',
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                    loading: () => const Center(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: CircularProgressIndicator(),
                      ),
                    ),
                    error: (err, stack) => Text('Erro no motor: $err'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
