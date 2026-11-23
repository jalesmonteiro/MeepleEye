import 'dart:io';
import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/resultado_pontuacao.dart';
import '../../dominio/entidades/tipo_terreno.dart';
import '../../nucleo/provedores/provedor_partida.dart';
import '../widgets/grade_auditoria_tabuleiro.dart';
import '../widgets/modal_processamento.dart';

class TelaPontuacaoKingdomino extends ConsumerStatefulWidget {
  const TelaPontuacaoKingdomino({super.key});

  @override
  ConsumerState<TelaPontuacaoKingdomino> createState() =>
      _TelaPontuacaoKingdominoState();
}

class _TelaPontuacaoKingdominoState
    extends ConsumerState<TelaPontuacaoKingdomino> {
  CameraController? _controladorCamera;
  bool _cameraInicializada = false;
  final ImagePicker _selecionadorImagem = ImagePicker();

  @override
  void initState() {
    super.initState();
    _inicializarCamera();
  }

  Future<void> _inicializarCamera() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isNotEmpty) {
        _controladorCamera = CameraController(
          cameras.first,
          ResolutionPreset.high,
          enableAudio: false,
        );
        await _controladorCamera!.initialize();
        if (mounted) {
          setState(() {
            _cameraInicializada = true;
          });
        }
      }
    } catch (_) {
      // Ignora erro, usa fallback
    }
  }

  @override
  void dispose() {
    _controladorCamera?.dispose();
    super.dispose();
  }

  Future<void> _capturarDaCamera() async {
    final resultado = ref.read(provedorPartida).ultimoResultado;
    if (resultado != null) {
      ref.read(provedorPartida.notifier).limparResultado();
      return;
    }

    if (_controladorCamera != null && _controladorCamera!.value.isInitialized) {
      try {
        final XFile foto = await _controladorCamera!.takePicture();
        await _processarImagem(foto.path);
      } catch (e) {
        _exibirSnackbarErro('Erro ao capturar foto: $e');
      }
    } else {
      try {
        final XFile? imagem = await _selecionadorImagem.pickImage(
          source: ImageSource.gallery,
        );
        if (imagem != null) {
          await _processarImagem(imagem.path);
        }
      } catch (e) {
        _exibirSnackbarErro('Erro ao selecionar foto: $e');
      }
    }
  }

  Future<void> _processarImagem(String caminhoImagem) async {
    ModalProcessamento.exibir(context, mensagem: 'Analisando seu reino...');

    final notificador = ref.read(provedorPartida.notifier);
    final sucesso = await notificador.processarFotoTabuleiro(caminhoImagem);

    if (mounted) {
      ModalProcessamento.fechar(context);

      if (!sucesso) {
        final erro = ref.read(provedorPartida).erro;
        _exibirSnackbarErro(erro ?? 'Falha ao processar tabuleiro.');
      }
    }
  }

  void _exibirSnackbarErro(String mensagem) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensagem),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _exibirBottomSheetEdicaoCelula(CelulaTabuleiro celula) {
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
                          color: selecionado
                              ? Colors.white
                              : esquemaCores.onSurface,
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
  Widget build(BuildContext context) {
    final estadoPartida = ref.watch(provedorPartida);
    final resultado = estadoPartida.ultimoResultado;
    final bool processado = resultado != null;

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
              // Header Image
              Image.asset(
                'assets/ui/header.webp',
                width: double.infinity,
                fit: BoxFit.fitWidth,
              ),

              // Scroll Banner
              _buildBanner(processado),

              // Square Camera / Board View
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          border: Border.all(
                            color: const Color(0xFF5D4037),
                            width: 4,
                          ),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: processado
                              ? _buildBoardView(resultado)
                              : _buildCameraView(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Checkboxes and Shield
              Padding(
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Checkboxes
                    Expanded(
                      flex: 3,
                      child: Column(
                        children: [
                          _buildCheckbox(
                            titulo: 'Bônus Reino Completo\n(+5 pts)',
                            ativo: estadoPartida.usaHarmonia,
                            onTap: () => ref
                                .read(provedorPartida.notifier)
                                .definirBonusHarmonia(
                              !estadoPartida.usaHarmonia,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _buildCheckbox(
                            titulo: 'Bônus Castelo Central\n(+10 pts)',
                            ativo: estadoPartida.usaReinoDoMeio,
                            onTap: () => ref
                                .read(provedorPartida.notifier)
                                .definirBonusReinoDoMeio(
                              !estadoPartida.usaReinoDoMeio,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Shield
                    Expanded(
                      flex: 2,
                      child: _buildShield(resultado?.pontuacaoTotal ?? 0),
                    ),
                  ],
                ),
              ),

              // Bottom Actions
              Padding(
                padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    // Help button
                    _BotaoImagem(
                      imageInativo: 'assets/btn/btn_help_inactive.webp',
                      imageAtivo: 'assets/btn/btn_help_active.webp',
                      width: 50,
                      onTap: () {
                        // TODO: show help
                      },
                    ),

                    // Camera action / "TIRAR OUTRA FOTO"
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _BotaoImagem(
                            imageInativo: 'assets/btn/btn_photo_inactive.webp',
                            imageAtivo: 'assets/btn/btn_photo_active.webp',
                            width: 80,
                            onTap: _capturarDaCamera,
                          ),
                          if (processado) ...[
                            const SizedBox(height: 4),
                            _buildWoodenButton(
                              texto: 'TIRAR OUTRA FOTO',
                              onTap: () => ref
                                  .read(provedorPartida.notifier)
                                  .limparResultado(),
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Voltar
                    _buildWoodenButton(
                      texto: 'VOLTAR',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBanner(bool processado) {
    if (processado) {
      return Image.asset(
        'assets/ui/mensagem_tabuleiro_processado.webp',
        width: double.infinity,
        fit: BoxFit.fitWidth,
      );
    } else {
      return Image.asset(
        'assets/ui/mensagem_enquadramento.webp',
        width: double.infinity,
        fit: BoxFit.fitWidth,
      );
    }
  }

  Widget _buildCameraView() {
    if (_cameraInicializada && _controladorCamera != null) {
      double aspectRatio = _controladorCamera!.value.aspectRatio;
      if (aspectRatio > 1.0) {
        aspectRatio = 1.0 / aspectRatio;
      }

      return ClipRect(
        child: SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: 100,
              height: 100 / aspectRatio,
              child: CameraPreview(_controladorCamera!),
            ),
          ),
        ),
      );
    } else {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.amber),
        ),
      );
    }
  }

  Widget _buildBoardView(ResultadoPontuacao resultado) {
    return InteractiveViewer(
      maxScale: 4.0,
      minScale: 1.0,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (resultado.caminhoImagemLocal != null &&
              File(resultado.caminhoImagemLocal!).existsSync())
            Image.file(
              File(resultado.caminhoImagemLocal!),
              fit: BoxFit.fill,
            )
          else
            Container(color: Colors.black),
          GradeAuditoriaTabuleiro(
            grade5x5: resultado.grade5x5,
            regioes: resultado.regioes,
            aoTocarCelula: (l, c) {
              final celula = resultado.grade5x5[l][c];
              _exibirBottomSheetEdicaoCelula(celula);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCheckbox({
    required String titulo,
    required bool ativo,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          image: const DecorationImage(
            image: AssetImage('assets/ui/list_item_default_bg.webp'),
            fit: BoxFit.fill,
          ),
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              offset: Offset(0, 2),
              blurRadius: 2,
            ),
          ],
        ),
        child: Row(
          children: [
            Image.asset(
              ativo
                  ? 'assets/btn/btn_checked_inactive.webp'
                  : 'assets/btn/btn_unchecked_inactive.webp',
              width: 32,
              height: 32,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                titulo,
                style: const TextStyle(
                  color: Color(0xFFFFF0D4),
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShield(int pontos) {
    return Container(
      width: 140,
      height: 160,
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/ui/brasao_total.webp'),
          fit: BoxFit.contain,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 16),
          const Text(
            'TOTAL:',
            style: TextStyle(
              fontFamily: 'LilitaOne',
              fontSize: 16,
              color: Color(0xFF4A2B18),
            ),
          ),
          Text(
            '$pontos',
            style: const TextStyle(
              fontFamily: 'LilitaOne',
              fontSize: 48,
              color: Color(0xFF4A2B18),
              height: 1.0,
            ),
          ),
          const Text(
            'PONTOS',
            style: TextStyle(
              fontFamily: 'LilitaOne',
              fontSize: 14,
              color: Color(0xFF4A2B18),
            ),
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildWoodenButton({
    required String texto,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          image: const DecorationImage(
            image: AssetImage('assets/ui/list_item_default_bg.webp'),
            fit: BoxFit.fill,
          ),
          borderRadius: BorderRadius.circular(8),
          boxShadow: const [
            BoxShadow(
              color: Colors.black54,
              offset: Offset(0, 2),
              blurRadius: 2,
            ),
          ],
        ),
        child: Text(
          texto,
          style: const TextStyle(
            fontFamily: 'LilitaOne',
            color: Color(0xFFFFF0D4),
            fontSize: 14,
          ),
        ),
      ),
    );
  }
}

class _BotaoImagem extends StatefulWidget {
  final String imageInativo;
  final String imageAtivo;
  final double width;
  final VoidCallback onTap;

  const _BotaoImagem({
    required this.imageInativo,
    required this.imageAtivo,
    required this.width,
    required this.onTap,
  });

  @override
  State<_BotaoImagem> createState() => _BotaoImagemState();
}

class _BotaoImagemState extends State<_BotaoImagem> {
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
        _pressionado ? widget.imageAtivo : widget.imageInativo,
        width: widget.width,
        fit: BoxFit.contain,
      ),
    );
  }
}