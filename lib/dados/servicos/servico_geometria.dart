import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:opencv_dart/opencv.dart' as cv;

/// Estrutura contendo a imagem retificada top-down e as métricas geométricas de auditoria.
class ResultadoHomografia {
  final String caminhoImagemRetificada;
  final String caminhoImagemCantosDebug;
  final cv.Mat imagemRetificadaMat;
  final List<cv.Point2f> vertices;
  final String metodoUsado;
  final int quantidadePontosContorno;
  final int linhas;
  final int colunas;

  const ResultadoHomografia({
    required this.caminhoImagemRetificada,
    this.caminhoImagemCantosDebug = '',
    required this.imagemRetificadaMat,
    required this.vertices,
    required this.metodoUsado,
    required this.quantidadePontosContorno,
    required this.linhas,
    required this.colunas,
  });
}

/// Estrutura contendo as células fatiadas da grade e o tensor NCHW normalizado.
class ResultadoFatiamentoGrade {
  final int linhas;
  final int colunas;
  final Float32List tensorEntradaLote; // [lote, 3, 160, 160]
  final String caminhoImagemGradeDebug;
  final String caminhoAmostraCelulasDebug;
  final String caminhoCamada0Debug;
  final String caminhoCamada1Debug;
  final String caminhoCamada2Debug;
  final String logsFatiamento;
  final List<bool> celulaVaziaPorBordaPreta;
  final String jsonDiagnosticoEtapa3;

  const ResultadoFatiamentoGrade({
    required this.linhas,
    required this.colunas,
    required this.tensorEntradaLote,
    required this.celulaVaziaPorBordaPreta,
    this.caminhoImagemGradeDebug = '',
    this.caminhoAmostraCelulasDebug = '',
    this.caminhoCamada0Debug = '',
    this.caminhoCamada1Debug = '',
    this.caminhoCamada2Debug = '',
    this.logsFatiamento = '',
    this.jsonDiagnosticoEtapa3 = '',
  });
}

/// Serviço responsável pelo pipeline geométrico utilizando `opencv_dart`:
/// pré-processamento NCHW, ajuste de retas RANSAC/Huber nos 4 lados, homografia top-down e fatiamento da grade por perfil de vincos.
class ServicoGeometria {
  /// Redimensiona a foto original para `648x648` e gera o tensor Float32List NCHW normalizado.
  Float32List preprocessarImagemDetector(
    cv.Mat matOriginal, {
    int dimensaoDetector = 648,
    required List<double> mediasRgb,
    required List<double> desviosRgb,
  }) {
    final matRgb = cv.cvtColor(matOriginal, cv.COLOR_BGR2RGB);
    final matRedimensionada = cv.resize(
      matRgb,
      (dimensaoDetector, dimensaoDetector),
    );

    final int tamanhoCanal = dimensaoDetector * dimensaoDetector;
    final Float32List tensor = Float32List(3 * tamanhoCanal);

    final double meanR = mediasRgb.isNotEmpty ? mediasRgb[0] : 0.485;
    final double meanG = mediasRgb.length > 1 ? mediasRgb[1] : 0.456;
    final double meanB = mediasRgb.length > 2 ? mediasRgb[2] : 0.406;

    final double stdR = desviosRgb.isNotEmpty ? desviosRgb[0] : 0.229;
    final double stdG = desviosRgb.length > 1 ? desviosRgb[1] : 0.224;
    final double stdB = desviosRgb.length > 2 ? desviosRgb[2] : 0.225;

    final bytes = matRedimensionada.data;
    int indexR = 0;
    int indexG = tamanhoCanal;
    int indexB = 2 * tamanhoCanal;

    for (int i = 0; i < tamanhoCanal; i++) {
      final int base = i * 3;
      final double r = bytes[base] / 255.0;
      final double g = bytes[base + 1] / 255.0;
      final double b = bytes[base + 2] / 255.0;

      tensor[indexR++] = (r - meanR) / stdR;
      tensor[indexG++] = (g - meanG) / stdG;
      tensor[indexB++] = (b - meanB) / stdB;
    }

    matRgb.dispose();
    matRedimensionada.dispose();

    return tensor;
  }

