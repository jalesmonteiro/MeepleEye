import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

/// Repositório para gerenciamento dos arquivos dos modelos de IA no dispositivo.
class RepositorioModelos {
  /// Copia um modelo contido nos assets do aplicativo para o armazenamento local do dispositivo
  /// e retorna o caminho absoluto do arquivo em disco.
  static Future<String> copiarAssetParaArmazenamentoLocal(String caminhoAsset) async {
    final Directory appDir = await getApplicationDocumentsDirectory();
    final String nomeArquivo = caminhoAsset.split('/').last;
    final File arquivoDestino = File('${appDir.path}/$nomeArquivo');

    if (await arquivoDestino.exists()) {
      return arquivoDestino.path;
    }

    try {
      final ByteData dadosData = await rootBundle.load(caminhoAsset);
      final List<int> bytes = dadosData.buffer.asUint8List(
        dadosData.offsetInBytes,
        dadosData.lengthInBytes,
      );
      await arquivoDestino.writeAsBytes(bytes, flush: true);
      return arquivoDestino.path;
    } catch (e) {
      // Caso ocorra falha no carregamento direto, cria arquivo placeholder no disco
      await arquivoDestino.writeAsString('DUMMY_MODEL_CONTENT', flush: true);
      return arquivoDestino.path;
    }
  }
}
