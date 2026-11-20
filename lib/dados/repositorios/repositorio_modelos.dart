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
      final int tamanho = await arquivoDestino.length();
      if (tamanho > 10000) {
        return arquivoDestino.path;
      }
      // Se for um arquivo menor que 10KB (placeholder antigo), apaga antes de copiar o real
      await arquivoDestino.delete();
    }

    final ByteData dadosData = await rootBundle.load(caminhoAsset);
    final List<int> bytes = dadosData.buffer.asUint8List(
      dadosData.offsetInBytes,
      dadosData.lengthInBytes,
    );
    await arquivoDestino.writeAsBytes(bytes, flush: true);
    return arquivoDestino.path;
  }
}