  /// Gera a imagem anotada de depuração do detector (Etapa 1).
  String gerarImagemDebugDetector({
    required cv.Mat matOriginal,
    required List<double> caixaNormalizada,
    required List<double> mascaraFlatten162,
    required double confianca,
    required String diretorioTemporario,
  }) {
    final matDebug = matOriginal.clone();
    final int origAlt = matOriginal.rows;
    final int origLarg = matOriginal.cols;

    final double cx = caixaNormalizada.isNotEmpty ? caixaNormalizada[0] * origLarg : origLarg * 0.5;
    final double cy = caixaNormalizada.length > 1 ? caixaNormalizada[1] * origAlt : origAlt * 0.5;
    final double w = caixaNormalizada.length > 2 ? caixaNormalizada[2] * origLarg : origLarg * 0.8;
    final double h = caixaNormalizada.length > 3 ? caixaNormalizada[3] * origAlt : origAlt * 0.8;

    final int x1 = (cx - w / 2).toInt().clamp(0, origLarg - 1);
    final int y1 = (cy - h / 2).toInt().clamp(0, origAlt - 1);
    final int x2 = (cx + w / 2).toInt().clamp(0, origLarg - 1);
    final int y2 = (cy + h / 2).toInt().clamp(0, origAlt - 1);

    // Sobrelapamento da máscara verde semitransparente se disponível
    if (mascaraFlatten162.length == 162 * 162) {
      try {
        final mascaraMat = cv.Mat.create(
          rows: 162,
          cols: 162,
          type: cv.MatType.CV_32FC1,
        );
        for (int r = 0; r < 162; r++) {
          for (int c = 0; c < 162; c++) {
            double logit = mascaraFlatten162[r * 162 + c];
            mascaraMat.set<double>(r, c, logit > 0.0 ? 255.0 : 0.0);
          }
        }
        final mascara8u = mascaraMat.convertTo(cv.MatType.CV_8UC1);
        final mascaraResized = cv.resize(mascara8u, (origLarg, origAlt), interpolation: cv.INTER_LINEAR);

        final mascaraVerde = cv.Mat.create(
          rows: origAlt,
          cols: origLarg,
          type: cv.MatType.CV_8UC3,
        );
        mascaraVerde.setTo(cv.Scalar(0, 255, 0, 0)); // Verde BGR

        final matOverlaid = cv.addWeighted(
          matDebug,
          0.75,
          mascaraVerde,
          0.25,
          0,
        );
        matOverlaid.copyTo(matDebug, mask: mascaraResized);
      } catch (_) {}
    }

    // Desenha caixa delimitadora em verde espesso
    cv.rectangle(
      matDebug,
      cv.Rect(x1, y1, x2 - x1, y2 - y1),
      cv.Scalar(0, 255, 0, 0),
      thickness: 4,
    );

    // Texto de classe e confiança
    final textoConf = 'reino_principal (${(confianca * 100).toStringAsFixed(1)}%)';
    cv.putText(
      matDebug,
      textoConf,
      cv.Point(x1, (y1 - 12).clamp(20, origAlt - 10)),
      cv.FONT_HERSHEY_SIMPLEX,
      1.0,
      cv.Scalar(0, 255, 0, 0),
      thickness: 3,
    );

    final int ts = DateTime.now().millisecondsSinceEpoch;
    final String caminhoDebug = '$diretorioTemporario/depuracao_etapa1_detector_$ts.jpg';
    cv.imwrite(caminhoDebug, matDebug);
    return caminhoDebug;
  }

