import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../../dominio/entidades/auditoria_pipeline.dart';
import '../../dominio/entidades/celula_tabuleiro.dart';
import '../../dominio/entidades/tipo_terreno.dart';
import '../../nucleo/isolates/mensagens_isolate.dart';
import '../../nucleo/provedores/provedor_partida.dart';
import '../widgets/grade_auditoria_tabuleiro.dart';

enum StatusEtapa {
  aguardando,
  emAndamento,
  concluido,
  erro,
}

/// Tela de Bancada de Depuração Passo a Passo exibindo a linha do tempo das 4 etapas
/// em uma única página rolável com imagens intermediárias, logs e placar final com regiões.
class TelaBancadaDepuracao extends ConsumerStatefulWidget {
  const TelaBancadaDepuracao({super.key});

  @override
  ConsumerState<TelaBancadaDepuracao> createState() => _TelaBancadaDepuracaoState();
}

class _TelaBancadaDepuracaoState extends ConsumerState<TelaBancadaDepuracao> {
  final ImagePicker _picker = ImagePicker();

  String? _caminhoImagemSelecionada;
  bool _executandoPipeline = false;

  StatusEtapa _statusEtapa1 = StatusEtapa.aguardando;
  StatusEtapa _statusEtapa2 = StatusEtapa.aguardando;
  StatusEtapa _statusEtapa3 = StatusEtapa.aguardando;
  StatusEtapa _statusEtapa4 = StatusEtapa.aguardando;

  String? _erroEtapa1;
  String? _erroEtapa2;
  String? _erroEtapa3;
  String? _erroEtapa4;

  String? _caminhoImagemDetector;
  String? _logsDetector;
  String? _jsonDiagnosticoEtapa1;

  String? _caminhoImagemCantos;
  String? _caminhoImagemRetificada;
  String? _logsGeometria;
  String? _jsonDiagnosticoEtapa2;

  String? _caminhoImagemGrade;
  String? _caminhoAmostraCelulas;
  String? _caminhoCamada0;
  String? _caminhoCamada1;
  String? _caminhoCamada2;
  String? _logsFatiamento;
  String? _jsonDiagnosticoEtapa3;

  String? _logsClassificador;
  String? _jsonDiagnosticoEtapa4;

  AuditoriaPipeline? _auditoria;

  Future<void> _selecionarImagem(ImageSource origem) async {
    try {
      final XFile? foto = await _picker.pickImage(source: origem);
      if (foto != null) {
        setState(() {
          _caminhoImagemSelecionada = foto.path;
          _resetarEstados();
        });
        _executarBancadaDepuracao(foto.path);
      }
    } catch (e) {
      _exibirSnackbar('Erro ao obter imagem: $e');
    }
  }

  void _resetarEstados() {
    _statusEtapa1 = StatusEtapa.aguardando;
    _statusEtapa2 = StatusEtapa.aguardando;
    _statusEtapa3 = StatusEtapa.aguardando;
    _statusEtapa4 = StatusEtapa.aguardando;
    _erroEtapa1 = null;
    _erroEtapa2 = null;
    _erroEtapa3 = null;
    _erroEtapa4 = null;
    _caminhoImagemDetector = null;
    _logsDetector = null;
    _jsonDiagnosticoEtapa1 = null;
    _caminhoImagemCantos = null;
    _caminhoImagemRetificada = null;
    _logsGeometria = null;
    _jsonDiagnosticoEtapa2 = null;
    _caminhoImagemGrade = null;
    _caminhoAmostraCelulas = null;
    _caminhoCamada0 = null;
    _caminhoCamada1 = null;
    _caminhoCamada2 = null;
    _logsFatiamento = null;
    _jsonDiagnosticoEtapa3 = null;
    _logsClassificador = null;
    _jsonDiagnosticoEtapa4 = null;
    _auditoria = null;
  }

