import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../nucleo/provedores/provedor_configuracoes.dart';
import '../../nucleo/provedores/provedor_partida.dart';
import '../widgets/modal_processamento.dart';
import 'tela_resultado_pontuacao.dart';

/// Tela para captura de foto da partida (Câmera com guia visual ou Galeria).
class TelaCapturaTabuleiro extends ConsumerStatefulWidget {
  const TelaCapturaTabuleiro({super.key});

  @override
  ConsumerState<TelaCapturaTabuleiro> createState() =>
      _TelaCapturaTabuleiroState();
}

class _TelaCapturaTabuleiroState extends ConsumerState<TelaCapturaTabuleiro> {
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
      // Se a câmera nativa falhar ou rodar em emulador sem hardware,
      // a interface permitirá a seleção conveniente via galeria/arquivo.
    }
  }

  @override
  void dispose() {
    _controladorCamera?.dispose();
    super.dispose();
  }

  Future<void> _capturarDaCamera() async {
    if (_controladorCamera != null && _controladorCamera!.value.isInitialized) {
      try {
        final XFile foto = await _controladorCamera!.takePicture();
        await _processarImagemEProsseguir(foto.path);
      } catch (e) {
        _exibirSnackbarErro('Erro ao capturar foto da câmera: $e');
      }
    } else {
      _capturarDaGaleria();
    }
  }

  Future<void> _capturarDaGaleria() async {
    try {
      final XFile? imagem = await _selecionadorImagem.pickImage(
        source: ImageSource.gallery,
      );
      if (imagem != null) {
        await _processarImagemEProsseguir(imagem.path);
      }
    } catch (e) {
      _exibirSnackbarErro('Erro ao selecionar foto da galeria: $e');
    }
  }

  Future<void> _processarImagemEProsseguir(String caminhoImagem) async {
    ModalProcessamento.exibir(context, mensagem: 'Analisando seu reino...');

    final notificador = ref.read(provedorPartida.notifier);
    final sucesso = await notificador.processarFotoTabuleiro(caminhoImagem);

    if (mounted) {
      ModalProcessamento.fechar(context);

      if (sucesso) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => const TelaResultadoPontuacao(),
          ),
        );
      } else {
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;
    final estadoPartida = ref.watch(provedorPartida);
    final estadoConfig = ref.watch(provedorConfiguracoes);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Enquadrar Reino'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Área principal da Câmera / Guia de Enquadramento
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      // Viewfinder da câmera ou preview placeholder
                      if (_cameraInicializada && _controladorCamera != null)
                        CameraPreview(_controladorCamera!)
                      else
                        Container(
                          width: double.infinity,
                          color: esquemaCores.surfaceContainerHighest,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.photo_camera_rounded,
                                size: 64,
                                color: esquemaCores.primary.withValues(alpha: 0.6),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Toque abaixo para tirar foto ou carregar da galeria',
                                style: tema.textTheme.bodyMedium?.copyWith(
                                  color: esquemaCores.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),

                      // Moldura visual sutil orientando o jogador a enquadrar o tabuleiro 5x5
                      if (estadoConfig.exibirGuiaEnquadramento)
                        Container(
                          margin: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: esquemaCores.primary.withValues(alpha: 0.8),
                              width: 3,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Stack(
                            children: [
                              // Cantoneiras visuais
                              Positioned(
                                top: 8,
                                left: 8,
                                child: Icon(
                                  Icons.crop_free,
                                  color: esquemaCores.primary,
                                  size: 28,
                                ),
                              ),
                              Positioned(
                                top: 8,
                                right: 8,
                                child: Icon(
                                  Icons.crop_free,
                                  color: esquemaCores.primary,
                                  size: 28,
                                ),
                              ),
                              Positioned(
                                bottom: 8,
                                left: 8,
                                child: Icon(
                                  Icons.crop_free,
                                  color: esquemaCores.primary,
                                  size: 28,
                                ),
                              ),
                              Positioned(
                                bottom: 8,
                                right: 8,
                                child: Icon(
                                  Icons.crop_free,
                                  color: esquemaCores.primary,
                                  size: 28,
                                ),
                              ),
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.6),
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  child: const Text(
                                    'Enquadre todo o reino 5x5 sem cortar bordas',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // Painel de Regras Rápidas e Botões de Captura
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: esquemaCores.surfaceContainerLow,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Regras de Bônus da Partida',
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: esquemaCores.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: FilterChip(
                          selected: estadoPartida.usaHarmonia,
                          label: const Text('Harmonia (+5 pts)'),
                          onSelected: (val) {
                            ref
                                .read(provedorPartida.notifier)
                                .definirBonusHarmonia(val);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilterChip(
                          selected: estadoPartida.usaReinoDoMeio,
                          label: const Text('Reino do Meio (+10 pts)'),
                          onSelected: (val) {
                            ref
                                .read(provedorPartida.notifier)
                                .definirBonusReinoDoMeio(val);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _capturarDaGaleria,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Galeria'),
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
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: _capturarDaCamera,
                          icon: const Icon(Icons.camera_alt_rounded),
                          label: const Text('Fotografar Reino'),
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