  /// Processa a máscara `162x162` do detector, ajusta as 4 bordas com Huber e aplica a homografia top-down.
  Future<ResultadoHomografia> extrairETransformarTabuleiro({
    required cv.Mat matOriginal,
    required List<double> mascaraFlatten162,
    required List<double> caixaNormalizada,
    required String diretorioTemporario,
    bool modoDepuracao = false,
  }) async {
    final int origAlt = matOriginal.rows;
    final int origLarg = matOriginal.cols;

    List<cv.Point2f> vertices = _obterVerticesDaCaixa(
      caixaNormalizada,
      origLarg,
      origAlt,
    );
    String metodoUsado = 'CaixaDelimitadoraDefault';
    int qtdPontosContorno = 0;
    String caminhoDebugCantos = '';

    if (mascaraFlatten162.length == 162 * 162) {
      try {
        final mascaraMat = cv.Mat.create(
          rows: 162,
          cols: 162,
          type: cv.MatType.CV_32FC1,
        );

        for (int r = 0; r < 162; r++) {
          for (int c = 0; c < 162; c++) {
            mascaraMat.set<double>(r, c, mascaraFlatten162[r * 162 + c]);
          }
        }

        final mascaraBinaria = cv.threshold(
          mascaraMat,
          0.0,
          255.0,
          cv.THRESH_BINARY,
        ).$2;
        final mascara8u = mascaraBinaria.convertTo(cv.MatType.CV_8UC1);

        final mascaraRedimensionada = cv.resize(
          mascara8u,
          (origLarg, origAlt),
          interpolation: cv.INTER_LINEAR,
        );

        final contornos = cv.findContours(
          mascaraRedimensionada,
          cv.RETR_EXTERNAL,
          cv.CHAIN_APPROX_SIMPLE,
        ).$1;

        if (contornos.isNotEmpty) {
          cv.VecPoint maiorContorno = contornos.first;
          double maiorArea = cv.contourArea(maiorContorno);

          for (final c in contornos) {
            final area = cv.contourArea(c);
            if (area > maiorArea) {
              maiorArea = area;
              maiorContorno = c;
            }
          }

          final pontosContorno = maiorContorno.toList();
          qtdPontosContorno = pontosContorno.length;

          final minRect = cv.minAreaRect(maiorContorno);
          final boxPts = cv.boxPoints(minRect).toList();

          final List<cv.Point2f> verticesHuber = _ajustarRetasHuber(
            pontosContorno,
            boxPts,
          );

          if (verticesHuber.length == 4) {
            vertices = _ordenarVertices(verticesHuber);
            metodoUsado = 'AjusteRetasHuber';
          } else {
            final epsilon = 0.02 * cv.arcLength(maiorContorno, true);
            final approx = cv.approxPolyDP(maiorContorno, epsilon, true);
            final approxPts = approx.toList();

            if (approxPts.length == 4) {
              final List<cv.Point2f> pontosAjustados = approxPts
                  .map((pt) => cv.Point2f(pt.x.toDouble(), pt.y.toDouble()))
                  .toList();
              vertices = _ordenarVertices(pontosAjustados);
              metodoUsado = 'ApproxPolyDP';
            } else {
              vertices = _ordenarVertices(boxPts);
              metodoUsado = 'MinAreaRect';
            }
          }

          // Se modoDepuracao == true, gera imagem anotada da Etapa 2 (Contorno + 4 Vértices Numerados)
          if (modoDepuracao) {
            final matCantosDebug = matOriginal.clone();
            final vecVec = cv.VecVecPoint();
            vecVec.add(maiorContorno);
            cv.drawContours(matCantosDebug, vecVec, -1, cv.Scalar(255, 0, 0, 0), thickness: 3);

            final rotulosCantos = ['0:SE', '1:SD', '2:ID', '3:IE'];
            final coresCantos = [
              cv.Scalar(0, 0, 255, 0),   // Vermelho SE
              cv.Scalar(255, 255, 0, 0), // Ciano SD
              cv.Scalar(0, 255, 0, 0),   // Verde ID
              cv.Scalar(255, 0, 255, 0), // Roxo IE
            ];

            for (int i = 0; i < vertices.length && i < 4; i++) {
              final pt = vertices[i];
              cv.circle(
                matCantosDebug,
                cv.Point(pt.x.toInt(), pt.y.toInt()),
                12,
                coresCantos[i],
                thickness: -1,
              );
              cv.putText(
                matCantosDebug,
                rotulosCantos[i],
                cv.Point((pt.x + 15).toInt(), (pt.y + 10).toInt()),
                cv.FONT_HERSHEY_SIMPLEX,
                1.0,
                coresCantos[i],
                thickness: 3,
              );
            }

            final int ts = DateTime.now().millisecondsSinceEpoch;
            caminhoDebugCantos = '$diretorioTemporario/depuracao_etapa2_cantos_$ts.jpg';
            cv.imwrite(caminhoDebugCantos, matCantosDebug);
          }
        }
      } catch (_) {}
    }

    // Homografia top-down (grade quadrada 800x800)
    const double tamanhoTarget = 980.0;
    final List<cv.Point2f> dstPoints = [
      cv.Point2f(0, 0),
      cv.Point2f(tamanhoTarget - 1, 0),
      cv.Point2f(tamanhoTarget - 1, tamanhoTarget - 1),
      cv.Point2f(0, tamanhoTarget - 1),
    ];

    final srcMat = cv.VecPoint2f.fromList(vertices);
    final dstMat = cv.VecPoint2f.fromList(dstPoints);

    final matHomografiaPreliminar = cv.getPerspectiveTransform2f(srcMat, dstMat);
    final matRetificadaPreliminar = cv.warpPerspective(
      matOriginal,
      matHomografiaPreliminar,
      (tamanhoTarget.toInt(), tamanhoTarget.toInt()),
    );

    // Usa a preliminar 980x980 para estimar N linhas e N colunas
    final int dimensaoGrade = _estimarDimensaoGrade(matRetificadaPreliminar);

    // Agora aplica a Homografia Final baseada na dimensão detectada (ex: 1000x1000 para 5x5)
    final double largFinal = dimensaoGrade * 200.0;
    final double altFinal = dimensaoGrade * 200.0;

    final List<cv.Point2f> dstPointsFinal = [
      cv.Point2f(0, 0),
      cv.Point2f(largFinal - 1, 0),
      cv.Point2f(largFinal - 1, altFinal - 1),
      cv.Point2f(0, altFinal - 1),
    ];
    final dstMatFinal = cv.VecPoint2f.fromList(dstPointsFinal);
    final matHomografiaFinal = cv.getPerspectiveTransform2f(srcMat, dstMatFinal);
    
    final matRetificada = cv.warpPerspective(
      matOriginal,
      matHomografiaFinal,
      (largFinal.toInt(), altFinal.toInt()),
    );

    final int tsRet = DateTime.now().millisecondsSinceEpoch;
    final String caminhoTemp = '$diretorioTemporario/tabuleiro_retificado_$tsRet.jpg';
    cv.imwrite(caminhoTemp, matRetificada);

    return ResultadoHomografia(
      caminhoImagemRetificada: caminhoTemp,
      caminhoImagemCantosDebug: caminhoDebugCantos,
      imagemRetificadaMat: matRetificada,
      vertices: vertices,
      metodoUsado: metodoUsado,
      quantidadePontosContorno: qtdPontosContorno,
      linhas: dimensaoGrade,
      colunas: dimensaoGrade,
    );
  }