  void _tratarProgressoEtapa(RespostaProgressoEtapa progresso) {
    if (progresso.etapa == 1) {
      if (progresso.concluida) {
        _statusEtapa1 = StatusEtapa.concluido;
        if (progresso.caminhosImagens.isNotEmpty) {
          _caminhoImagemDetector = progresso.caminhosImagens[0];
        }
        _logsDetector = progresso.logsTexto;
        if (progresso.jsonDiagnosticoEtapa1 != null && progresso.jsonDiagnosticoEtapa1!.isNotEmpty) {
          _jsonDiagnosticoEtapa1 = progresso.jsonDiagnosticoEtapa1;
        }
      } else {
        _statusEtapa1 = StatusEtapa.emAndamento;
        if (progresso.erro != null) {
          _statusEtapa1 = StatusEtapa.erro;
          _erroEtapa1 = progresso.erro;
        }
      }
    } else if (progresso.etapa == 2) {
      if (progresso.concluida) {
        _statusEtapa2 = StatusEtapa.concluido;
        if (progresso.caminhosImagens.isNotEmpty) {
          _caminhoImagemCantos = progresso.caminhosImagens[0];
        }
        if (progresso.caminhosImagens.length > 1) {
          _caminhoImagemRetificada = progresso.caminhosImagens[1];
        }
        _logsGeometria = progresso.logsTexto;
        if (progresso.jsonDiagnosticoEtapa2 != null && progresso.jsonDiagnosticoEtapa2!.isNotEmpty) {
          _jsonDiagnosticoEtapa2 = progresso.jsonDiagnosticoEtapa2;
        }
      } else {
        _statusEtapa2 = StatusEtapa.emAndamento;
        if (progresso.erro != null) {
          _statusEtapa2 = StatusEtapa.erro;
          _erroEtapa2 = progresso.erro;
        }
      }
    } else if (progresso.etapa == 3) {
      if (progresso.concluida) {
        _statusEtapa3 = StatusEtapa.concluido;
        if (progresso.caminhosImagens.isNotEmpty) {
          _caminhoImagemGrade = progresso.caminhosImagens[0];
        }
        if (progresso.caminhosImagens.length > 1) {
          _caminhoAmostraCelulas = progresso.caminhosImagens[1];
        }
        if (progresso.caminhosImagens.length > 2) {
          _caminhoCamada0 = progresso.caminhosImagens[2];
        }
        if (progresso.caminhosImagens.length > 3) {
          _caminhoCamada1 = progresso.caminhosImagens[3];
        }
        if (progresso.caminhosImagens.length > 4) {
          _caminhoCamada2 = progresso.caminhosImagens[4];
        }
        _logsFatiamento = progresso.logsTexto;
        if (progresso.jsonDiagnosticoEtapa3 != null && progresso.jsonDiagnosticoEtapa3!.isNotEmpty) {
          _jsonDiagnosticoEtapa3 = progresso.jsonDiagnosticoEtapa3;
        }
      } else {
        _statusEtapa3 = StatusEtapa.emAndamento;
        if (progresso.erro != null) {
          _statusEtapa3 = StatusEtapa.erro;
          _erroEtapa3 = progresso.erro;
        }
      }
    } else if (progresso.etapa == 4) {
      if (progresso.concluida) {
        _statusEtapa4 = StatusEtapa.concluido;
        _logsClassificador = progresso.logsTexto;
        if (progresso.jsonDiagnosticoEtapa4 != null && progresso.jsonDiagnosticoEtapa4!.isNotEmpty) {
          _jsonDiagnosticoEtapa4 = progresso.jsonDiagnosticoEtapa4;
        }
      } else {
        _statusEtapa4 = StatusEtapa.emAndamento;
        if (progresso.erro != null) {
          _statusEtapa4 = StatusEtapa.erro;
          _erroEtapa4 = progresso.erro;
        }
      }
    }
  }

