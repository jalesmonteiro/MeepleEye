import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../../dominio/entidades/auditoria_pipeline.dart';

/// Tela dedicada à auditoria técnica passo a passo de todas as etapas do pipeline de visão computacional.
class TelaDepuracaoPipeline extends StatefulWidget {
  final AuditoriaPipeline auditoria;

  const TelaDepuracaoPipeline({
    super.key,
    required this.auditoria,
  });

  @override
  State<TelaDepuracaoPipeline> createState() => _TelaDepuracaoPipelineState();
}

class _TelaDepuracaoPipelineState extends State<TelaDepuracaoPipeline>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _copiarParaAreaDeTransferencia(BuildContext context, String texto) {
    Clipboard.setData(ClipboardData(text: texto));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Logs da etapa copiados para a área de transferência!'),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _buildPainelLog(BuildContext context, String logTexto) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: esquemaCores.outlineVariant.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Logs Numéricos & Tensores',
                style: tema.textTheme.labelMedium?.copyWith(
                  color: Colors.amber,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy_rounded, color: Colors.amber, size: 18),
                tooltip: 'Copiar Logs',
                onPressed: () => _copiarParaAreaDeTransferencia(context, logTexto),
              ),
            ],
          ),
          const Divider(color: Colors.white24),
          SelectableText(
            logTexto,
            style: const TextStyle(
              color: Colors.greenAccent,
              fontFamily: 'monospace',
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPainelImagem(BuildContext context, String caminhoImagem) {
    final esquemaCores = Theme.of(context).colorScheme;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 340,
        width: double.infinity,
        color: Colors.black,
        child: InteractiveViewer(
          maxScale: 4.0,
          minScale: 1.0,
          child: caminhoImagem.isNotEmpty && File(caminhoImagem).existsSync()
              ? Image.file(
                  File(caminhoImagem),
                  fit: BoxFit.contain,
                )
              : Container(
                  color: esquemaCores.surfaceContainerHighest,
                  child: const Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.broken_image_rounded, size: 48, color: Colors.white38),
                        SizedBox(height: 8),
                        Text('Imagem intermediária não gerada', style: TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;
    final audit = widget.auditoria;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Depuração Passo a Passo'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.center_focus_strong_rounded), text: '1. Detector'),
            Tab(icon: Icon(Icons.crop_rotate_rounded), text: '2. Cantos & Homografia'),
            Tab(icon: Icon(Icons.grid_on_rounded), text: '3. Grade & Tensores'),
            Tab(icon: Icon(Icons.table_chart_rounded), text: '4. Classificador'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            // Etapa 1: Detector RF-DETR
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Etapa 1: Detector RF-DETR (Caixa e Máscara)',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: esquemaCores.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildPainelImagem(context, audit.caminhoImagemDetector),
                  const SizedBox(height: 16),
                  _buildPainelLog(context, audit.logsDetector),
                ],
              ),
            ),

            // Etapa 2: Cantos & Homografia
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Etapa 2: Cantos (Ajuste Huber) & Tabuleiro Retificado',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: esquemaCores.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            const Text('Contorno & 4 Vértices', style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            _buildPainelImagem(context, audit.caminhoImagemCantos),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          children: [
                            const Text('Imagem Retificada (Top-Down)', style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            _buildPainelImagem(context, audit.caminhoImagemRetificada),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildPainelLog(context, audit.logsGeometria),
                ],
              ),
            ),

            // Etapa 3: Grade & Tensores
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Etapa 3: Linhas de Fatiamento & Amostra de Tensores',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: esquemaCores.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            const Text('Linhas da Grade (Sobel)', style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            _buildPainelImagem(context, audit.caminhoImagemGrade),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          children: [
                            const Text('Mosaico Tensor NCHW 160x160', style: TextStyle(fontWeight: FontWeight.bold)),
                            const SizedBox(height: 6),
                            _buildPainelImagem(context, audit.caminhoAmostraCelulas),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildPainelLog(context, audit.logsFatiamento),
                ],
              ),
            ),

            // Etapa 4: Classificador em Lote
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Etapa 4: Tabela de Classificação das Células',
                    style: tema.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: esquemaCores.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildPainelLog(context, audit.logsClassificador),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