  int _estimarDimensaoGrade(cv.Mat matRetificadaPreliminar) {
    final int largRet = matRetificadaPreliminar.cols;
    final int altRet = matRetificadaPreliminar.rows;

    final cinza = cv.cvtColor(matRetificadaPreliminar, cv.COLOR_BGR2GRAY);
    final sobelX = cv.sobel(cinza, cv.MatType.CV_32FC1.value, 1, 0);
    final sobelY = cv.sobel(cinza, cv.MatType.CV_32FC1.value, 0, 1);
    final grad32f = cv.magnitude(sobelX, sobelY);

    final kernel15 = cv.getStructuringElement(cv.MORPH_RECT, (15, 15));
    final blackhatMat = cv.morphologyEx(cinza, cv.MORPH_BLACKHAT, kernel15);
    final blackhat32f = blackhatMat.convertTo(cv.MatType.CV_32FC1);

    final grad64 = grad32f.convertTo(cv.MatType.CV_64FC1);
    final bh64 = blackhat32f.convertTo(cv.MatType.CV_64FC1);

    double maxGrad = 0.0;
    double maxBh = 0.0;
    for (int r = 0; r < altRet; r++) {
      for (int c = 0; c < largRet; c++) {
        final vg = grad64.at<double>(r, c);
        final vb = bh64.at<double>(r, c);
        if (vg > maxGrad) maxGrad = vg;
        if (vb > maxBh) maxBh = vb;
      }
    }
    if (maxGrad == 0) maxGrad = 1.0;
    if (maxBh == 0) maxBh = 1.0;

    final Float64List perfilX = Float64List(largRet);
    final Float64List perfilY = Float64List(altRet);

    for (int r = 0; r < altRet; r++) {
      for (int c = 0; c < largRet; c++) {
        final double eg = grad64.at<double>(r, c) / maxGrad;
        final double eb = bh64.at<double>(r, c) / maxBh;
        final double energia = 0.6 * eg + 0.4 * eb;

        perfilX[c] += energia;
        perfilY[r] += energia;
      }
    }

    int dimensaoGrade = 5;
    try {
      final double score5 = _calcularScoreGradeComPerfis(perfilX, perfilY, 5, largRet, altRet);
      final double score6 = _calcularScoreGradeComPerfis(perfilX, perfilY, 6, largRet, altRet);
      final double score7 = _calcularScoreGradeComPerfis(perfilX, perfilY, 7, largRet, altRet);

      if (score6 > score5 * 1.25 && score6 > score7) {
        dimensaoGrade = 6;
      } else if (score7 > score5 * 1.35 && score7 > score6) {
        dimensaoGrade = 7;
      }
    } catch (_) {}
    return dimensaoGrade;
  }