  Future<void> _executarBancadaDepuracao(String caminhoFoto) async {
    setState(() {
      _executandoPipeline = true;
      _statusEtapa1 = StatusEtapa.emAndamento;
    });

    final notificadorPartida = ref.read(provedorPartida.notifier);

    final auditoria = await notificadorPartida.processarFotoTabuleiroParaDepuracao(
      caminhoFoto,
      aoAtualizarProgresso: (progresso) {
        setState(() {
          _tratarProgressoEtapa(progresso);
        });
      },
    );
    final estadoPartida = ref.read(provedorPartida);

    if (auditoria != null) {
      setState(() {
        _auditoria = auditoria;
        _statusEtapa1 = StatusEtapa.concluido;
        _statusEtapa2 = StatusEtapa.concluido;
        _statusEtapa3 = StatusEtapa.concluido;
        _statusEtapa4 = StatusEtapa.concluido;
        _executandoPipeline = false;
      });
    } else {
      final String erroMsg = estadoPartida.erro ?? 'Falha ao processar etapas do pipeline.';
      setState(() {
        if (_statusEtapa1 == StatusEtapa.emAndamento) {
          _statusEtapa1 = StatusEtapa.erro;
          _erroEtapa1 = erroMsg;
        }
        if (_statusEtapa2 == StatusEtapa.emAndamento) {
          _statusEtapa2 = StatusEtapa.erro;
          _erroEtapa2 = erroMsg;
        }
        if (_statusEtapa3 == StatusEtapa.emAndamento) {
          _statusEtapa3 = StatusEtapa.erro;
          _erroEtapa3 = erroMsg;
        }
        if (_statusEtapa4 == StatusEtapa.emAndamento) {
          _statusEtapa4 = StatusEtapa.erro;
          _erroEtapa4 = erroMsg;
        }
        _executandoPipeline = false;
      });
    }
  }

  void _exibirSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  void _copiarJsonEtapa1(String jsonTexto) {
    Clipboard.setData(ClipboardData(text: jsonTexto));
    _exibirSnackbar('JSON da Etapa 1 copiado para a área de transferência!');
  }