  /// Refina as linhas e fatia as células em ordem RGB normalizada.
  ResultadoFatiamentoGrade estimarEFatiarGrade({
    required cv.Mat matRetificada,
    required List<double> mediasRgb,
    required List<double> desviosRgb,
    int dimensaoClassificador = 160,
    bool modoDepuracao = false,
    required String diretorioTemporario,
    int? linhasMapeadas,
    int? colunasMapeadas,
  }) {
    final int largRet = matRetificada.cols;
    final int altRet = matRetificada.rows;

    final cinza = cv.cvtColor(matRetificada, cv.COLOR_BGR2GRAY);
    final sobelX = cv.sobel(cinza, cv.MatType.CV_32FC1.value, 1, 0);
    final sobelY = cv.sobel(cinza, cv.MatType.CV_32FC1.value, 0, 1);
    final grad32f = cv.magnitude(sobelX, sobelY);

    // Filtro morfológico Black-Hat para destacar frestas e vincos escuras entre as peças
    final kernel15 = cv.getStructuringElement(cv.MORPH_RECT, (15, 15));
    final blackhatMat = cv.morphologyEx(cinza, cv.MORPH_BLACKHAT, kernel15);
    final blackhat32f = blackhatMat.convertTo(cv.MatType.CV_32FC1);

    // Normalização dos dois mapas para [0..1]
    final grad64 = grad32f.convertTo(cv.MatType.CV_64FC1);
    final bh64 = blackhat32f.convertTo(cv.MatType.CV_64FC1);

    double maxGrad = 0.0;
    double maxBh = 0.0;
    for (int r = 0; r < altRet; r++) {
      for (int c = 0; c < largRet; c++) {
        final vg = grad64.at<double>(r, c);
        final vb = bh64.at<double>(r, c);
        if (vg > maxGrad) maxGrad = vg;
        if (vb > maxBh) maxBh = vb;
      }
    }
    if (maxGrad == 0) maxGrad = 1.0;
    if (maxBh == 0) maxBh = 1.0;

    // Perfil de energia combinado (0.6 * Sobel + 0.4 * Black-Hat)
    final Float64List perfilX = Float64List(largRet);
    final Float64List perfilY = Float64List(altRet);

    for (int r = 0; r < altRet; r++) {
      for (int c = 0; c < largRet; c++) {
        final double eg = grad64.at<double>(r, c) / maxGrad;
        final double eb = bh64.at<double>(r, c) / maxBh;
        final double energia = 0.6 * eg + 0.4 * eb;

        perfilX[c] += energia;
        perfilY[r] += energia;
      }
    }

    final int linhas = linhasMapeadas ?? 5;
    final int colunas = colunasMapeadas ?? 5;
    final int totalCelulas = linhas * colunas;

    // Refinamento das linhas divisórias pelos vincos reais da imagem
    final List<double> cortesX = List.filled(colunas + 1, 0.0);
    final List<double> cortesY = List.filled(linhas + 1, 0.0);

    cortesX[0] = 0.0;
    cortesX[colunas] = largRet.toDouble();
    cortesY[0] = 0.0;
    cortesY[linhas] = altRet.toDouble();

    final double largCelulaNom = largRet / colunas;
    final double altCelulaNom = altRet / linhas;

    for (int k = 1; k < colunas; k++) {
      final double posNominal = k * largCelulaNom;
      final double raioBusca = 0.06 * largCelulaNom;

      final int minIdx = (posNominal - raioBusca).toInt().clamp(0, largRet - 1);
      final int maxIdx = (posNominal + raioBusca).toInt().clamp(0, largRet - 1);

      int melhorC = minIdx;
      double maiorE = -1.0;
      for (int c = minIdx; c <= maxIdx; c++) {
        if (perfilX[c] > maiorE) {
          maiorE = perfilX[c];
          melhorC = c;
        }
      }
      cortesX[k] = 0.5 * melhorC.toDouble() + 0.5 * posNominal;
    }

    for (int k = 1; k < linhas; k++) {
      final double posNominal = k * altCelulaNom;
      final double raioBusca = 0.06 * altCelulaNom;

      final int minIdx = (posNominal - raioBusca).toInt().clamp(0, altRet - 1);
      final int maxIdx = (posNominal + raioBusca).toInt().clamp(0, altRet - 1);

      int melhorR = minIdx;
      double maiorE = -1.0;
      for (int r = minIdx; r <= maxIdx; r++) {
        if (perfilY[r] > maiorE) {
          maiorE = perfilY[r];
          melhorR = r;
        }
      }
      cortesY[k] = 0.5 * melhorR.toDouble() + 0.5 * posNominal;
    }

    // Montagem do tensor de lote NCHW [lote, 3, 160, 160] em ordem RGB
    final int tamanhoCanal = dimensaoClassificador * dimensaoClassificador;
    final Float32List tensorLote = Float32List(totalCelulas * 3 * tamanhoCanal);
    final Map<String, dynamic> amostraCelulasMap = {};

    final double meanR = mediasRgb.isNotEmpty ? mediasRgb[0] : 0.485;
    final double meanG = mediasRgb.length > 1 ? mediasRgb[1] : 0.456;
    final double meanB = mediasRgb.length > 2 ? mediasRgb[2] : 0.406;

    final double stdR = desviosRgb.isNotEmpty ? desviosRgb[0] : 0.229;
    final double stdG = desviosRgb.length > 1 ? desviosRgb[1] : 0.224;
    final double stdB = desviosRgb.length > 2 ? desviosRgb[2] : 0.225;

    final List<bool> celulaVaziaPorBordaPreta = List.filled(totalCelulas, false);

    for (int l = 0; l < linhas; l++) {
      for (int c = 0; c < colunas; c++) {
        final double xStart = cortesX[c];
        final double xEnd = cortesX[c + 1];
        final double yStart = cortesY[l];
        final double yEnd = cortesY[l + 1];

        final double cellW = xEnd - xStart;
        final double cellH = yEnd - yStart;

        const double margem = 4.0;

        final int x = (xStart + margem).toInt().clamp(0, largRet - 1);
        final int y = (yStart + margem).toInt().clamp(0, altRet - 1);
        final int w = (cellW - 2 * margem).toInt().clamp(1, largRet - x);
        final int h = (cellH - 2 * margem).toInt().clamp(1, altRet - y);

        final roiRect = cv.Rect(x, y, w, h);
        final matCropBgr = matRetificada.region(roiRect).clone();

        final bytesBgr = matCropBgr.data;
        int pixelsPretos = 0;
        final int totalPixelsCrop = matCropBgr.rows * matCropBgr.cols;

        for (int p = 0; p < totalPixelsCrop; p++) {
          final int baseP = p * 3;
          if (bytesBgr[baseP] == 0 && bytesBgr[baseP + 1] == 0 && bytesBgr[baseP + 2] == 0) {
            pixelsPretos++;
          }
        }

        final int celulaIdx = l * colunas + c;
        final double proporcaoPreto = pixelsPretos / totalPixelsCrop;
        if (proporcaoPreto > 0.15) {
          celulaVaziaPorBordaPreta[celulaIdx] = true;
        }

        final matCropRgb = cv.cvtColor(matCropBgr, cv.COLOR_BGR2RGB);

        final matResized = cv.resize(
          matCropRgb,
          (dimensaoClassificador, dimensaoClassificador),
          interpolation: cv.INTER_LINEAR,
        );

        final matCont = matResized.isContinuous ? matResized : matResized.clone();
        final bytesRgb = matCont.data;

        final int offsetCel = celulaIdx * 3 * tamanhoCanal;
        final int offsetR = offsetCel;                    // Canal 0 = R
        final int offsetG = offsetCel + tamanhoCanal;      // Canal 1 = G
        final int offsetB = offsetCel + 2 * tamanhoCanal;  // Canal 2 = B

        double minCel = double.infinity;
        double maxCel = double.negativeInfinity;
        double somaCel = 0.0;
        double rCentro = 0.0, gCentro = 0.0, bCentro = 0.0;

        for (int py = 0; py < dimensaoClassificador; py++) {
          for (int px = 0; px < dimensaoClassificador; px++) {
            final int basePixel = (py * dimensaoClassificador + px) * 3;
            // Lê do Mat RGB
            final double r = bytesRgb[basePixel] / 255.0;
            final double g = bytesRgb[basePixel + 1] / 255.0;
            final double b = bytesRgb[basePixel + 2] / 255.0;

            final int pIdx = py * dimensaoClassificador + px;
            final double valR = (r - meanR) / stdR;
            final double valG = (g - meanG) / stdG;
            final double valB = (b - meanB) / stdB;

            tensorLote[offsetR + pIdx] = valR;
            tensorLote[offsetG + pIdx] = valG;
            tensorLote[offsetB + pIdx] = valB;

            if (valR < minCel) minCel = valR;
            if (valR > maxCel) maxCel = valR;
            somaCel += valR;
            
            if (valG < minCel) minCel = valG;
            if (valG > maxCel) maxCel = valG;
            somaCel += valG;
            
            if (valB < minCel) minCel = valB;
            if (valB > maxCel) maxCel = valB;
            somaCel += valB;

            if (py == 80 && px == 80) {
              rCentro = valR;
              gCentro = valG;
              bCentro = valB;
            }
          }
        }

        if (modoDepuracao) {
          if ((l == 0 && c == 0) || (l == 2 && c == 2) || (l == 4 && c == 4)) {
            amostraCelulasMap['${l}_$c'] = {
              'caixa_recorte_px': [x, y, w, h],
              'proporcao_preto': double.parse(proporcaoPreto.toStringAsFixed(6)),
              'tensor_min': double.parse(minCel.toStringAsFixed(6)),
              'tensor_max': double.parse(maxCel.toStringAsFixed(6)),
              'tensor_media': double.parse((somaCel / (3 * dimensaoClassificador * dimensaoClassificador)).toStringAsFixed(6)),
              'pixel_central_rgb': [
                double.parse(rCentro.toStringAsFixed(6)),
                double.parse(gCentro.toStringAsFixed(6)),
                double.parse(bCentro.toStringAsFixed(6))
              ],
            };
          }
        }
      }
    }

    String caminhoGradeDebug = '';
    String caminhoAmostraCelulasDebug = '';
    String caminhoCamada0Debug = '';
    String caminhoCamada1Debug = '';
    String caminhoCamada2Debug = '';
    String logsFatiamento = '';
    String jsonDiagEtapa3 = '';

    if (modoDepuracao) {
      final int tsGrade = DateTime.now().millisecondsSinceEpoch;
      final matGradeDebug = matRetificada.clone();

      for (int k = 1; k < colunas; k++) {
        final int posX = cortesX[k].toInt();
        cv.line(
          matGradeDebug,
          cv.Point(posX, 0),
          cv.Point(posX, altRet),
          cv.Scalar(0, 255, 255, 0),
          thickness: 3,
        );
      }
      for (int k = 1; k < linhas; k++) {
        final int posY = cortesY[k].toInt();
        cv.line(
          matGradeDebug,
          cv.Point(0, posY),
          cv.Point(largRet, posY),
          cv.Scalar(0, 255, 255, 0),
          thickness: 3,
        );
      }

      caminhoGradeDebug = '$diretorioTemporario/depuracao_etapa3_grade_$tsGrade.jpg';
      cv.imwrite(caminhoGradeDebug, matGradeDebug);

      final indicesAmostra = [
        0,                            // 1,1 (Canto Superior Esquerdo)
        colunas - 1,                  // 1,5 (Canto Superior Direito)
        (linhas - 1) * colunas,       // 5,1 (Canto Inferior Esquerdo)
        totalCelulas - 1              // 5,5 (Canto Inferior Direito)
      ];

      // 1. Mosaico 2x2 RGB (desnormalizado e gravado em BGR para OpenCV imwrite)
      try {
        final matMosaico = cv.Mat.create(
          rows: 320,
          cols: 320,
          type: cv.MatType.CV_8UC3,
        );

        for (int mIdx = 0; mIdx < 4; mIdx++) {
          final celIdx = indicesAmostra[mIdx];
          final offsetCel = celIdx * 3 * tamanhoCanal;

          final matSingleCel = cv.Mat.create(
            rows: 160,
            cols: 160,
            type: cv.MatType.CV_8UC3,
          );
          final singleBytes = matSingleCel.data;

          for (int p = 0; p < tamanhoCanal; p++) {
            final normR = tensorLote[offsetCel + p];
            final normG = tensorLote[offsetCel + tamanhoCanal + p];
            final normB = tensorLote[offsetCel + 2 * tamanhoCanal + p];

            final pxR = (((normR * stdR) + meanR) * 255.0).clamp(0.0, 255.0).toInt();
            final pxG = (((normG * stdG) + meanG) * 255.0).clamp(0.0, 255.0).toInt();
            final pxB = (((normB * stdB) + meanB) * 255.0).clamp(0.0, 255.0).toInt();

            singleBytes[p * 3] = pxB;
            singleBytes[p * 3 + 1] = pxG;
            singleBytes[p * 3 + 2] = pxR;
          }

          final int dstX = (mIdx % 2) * 160;
          final int dstY = (mIdx ~/ 2) * 160;

          final roiDst = cv.Rect(dstX, dstY, 160, 160);
          matSingleCel.copyTo(matMosaico.region(roiDst));
        }

        final int tsMos = DateTime.now().millisecondsSinceEpoch;
        caminhoAmostraCelulasDebug = '$diretorioTemporario/depuracao_etapa3_amostra_celulas_$tsMos.jpg';
        cv.imwrite(caminhoAmostraCelulasDebug, matMosaico);
      } catch (_) {}

      // 2. Reconstrução das 3 camadas individuais (Canal 0=R, Canal 1=G, Canal 2=B) em escala de cinza 320x320
      try {
        final List<String> caminhosCamadas = [];
        final List<double> means = [meanR, meanG, meanB];
        final List<double> stds = [stdR, stdG, stdB];

        for (int cIdx = 0; cIdx < 3; cIdx++) {
          final matCamada = cv.Mat.create(
            rows: 320,
            cols: 320,
            type: cv.MatType.CV_8UC1,
          );

          for (int mIdx = 0; mIdx < 4; mIdx++) {
            final celIdx = indicesAmostra[mIdx];
            final offsetPlane = celIdx * 3 * tamanhoCanal + cIdx * tamanhoCanal;

            final matSinglePlane = cv.Mat.create(
              rows: 160,
              cols: 160,
              type: cv.MatType.CV_8UC1,
            );
            final singleBytes = matSinglePlane.data;

            final double meanVal = means[cIdx];
            final double stdVal = stds[cIdx];

            for (int p = 0; p < tamanhoCanal; p++) {
              final normVal = tensorLote[offsetPlane + p];
              final px = (((normVal * stdVal) + meanVal) * 255.0).clamp(0.0, 255.0).toInt();
              singleBytes[p] = px;
            }

            final int dstX = (mIdx % 2) * 160;
            final int dstY = (mIdx ~/ 2) * 160;

            final roiDst = cv.Rect(dstX, dstY, 160, 160);
            matSinglePlane.copyTo(matCamada.region(roiDst));
          }

          final int tsCam = DateTime.now().millisecondsSinceEpoch;
          final String pathCam = '$diretorioTemporario/depuracao_etapa3_camada${cIdx}_$tsCam.jpg';
          cv.imwrite(pathCam, matCamada);
          caminhosCamadas.add(pathCam);
        }

        caminhoCamada0Debug = caminhosCamadas[0];
        caminhoCamada1Debug = caminhosCamadas[1];
        caminhoCamada2Debug = caminhosCamadas[2];
      } catch (_) {}

      // Calcula estatísticas do Float32List
      double minVal = double.infinity;
      double maxVal = -double.infinity;
      double somaVal = 0.0;

      for (final v in tensorLote) {
        if (v < minVal) minVal = v;
        if (v > maxVal) maxVal = v;
        somaVal += v;
      }
      final double mediaVal = somaVal / tensorLote.length;

      logsFatiamento = '''
FATIAMENTO DE GRADE REFINADO POR VINCOS FÍSICOS (Ordem de Canais RGB)
Dimensão da Grade: ${linhas}x$colunas ($totalCelulas células)
Cortes Refinados X (Colunas): ${cortesX.map((v) => v.toStringAsFixed(1)).toList()}
Cortes Refinados Y (Linhas): ${cortesY.map((v) => v.toStringAsFixed(1)).toList()}

Formato do Tensor NCHW: [$totalCelulas, 3, $dimensaoClassificador, $dimensaoClassificador]
Tamanho do Buffer: ${tensorLote.length} floats (Float32List)
Estatísticas do Tensor Normalizado:
  - Mínimo: ${minVal.toStringAsFixed(4)}
  - Média:  ${mediaVal.toStringAsFixed(4)}
  - Máximo: ${maxVal.toStringAsFixed(4)}
''';

      double minLote = double.infinity;
      double maxLote = double.negativeInfinity;
      double somaLote = 0.0;
      double somaSqLote = 0.0;
      final int lenLote = tensorLote.length;
      for (int i = 0; i < lenLote; i++) {
        final double val = tensorLote[i];
        if (val < minLote) minLote = val;
        if (val > maxLote) maxLote = val;
        somaLote += val;
        somaSqLote += val * val;
      }
      final double mediaLote = somaLote / lenLote;
      final double varianciaLote = math.max(0.0, (somaSqLote / lenLote) - (mediaLote * mediaLote));
      final double desvioLote = math.sqrt(varianciaLote);

      final Map<String, dynamic> mapaDiagEtapa3 = {
        'cortes_x': cortesX.map((v) => double.parse(v.toStringAsFixed(2))).toList(),
        'cortes_y': cortesY.map((v) => double.parse(v.toStringAsFixed(2))).toList(),
        'shape_tensor_celulas': [totalCelulas, 3, 160, 160],
        'estatisticas_tensor_global': {
          'min': double.parse(minLote.toStringAsFixed(6)),
          'max': double.parse(maxLote.toStringAsFixed(6)),
          'media': double.parse(mediaLote.toStringAsFixed(6)),
          'desvio': double.parse(desvioLote.toStringAsFixed(6)),
        },
        'amostra_celulas': amostraCelulasMap,
      };
      jsonDiagEtapa3 = const JsonEncoder.withIndent('  ').convert(mapaDiagEtapa3);
    }

    return ResultadoFatiamentoGrade(
      linhas: linhas,
      colunas: colunas,
      tensorEntradaLote: tensorLote,
      celulaVaziaPorBordaPreta: celulaVaziaPorBordaPreta,
      caminhoImagemGradeDebug: caminhoGradeDebug,
      caminhoAmostraCelulasDebug: caminhoAmostraCelulasDebug,
      caminhoCamada0Debug: caminhoCamada0Debug,
      caminhoCamada1Debug: caminhoCamada1Debug,
      caminhoCamada2Debug: caminhoCamada2Debug,
      logsFatiamento: logsFatiamento,
      jsonDiagnosticoEtapa3: jsonDiagEtapa3,
    );
  }

  double _calcularScoreGradeComPerfis(
    Float64List perfilX,
    Float64List perfilY,
    int gridDim,
    int larg,
    int alt,
  ) {
    double soma = 0.0;
    for (int k = 1; k < gridDim; k++) {
      final int cIdx = (larg * (k / gridDim)).toInt().clamp(0, larg - 1);
      final int rIdx = (alt * (k / gridDim)).toInt().clamp(0, alt - 1);
      soma += perfilX[cIdx] + perfilY[rIdx];
    }
    return soma;
  }

  /// Ajusta 4 retas usando `cv.fitLine` com a perda robusta Huber (`DIST_HUBER`).
  List<cv.Point2f> _ajustarRetasHuber(
    List<cv.Point> pontosContorno,
    List<cv.Point2f> boxPts,
  ) {
    if (pontosContorno.length < 12 || boxPts.length != 4) return [];

    final List<List<cv.Point>> grupos = [[], [], [], []];

    for (final pt in pontosContorno) {
      final p2f = cv.Point2f(pt.x.toDouble(), pt.y.toDouble());
      int menorArestaIdx = 0;
      double menorDist = double.infinity;

      for (int i = 0; i < 4; i++) {
        final a = boxPts[i];
        final b = boxPts[(i + 1) % 4];
        final dist = _distanciaPontoSegmento(p2f, a, b);
        if (dist < menorDist) {
          menorDist = dist;
          menorArestaIdx = i;
        }
      }

      grupos[menorArestaIdx].add(pt);
    }

    final List<List<double>> retas = [];

    for (int i = 0; i < 4; i++) {
      if (grupos[i].length < 3) return [];
      try {
        final vecPts = cv.VecPoint.fromList(grupos[i]);
        final fitRes = cv.fitLine(vecPts, cv.DIST_HUBER, 0, 0.01, 0.01);
        retas.add([
          fitRes.at<double>(0, 0),
          fitRes.at<double>(1, 0),
          fitRes.at<double>(2, 0),
          fitRes.at<double>(3, 0),
        ]);
      } catch (_) {
        return [];
      }
    }

    if (retas.length != 4) return [];

    final List<cv.Point2f> intersecoes = [];
    for (int i = 0; i < 4; i++) {
      final r1 = retas[i];
      final r2 = retas[(i + 1) % 4];
      final pt = _intersectarRetas(r1, r2);
      if (pt == null) return [];
      intersecoes.add(pt);
    }

    return intersecoes;
  }