  Future<Directory> _obterDiretorioAcessivel() async {
    if (Platform.isAndroid) {
      final downloadDir = Directory('/storage/emulated/0/Download');
      if (downloadDir.existsSync()) {
        return downloadDir;
      }
      final docDir = Directory('/storage/emulated/0/Documents');
      if (docDir.existsSync()) {
        return docDir;
      }
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        return extDir;
      }
    }
    Directory? dir = await getDownloadsDirectory();
    dir ??= await getApplicationDocumentsDirectory();
    return dir;
  }

  Future<void> _salvarArquivoJson(String jsonTexto, String nomeArquivo, int etapa) async {
    try {
      final dir = await _obterDiretorioAcessivel();
      final String caminhoArquivo = '${dir.path}/$nomeArquivo';
      final File file = File(caminhoArquivo);
      await file.writeAsString(jsonTexto);

      _exibirSnackbar('JSON da Etapa $etapa salvo com sucesso em:\n$caminhoArquivo');
    } catch (e) {
      _exibirSnackbar('Erro ao salvar JSON da Etapa $etapa: $e');
    }
  }

  Future<void> _salvarJsonEtapa1(String jsonTexto) => _salvarArquivoJson(jsonTexto, 'diagnostico_etapa1_mobile.json', 1);

  void _copiarJsonEtapa2(String jsonTexto) {
    Clipboard.setData(ClipboardData(text: jsonTexto));
    _exibirSnackbar('JSON da Etapa 2 copiado para a área de transferência!');
  }

  Future<void> _salvarJsonEtapa2(String jsonTexto) => _salvarArquivoJson(jsonTexto, 'diagnostico_etapa2_mobile.json', 2);

  void _copiarJsonEtapa3(String jsonTexto) {
    Clipboard.setData(ClipboardData(text: jsonTexto));
    _exibirSnackbar('JSON da Etapa 3 copiado para a área de transferência!');
  }

  Future<void> _salvarJsonEtapa3(String jsonTexto) => _salvarArquivoJson(jsonTexto, 'diagnostico_etapa3_mobile.json', 3);

  void _copiarJsonEtapa4(String jsonTexto) {
    Clipboard.setData(ClipboardData(text: jsonTexto));
    _exibirSnackbar('JSON da Etapa 4 copiado para a área de transferência!');
  }

  Future<void> _salvarJsonEtapa4(String jsonTexto) => _salvarArquivoJson(jsonTexto, 'diagnostico_etapa4_mobile.json', 4);

  void _copiarTexto(String texto) {
    Clipboard.setData(ClipboardData(text: texto));
    _exibirSnackbar('Logs copiados para a área de transferência!');
  }

  Future<void> _salvarLogCompleto() async {
    final sb = StringBuffer();
    sb.writeln('=== LOG COMPLETO DE AUDITORIA PIPELINE ===');
    sb.writeln('Data: ${DateTime.now().toIso8601String()}');
    sb.writeln();
    
    final l1 = _logsDetector ?? _auditoria?.logsDetector;
    if (l1 != null && l1.isNotEmpty) {
      sb.writeln('--- ETAPA 1: DETECTOR ---');
      sb.writeln(l1);
      sb.writeln();
    }
    
    final l2 = _logsGeometria ?? _auditoria?.logsGeometria;
    if (l2 != null && l2.isNotEmpty) {
      sb.writeln('--- ETAPA 2: CANTOS E HOMOGRAFIA ---');
      sb.writeln(l2);
      sb.writeln();
    }
    
    final l3 = _logsFatiamento ?? _auditoria?.logsFatiamento;
    if (l3 != null && l3.isNotEmpty) {
      sb.writeln('--- ETAPA 3: GRADE E RECORTES ---');
      sb.writeln(l3);
      sb.writeln();
    }
    
    final l4 = _logsClassificador ?? _auditoria?.logsClassificador;
    if (l4 != null && l4.isNotEmpty) {
      sb.writeln('--- ETAPA 4: CLASSIFICADOR E PLACAR FINAL ---');
      sb.writeln(l4);
      sb.writeln();
    }

    if (sb.length < 150) {
      _exibirSnackbar('Não há logs para salvar ainda.');
      return;
    }

    try {
      final dir = await _obterDiretorioAcessivel();
      final int ts = DateTime.now().millisecondsSinceEpoch;
      final String caminhoArquivo = '${dir.path}/log_completo_pipeline_$ts.txt';
      final File file = File(caminhoArquivo);
      await file.writeAsString(sb.toString());

      _exibirSnackbar('Log completo salvo com sucesso em:\n$caminhoArquivo');
    } catch (e) {
      _exibirSnackbar('Erro ao salvar Log completo: $e');
    }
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

                  // Seleção de Terreno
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
                          color: selecionado ? Colors.white : terreno.corPrincipal,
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

                  // Seleção de Coroas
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
                                  color: selecionado ? Colors.white : esquemaCores.onSurface,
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

  Widget _buildBadgeStatus(StatusEtapa status, {String? erro}) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;

    switch (status) {
      case StatusEtapa.aguardando:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: esquemaCores.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            'Aguardando',
            style: tema.textTheme.labelSmall?.copyWith(
              color: esquemaCores.onSurfaceVariant,
            ),
          ),
        );
      case StatusEtapa.emAndamento:
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: esquemaCores.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Em andamento...',
                style: tema.textTheme.labelSmall?.copyWith(
                  color: esquemaCores.onPrimaryContainer,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        );
      case StatusEtapa.concluido:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.green.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.green, size: 14),
              SizedBox(width: 4),
              Text(
                'Concluído',
                style: TextStyle(
                  color: Colors.green,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      case StatusEtapa.erro:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_rounded, color: Colors.red, size: 14),
              SizedBox(width: 4),
              Text(
                'Erro',
                style: TextStyle(
                  color: Colors.red,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _buildCardEtapa({
    required String numero,
    required String titulo,
    required String descricao,
    required StatusEtapa status,
    String? erro,
    List<Widget> conteudo = const [],
    String? logsTexto,
  }) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;

    return Card(
      margin: const EdgeInsets.only(bottom: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: status == StatusEtapa.concluido
              ? Colors.green.withValues(alpha: 0.5)
              : (status == StatusEtapa.erro
                  ? Colors.red.withValues(alpha: 0.5)
                  : esquemaCores.outlineVariant.withValues(alpha: 0.4)),
          width: 1.5,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: esquemaCores.primaryContainer,
                  child: Text(
                    numero,
                    style: TextStyle(
                      color: esquemaCores.onPrimaryContainer,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        titulo,
                        style: tema.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        descricao,
                        style: tema.textTheme.bodySmall?.copyWith(
                          color: esquemaCores.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildBadgeStatus(status, erro: erro),
              ],
            ),
            if (erro != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade300),
                ),
                child: Text(
                  'Falha: $erro',
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              ),
            ],
            if (conteudo.isNotEmpty && status == StatusEtapa.concluido) ...[
              const SizedBox(height: 16),
              ...conteudo,
            ],
            if (logsTexto != null && logsTexto.isNotEmpty && status == StatusEtapa.concluido) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.9),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Logs Numéricos & Tensores',
                          style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 11),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, color: Colors.amber, size: 16),
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _copiarTexto(logsTexto),
                        ),
                      ],
                    ),
                    const Divider(color: Colors.white24, height: 8),
                    SelectableText(
                      logsTexto,
                      style: const TextStyle(
                        color: Colors.greenAccent,
                        fontFamily: 'monospace',
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBoxImagem(String caminhoImg) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        height: 260,
        width: double.infinity,
        color: Colors.black,
        child: InteractiveViewer(
          maxScale: 4.0,
          minScale: 1.0,
          child: caminhoImg.isNotEmpty && File(caminhoImg).existsSync()
              ? Image.file(
                  File(caminhoImg),
                  fit: BoxFit.contain,
                )
              : const Center(
                  child: Text('Imagem não disponível', style: TextStyle(color: Colors.white70)),
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;
    final estadoPartida = ref.watch(provedorPartida);
    final audit = _auditoria;
    final resFinal = estadoPartida.ultimoResultado;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bancada de Depuração Pipeline'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Painel do Topo: Seleção da Foto e Toggles de Bônus
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: esquemaCores.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    Text(
                      'Bancada de Auditoria Passo a Passo',
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Selecione uma foto para acionar o pipeline real e visualizar cada etapa.',
                      style: tema.textTheme.bodySmall?.copyWith(
                        color: esquemaCores.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _executandoPipeline ? null : () => _selecionarImagem(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined),
                            label: const Text('Galeria'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _executandoPipeline ? null : () => _selecionarImagem(ImageSource.camera),
                            icon: const Icon(Icons.camera_alt_rounded),
                            label: const Text('Câmera'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Toggles de Regras Rápidas de Bônus
                    Row(
                      children: [
                        Expanded(
                          child: FilterChip(
                            selected: estadoPartida.usaHarmonia,
                            label: const Text('Harmonia (+5)'),
                            onSelected: (val) {
                              ref.read(provedorPartida.notifier).definirBonusHarmonia(val);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilterChip(
                            selected: estadoPartida.usaReinoDoMeio,
                            label: const Text('Reino do Meio (+10)'),
                            onSelected: (val) {
                              ref.read(provedorPartida.notifier).definirBonusReinoDoMeio(val);
                            },
                          ),
                        ),
                      ],
                    ),
                    if (_caminhoImagemSelecionada != null) ...[
                      const SizedBox(height: 14),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          height: 140,
                          width: double.infinity,
                          color: Colors.black,
                          child: Image.file(
                            File(_caminhoImagemSelecionada!),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 24),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Linha do Tempo das 4 Etapas',
                      style: tema.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: esquemaCores.primary,
                      ),
                    ),
                  ),
                  if (_auditoria != null || _statusEtapa1 == StatusEtapa.concluido)
                    OutlinedButton.icon(
                      onPressed: _salvarLogCompleto,
                      icon: const Icon(Icons.download_rounded, size: 16),
                      label: const Text('Baixar Log Completo', style: TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Etapa 1: Detector RF-DETR-Seg
              _buildCardEtapa(
                numero: '1',
                titulo: 'Detector RF-DETR-Seg (564x564 INT8)',
                descricao: 'Detecção de caixa delimitadora e máscara do reino principal',
                status: _statusEtapa1,
                erro: _erroEtapa1,
                conteudo: (_caminhoImagemDetector ?? audit?.caminhoImagemDetector) != null
                    ? [
                        _buildBoxImagem((_caminhoImagemDetector ?? audit!.caminhoImagemDetector)),
                        if ((_jsonDiagnosticoEtapa1 ?? audit?.jsonDiagnosticoEtapa1)?.isNotEmpty == true) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _copiarJsonEtapa1(
                                    (_jsonDiagnosticoEtapa1 ?? audit!.jsonDiagnosticoEtapa1),
                                  ),
                                  icon: const Icon(Icons.copy_rounded, size: 16),
                                  label: const Text('Copiar JSON Etapa 1', style: TextStyle(fontSize: 12)),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _salvarJsonEtapa1(
                                    (_jsonDiagnosticoEtapa1 ?? audit!.jsonDiagnosticoEtapa1),
                                  ),
                                  icon: const Icon(Icons.download_rounded, size: 16),
                                  label: const Text('Salvar JSON Etapa 1', style: TextStyle(fontSize: 12)),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ]
                    : const [],
                logsTexto: _logsDetector ?? audit?.logsDetector,
              ),

              // Etapa 2: Cantos & Homografia
              _buildCardEtapa(
                numero: '2',
                titulo: 'Cantos (Ajuste Huber) & Homografia',
                descricao: 'Ajuste geométrico dos 4 lados e retificação top-down 800x800',
                status: _statusEtapa2,
                erro: _erroEtapa2,
                conteudo: (_caminhoImagemCantos ?? audit?.caminhoImagemCantos) != null
                    ? [
                        const Text('Contorno e 4 Vértices (SE, SD, ID, IE):', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        _buildBoxImagem((_caminhoImagemCantos ?? audit!.caminhoImagemCantos)),
                        if ((_caminhoImagemRetificada ?? audit?.caminhoImagemRetificada) != null) ...[
                          const SizedBox(height: 12),
                          const Text('Imagem Retificada (Top-Down):', style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          _buildBoxImagem((_caminhoImagemRetificada ?? audit!.caminhoImagemRetificada)),
                        ],
                        if ((_jsonDiagnosticoEtapa2 ?? audit?.jsonDiagnosticoEtapa2)?.isNotEmpty == true) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _copiarJsonEtapa2(
                                    (_jsonDiagnosticoEtapa2 ?? audit!.jsonDiagnosticoEtapa2),
                                  ),
                                  icon: const Icon(Icons.copy_rounded, size: 16),
                                  label: const Text('Copiar JSON Etapa 2', style: TextStyle(fontSize: 12)),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _salvarJsonEtapa2(
                                    (_jsonDiagnosticoEtapa2 ?? audit!.jsonDiagnosticoEtapa2),
                                  ),
                                  icon: const Icon(Icons.download_rounded, size: 16),
                                  label: const Text('Salvar JSON Etapa 2', style: TextStyle(fontSize: 12)),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ]
                    : const [],
                logsTexto: _logsGeometria ?? audit?.logsGeometria,
              ),

              // Etapa 3: Grade & Recortes
              _buildCardEtapa(
                numero: '3',
                titulo: 'Estimativa de Grade & Recortes NCHW',
                descricao: 'Gradiente Sobel e montagem do tensor de lote 160x160 em 3 camadas RGB',
                status: _statusEtapa3,
                erro: _erroEtapa3,
                conteudo: (_caminhoImagemGrade ?? audit?.caminhoImagemGrade) != null
                    ? [
                        const Text('Linhas da Grade Identificadas pelos Vincos:', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 6),
                        _buildBoxImagem((_caminhoImagemGrade ?? audit!.caminhoImagemGrade)),
                        if ((_caminhoAmostraCelulas ?? audit?.caminhoAmostraCelulas) != null) ...[
                          const SizedBox(height: 14),
                          const Text('Mosaico Tensor NCHW 160x160 (Reconstruído RGB):', style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 6),
                          _buildBoxImagem((_caminhoAmostraCelulas ?? audit!.caminhoAmostraCelulas)),
                        ],
                        if ((_caminhoCamada0 ?? audit?.caminhoCamada0) != null) ...[
                          const SizedBox(height: 16),
                          const Text('Inspeção das 3 Camadas Individuais do Tensor:', style: TextStyle(fontWeight: FontWeight.bold)),
                          const SizedBox(height: 10),

                          // Camada 0: Canal R (Vermelho)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: esquemaCores.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Camada 0 — Canal R (Vermelho)', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                                const Text('Regra: Clara (branca) no Deserto/Campo (amarelo); escura (preta) no Oceano/Lago (azul).', style: TextStyle(fontSize: 11)),
                                const SizedBox(height: 8),
                                _buildBoxImagem((_caminhoCamada0 ?? audit!.caminhoCamada0)),
                              ],
                            ),
                          ),
                        ],
                        if ((_caminhoCamada1 ?? audit?.caminhoCamada1) != null) ...[
                          const SizedBox(height: 12),
                          // Camada 1: Canal G (Verde)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: esquemaCores.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Camada 1 — Canal G (Verde)', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                                const Text('Regra: Clara no Deserto/Campo e Pasto (verde claro); média/escura na Floresta escura.', style: TextStyle(fontSize: 11)),
                                const SizedBox(height: 8),
                                _buildBoxImagem((_caminhoCamada1 ?? audit!.caminhoCamada1)),
                              ],
                            ),
                          ),
                        ],
                        if ((_caminhoCamada2 ?? audit?.caminhoCamada2) != null) ...[
                          const SizedBox(height: 12),
                          // Camada 2: Canal B (Azul)
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: esquemaCores.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Camada 2 — Canal B (Azul)', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blueAccent)),
                                const Text('Regra: Clara (branca) no Oceano/Lago (azul); escura (preta) no Deserto/Campo (amarelo).', style: TextStyle(fontSize: 11)),
                                const SizedBox(height: 8),
                                _buildBoxImagem((_caminhoCamada2 ?? audit!.caminhoCamada2)),
                              ],
                            ),
                          ),
                        ],
                        if ((_jsonDiagnosticoEtapa3 ?? audit?.jsonDiagnosticoEtapa3)?.isNotEmpty == true) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _copiarJsonEtapa3(
                                    (_jsonDiagnosticoEtapa3 ?? audit!.jsonDiagnosticoEtapa3),
                                  ),
                                  icon: const Icon(Icons.copy_rounded, size: 16),
                                  label: const Text('Copiar JSON Etapa 3', style: TextStyle(fontSize: 12)),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _salvarJsonEtapa3(
                                    (_jsonDiagnosticoEtapa3 ?? audit!.jsonDiagnosticoEtapa3),
                                  ),
                                  icon: const Icon(Icons.download_rounded, size: 16),
                                  label: const Text('Salvar JSON Etapa 3', style: TextStyle(fontSize: 12)),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ]
                    : const [],
                logsTexto: _logsFatiamento ?? audit?.logsFatiamento,
              ),

              // Etapa 4: Classificador Multi-Tarefa & Placar Final
              _buildCardEtapa(
                numero: '4',
                titulo: 'Classificação Multi-Tarefa & Placar Final',
                descricao: 'Predição de terrenos, coroas e cálculo de pontuação com regiões',
                status: _statusEtapa4,
                erro: _erroEtapa4,
                conteudo: resFinal != null
                    ? [
                        // Card de Placar Total Destacado
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [esquemaCores.primary, esquemaCores.tertiary],
                            ),
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: esquemaCores.primary.withValues(alpha: 0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              const Text(
                                'PONTUAÇÃO TOTAL CALCULADA',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                  fontSize: 11,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${resFinal.pontuacaoTotal} PONTOS',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 26,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Territórios: ${resFinal.pontosTerritorios} pts | Harmonia: +${resFinal.pontosBonusHarmonia} | Reino do Meio: +${resFinal.pontosBonusReinoDoMeio}',
                                style: const TextStyle(color: Colors.white, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Tabuleiro Retificado com Proporção Quadrada 1:1 Alinhada
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Tabuleiro Auditável com Contornos',
                                style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Toque para editar',
                              style: tema.textTheme.labelSmall?.copyWith(color: esquemaCores.primary),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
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
                                    if (resFinal.caminhoImagemLocal != null &&
                                        File(resFinal.caminhoImagemLocal!).existsSync())
                                      Image.file(
                                        File(resFinal.caminhoImagemLocal!),
                                        fit: BoxFit.fill,
                                      )
                                    else
                                      Container(color: esquemaCores.surfaceContainerHighest),
                                    GradeAuditoriaTabuleiro(
                                      grade5x5: resFinal.grade5x5,
                                      regioes: resFinal.regioes,
                                      aoTocarCelula: (l, c) {
                                        final cel = resFinal.grade5x5[l][c];
                                        _exibirBottomSheetEdicaoCelula(cel);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Lista de Regiões Pontuadas por BFS
                        Text(
                          'Regiões Conexas Pontuadas (${resFinal.regioes.length} territórios):',
                          style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: resFinal.regioes.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final reg = resFinal.regioes[index];
                            final terreno = reg.terreno;
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(
                                color: terreno.corPrincipal.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: terreno.corPrincipal.withValues(alpha: 0.4)),
                              ),
                              child: Row(
                                children: [
                                  Icon(terreno.icone, color: terreno.corPrincipal, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      '${terreno.nomeExibicao}: ${reg.quantidadeCelulas} casas × ${reg.quantidadeCoroas} coroas',
                                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: terreno.corPrincipal,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '${reg.pontos} pts',
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        const SizedBox(height: 16),

                        // Tabela Completa com as 25 Linhas de Predição de Células
                        Text(
                          'Tabela Completa de Células Preditas (${resFinal.grade5x5.length * (resFinal.grade5x5.isNotEmpty ? resFinal.grade5x5[0].length : 0)} células):',
                          style: tema.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: esquemaCores.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            children: [
                              for (int l = 0; l < resFinal.grade5x5.length; l++)
                                for (int c = 0; c < resFinal.grade5x5[l].length; c++) ...[
                                  Builder(
                                    builder: (context) {
                                      final cel = resFinal.grade5x5[l][c];
                                      final terreno = cel.terreno;
                                      return ListTile(
                                        dense: true,
                                        leading: CircleAvatar(
                                          radius: 14,
                                          backgroundColor: terreno.corPrincipal,
                                          child: Icon(terreno.icone, color: Colors.white, size: 14),
                                        ),
                                        title: Text(
                                          'Célula [${l + 1}, ${c + 1}] — ${terreno.nomeExibicao}',
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                        subtitle: Text(
                                          'Confiança Terreno: ${(cel.confiancaTerreno * 100).toStringAsFixed(1)}%',
                                        ),
                                        trailing: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: cel.quantidadeCoroas > 0 ? Colors.amber.shade800 : esquemaCores.surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            cel.quantidadeCoroas > 0 ? '👑 x${cel.quantidadeCoroas}' : '0 coroas',
                                            style: TextStyle(
                                              color: cel.quantidadeCoroas > 0 ? Colors.white : esquemaCores.onSurfaceVariant,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  if (l != resFinal.grade5x5.length - 1 || c != resFinal.grade5x5[l].length - 1)
                                    const Divider(height: 1, indent: 16, endIndent: 16),
                                ],
                            ],
                          ),
                        ),
                        if ((_jsonDiagnosticoEtapa4 ?? audit?.jsonDiagnosticoEtapa4)?.isNotEmpty == true) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () => _copiarJsonEtapa4(
                                    (_jsonDiagnosticoEtapa4 ?? audit!.jsonDiagnosticoEtapa4),
                                  ),
                                  icon: const Icon(Icons.copy_rounded, size: 16),
                                  label: const Text('Copiar JSON Etapa 4', style: TextStyle(fontSize: 12)),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton.icon(
                                  onPressed: () => _salvarJsonEtapa4(
                                    (_jsonDiagnosticoEtapa4 ?? audit!.jsonDiagnosticoEtapa4),
                                  ),
                                  icon: const Icon(Icons.download_rounded, size: 16),
                                  label: const Text('Salvar JSON Etapa 4', style: TextStyle(fontSize: 12)),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ]
                    : const [],
                logsTexto: _logsClassificador ?? audit?.logsClassificador,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