  /// Calcula a interseção entre duas retas paramétricas [vx, vy, x0, y0].
  cv.Point2f? _intersectarRetas(List<double> r1, List<double> r2) {
    final double vx1 = r1[0], vy1 = r1[1], x1 = r1[2], y1 = r1[3];
    final double vx2 = r2[0], vy2 = r2[1], x2 = r2[2], y2 = r2[3];

    final double det = vx1 * vy2 - vy1 * vx2;
    if (det.abs() < 1e-5) return null;

    final double t = ((x2 - x1) * vy2 - (y2 - y1) * vx2) / det;
    final double px = x1 + t * vx1;
    final double py = y1 + t * vy1;

    return cv.Point2f(px, py);
  }

  double _distanciaPontoSegmento(cv.Point2f p, cv.Point2f a, cv.Point2f b) {
    final double abx = b.x - a.x;
    final double aby = b.y - a.y;
    final double apx = p.x - a.x;
    final double apy = p.y - a.y;

    final double lenSq = abx * abx + aby * aby;
    if (lenSq == 0) return math.sqrt(apx * apx + apy * apy);

    double t = (apx * abx + apy * aby) / lenSq;
    t = t.clamp(0.0, 1.0);

    final double projX = a.x + t * abx;
    final double projY = a.y + t * aby;

    final double dx = p.x - projX;
    final double dy = p.y - projY;

    return math.sqrt(dx * dx + dy * dy);
  }

  List<cv.Point2f> _obterVerticesDaCaixa(
    List<double> caixaNorm,
    int larg,
    int alt,
  ) {
    if (caixaNorm.length < 4) {
      return [
        cv.Point2f(0, 0),
        cv.Point2f(larg - 1, 0),
        cv.Point2f(larg - 1, alt - 1),
        cv.Point2f(0, alt - 1),
      ];
    }
    final double cx = caixaNorm[0] * larg;
    final double cy = caixaNorm[1] * alt;
    final double w = caixaNorm[2] * larg;
    final double h = caixaNorm[3] * alt;

    final double x1 = (cx - w / 2).clamp(0, larg - 1);
    final double y1 = (cy - h / 2).clamp(0, alt - 1);
    final double x2 = (cx + w / 2).clamp(0, larg - 1);
    final double y2 = (cy + h / 2).clamp(0, alt - 1);

    return [
      cv.Point2f(x1, y1),
      cv.Point2f(x2, y1),
      cv.Point2f(x2, y2),
      cv.Point2f(x1, y2),
    ];
  }

  List<cv.Point2f> _ordenarVertices(List<cv.Point2f> pts) {
    if (pts.length != 4) return pts;
    pts.sort((a, b) => (a.x + a.y).compareTo(b.x + b.y));
    final topLeft = pts[0];
    final bottomRight = pts[3];

    final restantes = [pts[1], pts[2]];
    restantes.sort((a, b) => (a.y - a.x).compareTo(b.y - b.x));
    final topRight = restantes[0];
    final bottomLeft = restantes[1];

    return [topLeft, topRight, bottomRight, bottomLeft];
  }
}
