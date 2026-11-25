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

class _RetaCandidata {
  final double vx;
  final double vy;
  final double x0;
  final double y0;
  final double dirX;
  final double dirY;
  final double normX;
  final double normY;
  final double angNormal;
  final int qtdInliers;

  _RetaCandidata(
    this.vx,
    this.vy,
    this.x0,
    this.y0,
    this.dirX,
    this.dirY,
    this.normX,
    this.normY,
    this.angNormal,
    this.qtdInliers,
  );
}

/// Serviço responsável pelo pipeline geométrico utilizando `opencv_dart`:
/// pré-processamento NCHW, ajuste de retas RANSAC/Huber nos 4 lados, homografia top-down e fatiamento da grade por perfil de vincos.
class ServicoGeometria {

  (double, double, double, double) _ajustarRetaHuberDart(List<math.Point<double>> pts) {
    if (pts.isEmpty) return (1.0, 0.0, 0.0, 0.0);

    final int n = pts.length;
    final List<double> weights = List.filled(n, 1.0);

    double vx = 1.0;
    double vy = 0.0;
    double x0 = 0.0;
    double y0 = 0.0;

    for (int iter = 0; iter < 8; iter++) {
      double sumW = 0.0;
      double sumWx = 0.0;
      double sumWy = 0.0;

      for (int i = 0; i < n; i++) {
        final w = weights[i];
        sumW += w;
        sumWx += w * pts[i].x;
        sumWy += w * pts[i].y;
      }

      if (sumW <= 0) break;

      x0 = sumWx / sumW;
      y0 = sumWy / sumW;

      double sxx = 0.0;
      double syy = 0.0;
      double sxy = 0.0;

      for (int i = 0; i < n; i++) {
        final w = weights[i];
        final dx = pts[i].x - x0;
        final dy = pts[i].y - y0;
        sxx += w * dx * dx;
        syy += w * dy * dy;
        sxy += w * dx * dy;
      }

      final double theta = 0.5 * math.atan2(2.0 * sxy, sxx - syy);
      vx = math.cos(theta);
      vy = math.sin(theta);

      final double normX = -vy;
      final double normY = vx;

      for (int i = 0; i < n; i++) {
        final double r = ((pts[i].x - x0) * normX + (pts[i].y - y0) * normY).abs();
        weights[i] = r <= 1.345 ? 1.0 : 1.345 / r;
      }
    }

    return (vx, vy, x0, y0);
  }

  (List<cv.Point2f>, String) _extrairVerticesRansacPeelingProjetivo(
    cv.VecPoint maiorContorno,
    cv.Mat mascaraBinaria8u,
    int origLarg,
    int origAlt,
  ) {
    final pontos = maiorContorno.toList();
    if (pontos.length < 4) return (<cv.Point2f>[], '');

    // Calcular centroide via cv.moments (fallback: média dos pontos)
    double cx = origLarg / 2.0;
    double cy = origAlt / 2.0;
    try {
      final matPts = cv.Mat.fromList(pontos.length, 1, cv.MatType.CV_32SC2, pontos.expand((p) => [p.x, p.y]).toList());
      final momentos = cv.moments(matPts);
      matPts.dispose();
      if (momentos.m00 > 1e-5) {
        cx = momentos.m10 / momentos.m00;
        cy = momentos.m01 / momentos.m00;
      } else if (pontos.isNotEmpty) {
        double sx = 0.0, sy = 0.0;
        for (final pt in pontos) {
          sx += pt.x;
          sy += pt.y;
        }
        cx = sx / pontos.length;
        cy = sy / pontos.length;
      }
    } catch (_) {
      if (pontos.isNotEmpty) {
        double sx = 0.0, sy = 0.0;
        for (final pt in pontos) {
          sx += pt.x;
          sy += pt.y;
        }
        cx = sx / pontos.length;
        cy = sy / pontos.length;
      }
    }

    final double perimetro = cv.arcLength(maiorContorno, true);
    final double limiarInlier = (perimetro * 0.004).clamp(3.0, 8.0);
    final double limiarRemocao = limiarInlier * 1.65;

    // Amostragem densa do contorno
    final List<math.Point<double>> pontosDensos = [];
    for (int i = 0; i < pontos.length; i++) {
      final p1 = pontos[i];
      final p2 = pontos[(i + 1) % pontos.length];
      final double dx = (p2.x - p1.x).toDouble();
      final double dy = (p2.y - p1.y).toDouble();
      final double dist = math.sqrt(dx * dx + dy * dy);
      final int passos = math.max(2, (dist / 2.0).floor());
      for (int k = 0; k < passos; k++) {
        final double fracao = k / passos.toDouble();
        pontosDensos.add(math.Point<double>(
          p1.x + dx * fracao,
          p1.y + dy * fracao,
        ));
      }
    }

    final int totalPontos = pontosDensos.length;
    if (totalPontos < 40) return (<cv.Point2f>[], '');

    final int minimoRestantes = math.max(12, (0.05 * totalPontos).floor());

    // Injetar segmentos poligonais determinísticos de approxPolyDP como hipóteses no RANSAC
    final aproxPoli = cv.approxPolyDP(maiorContorno, 0.008 * perimetro, true);
    final ptsPoli = aproxPoli.toList();
    aproxPoli.dispose();

    final List<(math.Point<double>, math.Point<double>)> segmentosPoligono = [];
    if (ptsPoli.length >= 2) {
      final int nPoli = ptsPoli.length;
      for (int i = 0; i < nPoli; i++) {
        final pA = ptsPoli[i];
        final pB = ptsPoli[(i + 1) % nPoli];
        final double dx = (pB.x - pA.x).toDouble();
        final double dy = (pB.y - pA.y).toDouble();
        if (dx * dx + dy * dy >= 100.0) { // dist >= 10.0
          segmentosPoligono.add((
            math.Point<double>(pA.x.toDouble(), pA.y.toDouble()),
            math.Point<double>(pB.x.toDouble(), pB.y.toDouble()),
          ));
        }
      }
    }

    List<_RetaCandidata> extrairRetasPeeling(int qtdAlvo, bool exigirSeparacaoAngular) {
      final List<math.Point<double>> restantesLoc = List<math.Point<double>>.from(pontosDensos);
      final rngLoc = math.Random(42);
      final List<_RetaCandidata> extraidas = [];

      for (int it = 0; it < qtdAlvo; it++) {
        if (restantesLoc.length < minimoRestantes) break;

        int maxInliers = 0;
        List<math.Point<double>> melhoresInliers = [];
        double melhorPontuacao = -1.0;

        void testarPar(math.Point<double> p1, math.Point<double> p2) {
          final double dx = p2.x - p1.x;
          final double dy = p2.y - p1.y;
          final double distSq = dx * dx + dy * dy;
          if (distSq < 100.0) return; // dist < 10.0

          final double dist = math.sqrt(distSq);
          final double dirX = dx / dist;
          final double dirY = dy / dist;

          double normX = -dirY;
          double normY = dirX;

          final double meioX = (p1.x + p2.x) / 2.0;
          final double meioY = (p1.y + p2.y) / 2.0;
          final double vetorCx = meioX - cx;
          final double vetorCy = meioY - cy;
          if ((vetorCx * normX + vetorCy * normY) < 0) {
            normX = -normX;
            normY = -normY;
          }

          final double angN = math.atan2(normY, normX);
          double angNDeg = angN * 180.0 / math.pi;
          if (angNDeg < 0) angNDeg += 360.0;

          if (exigirSeparacaoAngular) {
            bool rejeitar = false;
            for (final ex in extraidas) {
              double diff = (ex.angNormal - angNDeg).abs();
              if (diff > 180.0) diff = 360.0 - diff;
              if (diff < 45.0) {
                rejeitar = true;
                break;
              }
            }
            if (rejeitar) return;
          }

          int qtdIn = 0;
          List<math.Point<double>> inliersAtual = [];
          for (final pt in restantesLoc) {
            final double perpDist = ((pt.x - p1.x) * normX + (pt.y - p1.y) * normY).abs();
            if (perpDist <= limiarInlier) {
              qtdIn++;
              inliersAtual.add(pt);
            }
          }

          if (qtdIn < 10) return;

          double pontuacaoR = qtdIn.toDouble();
          if (exigirSeparacaoAngular && extraidas.isNotEmpty) {
            double difRef = (extraidas.first.angNormal - angNDeg).abs();
            if (difRef > 180.0) difRef = 360.0 - difRef;
            if (math.min((difRef - 90.0).abs(), (difRef - 180.0).abs()) < 25.0) {
              pontuacaoR *= 1.15;
            }
          }

          if (pontuacaoR > melhorPontuacao) {
            melhorPontuacao = pontuacaoR;
            maxInliers = qtdIn;
            melhoresInliers = inliersAtual;
          }
        }

        for (int tent = 0; tent < 350; tent++) {
          final idx1 = rngLoc.nextInt(restantesLoc.length);
          int idx2 = rngLoc.nextInt(restantesLoc.length);
          while (idx1 == idx2) {
            idx2 = rngLoc.nextInt(restantesLoc.length);
          }
          testarPar(restantesLoc[idx1], restantesLoc[idx2]);
        }

        for (final seg in segmentosPoligono) {
          testarPar(seg.$1, seg.$2);
        }

        if (melhoresInliers.isEmpty) break;

        final (vxRef, vyRef, x0Ref, y0Ref) = _ajustarRetaHuberDart(melhoresInliers);

        final double lenRef = math.sqrt(vxRef * vxRef + vyRef * vyRef);
        final double dirXRef = lenRef > 0 ? vxRef / lenRef : 1.0;
        final double dirYRef = lenRef > 0 ? vyRef / lenRef : 0.0;

        double normXRef = -dirYRef;
        double normYRef = dirXRef;

        final double vcX = x0Ref - cx;
        final double vcY = y0Ref - cy;
        if ((vcX * normXRef + vcY * normYRef) < 0) {
          normXRef = -normXRef;
          normYRef = -normYRef;
        }

        final double angNRef = math.atan2(normYRef, normXRef);
        double angNRefDeg = angNRef * 180.0 / math.pi;
        if (angNRefDeg < 0) angNRefDeg += 360.0;

        int qtdInliersRef = 0;
        for (final pt in restantesLoc) {
          final double d = ((pt.x - x0Ref) * normXRef + (pt.y - y0Ref) * normYRef).abs();
          if (d <= limiarInlier) qtdInliersRef++;
        }
        qtdInliersRef = math.max(maxInliers, qtdInliersRef);

        extraidas.add(_RetaCandidata(
          vxRef, vyRef, x0Ref, y0Ref, dirXRef, dirYRef, normXRef, normYRef, angNRefDeg, qtdInliersRef,
        ));

        restantesLoc.removeWhere((pt) {
          final double d = ((pt.x - x0Ref) * normXRef + (pt.y - y0Ref) * normYRef).abs();
          return d <= limiarRemocao;
        });
      }
      return extraidas;
    }

    final candidatas = extrairRetasPeeling(8, false);
    final quartetoBaseSeparado = extrairRetasPeeling(4, true);

    // Preparar máscara reduzida para avaliação de IoU (resolução de 240px)
    final double escala = math.min(1.0, 240.0 / math.max(origLarg, origAlt));
    final int escLarg = (origLarg * escala).toInt();
    final int escAlt = (origAlt * escala).toInt();

    final mascaraMinit = cv.resize(mascaraBinaria8u, (escLarg, escAlt), interpolation: cv.INTER_NEAREST);
    final mascaraCont = mascaraMinit.isContinuous ? mascaraMinit : mascaraMinit.clone();
    final mascaraBytes = mascaraCont.data;

    int pixelsMascaraEsc = 0;
    for (int i = 0; i < mascaraBytes.length; i++) {
      if (mascaraBytes[i] > 0) pixelsMascaraEsc++;
    }

    final List<List<_RetaCandidata>> quartetosAValidar = [];
    if (candidatas.length >= 4) {
      quartetosAValidar.add(List<_RetaCandidata>.from(candidatas.sublist(0, 4)));
    }
    if (quartetoBaseSeparado.length == 4) {
      quartetosAValidar.add(List<_RetaCandidata>.from(quartetoBaseSeparado));
    }
    if (candidatas.length > 4) {
      final int n = candidatas.length;
      for (int i = 0; i < n; i++) {
        for (int j = i + 1; j < n; j++) {
          for (int k = j + 1; k < n; k++) {
            for (int l = k + 1; l < n; l++) {
              quartetosAValidar.add([candidatas[i], candidatas[j], candidatas[k], candidatas[l]]);
            }
          }
        }
      }
    }

    List<cv.Point2f> melhorQuartetoAltaCob = [];
    double maiorPontuacaoAltaCob = -1.0;

    List<cv.Point2f> melhorQuartetoPadrao = [];
    double maiorPontuacaoPadrao = -1.0;

    for (var q in quartetosAValidar) {
      final quarteto = List<_RetaCandidata>.from(q);
      quarteto.sort((a, b) => a.angNormal.compareTo(b.angNormal));

      bool angularmenteValido = true;
      for (int i = 0; i < 4; i++) {
        final r1 = quarteto[i];
        final r2 = quarteto[(i + 1) % 4];
        double diff = (r2.angNormal - r1.angNormal);
        if (diff < 0) diff += 360.0;
        if (diff < 25.0) {
          angularmenteValido = false;
          break;
        }
      }
      if (!angularmenteValido) continue;

      final List<cv.Point2f> inters = [];
      bool intersecaoValida = true;
      for (int i = 0; i < 4; i++) {
        final r1 = quarteto[i];
        final r2 = quarteto[(i + 1) % 4];
        final det = r1.vx * r2.vy - r1.vy * r2.vx;
        if (det.abs() < 1e-6) {
          intersecaoValida = false;
          break;
        }
        final double c1 = r1.vy * r1.x0 - r1.vx * r1.y0;
        final double c2 = r2.vy * r2.x0 - r2.vx * r2.y0;
        final double ix = (r1.vx * c2 - r2.vx * c1) / det;
        final double iy = (r1.vy * c2 - r2.vy * c1) / det;

        if (!ix.isFinite || !iy.isFinite ||
            ix < -0.35 * origLarg || ix > 1.35 * origLarg ||
            iy < -0.35 * origAlt || iy > 1.35 * origAlt) {
          intersecaoValida = false;
          break;
        }
        inters.add(cv.Point2f(ix, iy));
      }
      if (!intersecaoValida || inters.length != 4) continue;

      final ordInters = _ordenarVertices(inters);

      bool convexoEValido = true;
      final List<double> lados = [];
      for (int i = 0; i < 4; i++) {
        final pt1 = ordInters[i];
        final pt2 = ordInters[(i + 1) % 4];

        final dx1 = pt2.x - pt1.x;
        final dy1 = pt2.y - pt1.y;

        final dist = math.sqrt(dx1 * dx1 + dy1 * dy1);
        if (dist < 15.0) {
          convexoEValido = false;
          break;
        }
        lados.add(dist);
      }
      if (!convexoEValido) continue;

      // Checagem de convexidade estrita via soma de sinais dos produtos vetoriais
      int signSum = 0;
      for (int i = 0; i < 4; i++) {
        final pt1 = ordInters[i];
        final pt2 = ordInters[(i + 1) % 4];
        final pt3 = ordInters[(i + 2) % 4];
        final dx1 = pt2.x - pt1.x;
        final dy1 = pt2.y - pt1.y;
        final dx2 = pt3.x - pt2.x;
        final dy2 = pt3.y - pt2.y;
        final cross = dx1 * dy2 - dy1 * dx2;
        signSum += cross > 0 ? 1 : (cross < 0 ? -1 : 0);
      }
      if (signSum.abs() != 4) continue;

      // Ângulos
      final List<double> angulosLados = [];
      for (int i = 0; i < 4; i++) {
        final pt1 = ordInters[i];
        final pt2 = ordInters[(i + 1) % 4];
        angulosLados.add(math.atan2(pt2.y - pt1.y, pt2.x - pt1.x) * 180.0 / math.pi);
      }

      double difLado02 = (angulosLados[0] - angulosLados[2]).abs();
      if (difLado02 > 180.0) difLado02 = 360.0 - difLado02;
      difLado02 = (difLado02 - 180.0).abs();

      double difLado13 = (angulosLados[1] - angulosLados[3]).abs();
      if (difLado13 > 180.0) difLado13 = 360.0 - difLado13;
      difLado13 = (difLado13 - 180.0).abs();

      if (difLado02 > 42.0 || difLado13 > 42.0) continue;

      bool anguloInternoInvalido = false;
      for (int i = 0; i < 4; i++) {
        final a1 = angulosLados[i];
        final a2 = angulosLados[(i + 1) % 4];
        double diff = (a2 - a1).abs();
        if (diff > 180.0) diff = 360.0 - diff;
        diff = 180.0 - diff; // Ângulo interno
        if (diff < 48.0 || diff > 132.0) {
          anguloInternoInvalido = true;
          break;
        }
      }
      if (anguloInternoInvalido) continue;

      // Área
      final areaQuad = 0.5 * ((ordInters[0].x * ordInters[1].y - ordInters[1].x * ordInters[0].y) +
                              (ordInters[1].x * ordInters[2].y - ordInters[2].x * ordInters[1].y) +
                              (ordInters[2].x * ordInters[3].y - ordInters[3].x * ordInters[2].y) +
                              (ordInters[3].x * ordInters[0].y - ordInters[0].x * ordInters[3].y)).abs();
      final double areaMascaraOrig = pixelsMascaraEsc / (escala * escala);
      if (areaMascaraOrig > 0) {
        final razao = areaQuad / areaMascaraOrig;
        if (razao < 0.85 || razao > 2.2) continue;
      }

      // Rasterização e IoU em Dart puro
      final List<math.Point<double>> quadEsc = ordInters
          .map((pt) => math.Point<double>(pt.x * escala, pt.y * escala))
          .toList();

      int pixelsIntersecao = 0;
      int pixelsUniao = 0;

      for (int py = 0; py < escAlt; py++) {
        final double yP = py + 0.5;
        final int rowOffset = py * escLarg;
        for (int px = 0; px < escLarg; px++) {
          final double xP = px + 0.5;
          final bool emMascara = mascaraBytes[rowOffset + px] > 0;

          bool dentro = true;
          int sinalBase = 0;
          for (int i = 0; i < 4; i++) {
            final p1 = quadEsc[i];
            final p2 = quadEsc[(i + 1) % 4];
            final double cross = (p2.x - p1.x) * (yP - p1.y) - (p2.y - p1.y) * (xP - p1.x);
            if (cross.abs() < 1e-9) continue;
            final int s = cross > 0 ? 1 : -1;
            if (sinalBase == 0) {
              sinalBase = s;
            } else if (s != sinalBase) {
              dentro = false;
              break;
            }
          }

          if (dentro && emMascara) {
            pixelsIntersecao++;
          }
          if (dentro || emMascara) {
            pixelsUniao++;
          }
        }
      }

      final double coberturaReal = pixelsMascaraEsc > 0 ? (pixelsIntersecao / pixelsMascaraEsc) * 100.0 : 0.0;
      if (coberturaReal < 95.0) continue;

      final double iouQuad = pixelsUniao > 0 ? pixelsIntersecao / pixelsUniao : 0.0;
      int somaInliersQuarteto = 0;
      for (final r in quarteto) {
        somaInliersQuarteto += r.qtdInliers;
      }

      final double somaInliersNorm = somaInliersQuarteto / totalPontos;
      final double desvioOpostosMedio = 0.5 * (difLado02 + difLado13);
      final double consistenciaAngular = math.max(0.0, 1.0 - (desvioOpostosMedio / 45.0));

      final double pontuacao = 0.50 * iouQuad + 0.35 * somaInliersNorm + 0.15 * consistenciaAngular;

      if (coberturaReal >= 97.5) {
        if (pontuacao > maiorPontuacaoAltaCob) {
          maiorPontuacaoAltaCob = pontuacao;
          melhorQuartetoAltaCob = ordInters;
        }
      }

      if (pontuacao > maiorPontuacaoPadrao) {
        maiorPontuacaoPadrao = pontuacao;
        melhorQuartetoPadrao = ordInters;
      }
    }

    mascaraMinit.dispose();
    if (mascaraCont != mascaraMinit) {
      mascaraCont.dispose();
    }

    if (melhorQuartetoAltaCob.isNotEmpty) {
      return (melhorQuartetoAltaCob, 'RansacPeelingProjetivo');
    }
    if (melhorQuartetoPadrao.isNotEmpty) {
      return (melhorQuartetoPadrao, 'RansacPeelingProjetivo');
    }

    // Se não validou nenhum, mas temos quartetoBaseSeparado e precisamos de fallback final
    if (quartetoBaseSeparado.length == 4) {
      final qBase = List<_RetaCandidata>.from(quartetoBaseSeparado);
      qBase.sort((a, b) => a.angNormal.compareTo(b.angNormal));
      final List<cv.Point2f> intersFallback = [];
      bool intersecaoValida = true;
      for (int i = 0; i < 4; i++) {
        final r1 = qBase[i];
        final r2 = qBase[(i + 1) % 4];
        final det = r1.vx * r2.vy - r1.vy * r2.vx;
        if (det.abs() < 1e-6) {
          intersecaoValida = false;
          break;
        }
        final double c1 = r1.vy * r1.x0 - r1.vx * r1.y0;
        final double c2 = r2.vy * r2.x0 - r2.vx * r2.y0;
        final double ix = (r1.vx * c2 - r2.vx * c1) / det;
        final double iy = (r1.vy * c2 - r2.vy * c1) / det;
        intersFallback.add(cv.Point2f(ix, iy));
      }
      if (intersecaoValida && intersFallback.length == 4) {
        return (_ordenarVertices(intersFallback), 'RansacSequencialFallback');
      }
    }
    return (<cv.Point2f>[], '');
  }

  /// Redimensiona a foto original para a dimensão do detector e gera o tensor Float32List NCHW normalizado.
  Float32List preprocessarImagemDetector(
    cv.Mat matOriginal, {
    int dimensaoDetector = 564,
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
    required List<double> mascaraFlatten,
    required int dimensaoMascara,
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
    if (mascaraFlatten.length == dimensaoMascara * dimensaoMascara) {
      try {
        final mascaraMat = cv.Mat.create(
          rows: dimensaoMascara,
          cols: dimensaoMascara,
          type: cv.MatType.CV_32FC1,
        );
        for (int r = 0; r < dimensaoMascara; r++) {
          for (int c = 0; c < dimensaoMascara; c++) {
            mascaraMat.set<double>(r, c, mascaraFlatten[r * dimensaoMascara + c]);
          }
        }
        final mascaraLogitsRedim = cv.resize(
          mascaraMat,
          (origLarg, origAlt),
          interpolation: cv.INTER_LINEAR,
        );
        final mascaraBinaria = cv.threshold(
          mascaraLogitsRedim,
          0.0,
          255.0,
          cv.THRESH_BINARY,
        ).$2;
        final mascaraResized = mascaraBinaria.convertTo(cv.MatType.CV_8UC1);

        mascaraMat.dispose();
        mascaraLogitsRedim.dispose();
        mascaraBinaria.dispose();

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

        mascaraResized.dispose();
        mascaraVerde.dispose();
        matOverlaid.dispose();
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

  /// Processa a máscara do detector, ajusta as 4 bordas com Huber e aplica a homografia top-down.
  Future<ResultadoHomografia> extrairETransformarTabuleiro({
    required cv.Mat matOriginal,
    required List<double> mascaraFlatten,
    required int dimensaoMascara,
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

    List<cv.Point>? pontosContornoPrincipal;

    if (mascaraFlatten.length == dimensaoMascara * dimensaoMascara) {
      try {
        final mascaraMat = cv.Mat.create(
          rows: dimensaoMascara,
          cols: dimensaoMascara,
          type: cv.MatType.CV_32FC1,
        );

        for (int r = 0; r < dimensaoMascara; r++) {
          for (int c = 0; c < dimensaoMascara; c++) {
            mascaraMat.set<double>(r, c, mascaraFlatten[r * dimensaoMascara + c]);
          }
        }

        final mascaraLogitsRedim = cv.resize(
          mascaraMat,
          (origLarg, origAlt),
          interpolation: cv.INTER_LINEAR,
        );

        final mascaraBinaria = cv.threshold(
          mascaraLogitsRedim,
          0.0,
          255.0,
          cv.THRESH_BINARY,
        ).$2;
        final mascaraRedimensionada = mascaraBinaria.convertTo(cv.MatType.CV_8UC1);

        mascaraMat.dispose();
        mascaraLogitsRedim.dispose();
        mascaraBinaria.dispose();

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
          
          pontosContornoPrincipal = pontosContorno;

          try {
            // 1. RANSAC Peeling Projetivo
            final resRansac = _extrairVerticesRansacPeelingProjetivo(
              maiorContorno,
              mascaraRedimensionada,
              origLarg,
              origAlt,
            );

            if (resRansac.$1.length == 4) {
              vertices = resRansac.$1;
              metodoUsado = resRansac.$2;
            } else {
              throw Exception('RANSAC não encontrou 4 vértices');
            }
          } catch (e) {
            // 2. Fallback: Busca binária no cv.approxPolyDP
            final double perimetro = cv.arcLength(maiorContorno, true);
            double low = 0.001 * perimetro;
            double high = 0.20 * perimetro;
            List<cv.Point2f> verticesPoligonais = [];

            for (int iter = 0; iter < 30; iter++) {
              final double mid = (low + high) / 2.0;
              final approx = cv.approxPolyDP(maiorContorno, mid, true);
              final approxList = approx.toList();
              if (approxList.length == 4) {
                verticesPoligonais = approxList
                    .map((pt) => cv.Point2f(pt.x.toDouble(), pt.y.toDouble()))
                    .toList();
                metodoUsado = 'BuscaBinariaApproxPolyDP';
                break;
              } else if (approxList.length > 4) {
                low = mid;
              } else {
                high = mid;
              }
            }

            if (verticesPoligonais.length == 4) {
              vertices = _ordenarVertices(verticesPoligonais);
            } else {
              // 3. Fallback Final: Envolvente convexa + Poda iterativa do vértice de menor área triangular
              final hullVec = cv.convexHull(maiorContorno);
              final hullPts = hullVec.toList();

              if (hullPts.length >= 4) {
                final ptsPodados = _podarVerticesTriangulares(hullPts);
                if (ptsPodados.length == 4) {
                  vertices = _ordenarVertices(ptsPodados);
                  metodoUsado = 'EnvolventeConvexaPodaTriangular';
                } else {
                  final minRect = cv.minAreaRect(maiorContorno);
                  vertices = _ordenarVertices(cv.boxPoints(minRect).toList());
                  metodoUsado = 'MinAreaRect';
                }
              } else {
                final minRect = cv.minAreaRect(maiorContorno);
                vertices = _ordenarVertices(cv.boxPoints(minRect).toList());
                metodoUsado = 'MinAreaRect';
              }
            }
          }

          mascaraRedimensionada.dispose();
        }
      } catch (e) {
        // Falha no pipeline da máscara. Mantém CaixaDelimitadoraDefault e não falha.
      }
    }

    if (modoDepuracao) {
      final matCantosDebug = matOriginal.clone();

      if (pontosContornoPrincipal != null && pontosContornoPrincipal.isNotEmpty) {
        final pts = pontosContornoPrincipal;
        final int n = pts.length;
        final corMagenta = cv.Scalar(255, 0, 255, 0);
        for (int i = 0; i < n; i++) {
          final p1 = pts[i];
          final p2 = pts[(i + 1) % n];
          cv.line(
            matCantosDebug,
            cv.Point(p1.x, p1.y),
            cv.Point(p2.x, p2.y),
            corMagenta,
            thickness: 2,
          );
        }
      }

      if (vertices.length == 4) {
        // Quadrilátero conectando os 4 vértices em ciano espessura 3
        for (int i = 0; i < 4; i++) {
          final pt1 = vertices[i];
          final pt2 = vertices[(i + 1) % 4];
          cv.line(
            matCantosDebug,
            cv.Point(pt1.x.toInt(), pt1.y.toInt()),
            cv.Point(pt2.x.toInt(), pt2.y.toInt()),
            cv.Scalar(255, 255, 0, 0),
            thickness: 3,
          );
        }

        final rotulosCantos = ['0: sup-esq', '1: sup-dir', '2: inf-dir', '3: inf-esq'];

        for (int i = 0; i < 4; i++) {
          final pt = vertices[i];
          final center = cv.Point(pt.x.toInt(), pt.y.toInt());
          
          // Círculo preenchido vermelho raio 8
          cv.circle(
            matCantosDebug,
            center,
            8,
            cv.Scalar(0, 0, 255, 0),
            thickness: -1,
          );
          
          // Contorno branco raio 10 espessura 2
          cv.circle(
            matCantosDebug,
            center,
            10,
            cv.Scalar(255, 255, 255, 0),
            thickness: 2,
          );
          
          final textPosX = (pt.x + 15).toInt().clamp(5, origLarg - 120);
          final textPosY = (pt.y + 10).toInt().clamp(20, origAlt - 10);
          
          cv.putText(
            matCantosDebug,
            rotulosCantos[i],
            cv.Point(textPosX, textPosY),
            cv.FONT_HERSHEY_SIMPLEX,
            1.0,
            cv.Scalar(255, 255, 255, 0),
            thickness: 2,
          );
        }
      }

      final int ts = DateTime.now().millisecondsSinceEpoch;
      caminhoDebugCantos = '$diretorioTemporario/depuracao_etapa2_cantos_$ts.jpg';
      cv.imwrite(caminhoDebugCantos, matCantosDebug);
      matCantosDebug.dispose();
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
      flags: cv.INTER_CUBIC,
    );

    // Usa a preliminar 980x980 para estimar N linhas e N colunas
    final (linhasGrade, colunasGrade) = _estimarDimensaoGrade(matRetificadaPreliminar);
    matRetificadaPreliminar.dispose();
    matHomografiaPreliminar.dispose();

    // Agora aplica a Homografia Final baseada na dimensão detectada
    final double largFinal = colunasGrade * 200.0;
    final double altFinal = linhasGrade * 200.0;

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
      flags: cv.INTER_CUBIC,
    );

    srcMat.dispose();
    dstMat.dispose();
    dstMatFinal.dispose();
    matHomografiaFinal.dispose();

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
      linhas: linhasGrade,
      colunas: colunasGrade,
    );
  }

  Float64List _calcularPerfilVincos(
    cv.Mat imagemRetificada, {
    required bool eixoVertical,
  }) {
    final int rows = imagemRetificada.rows;
    final int cols = imagemRetificada.cols;

    final cinza = cv.cvtColor(imagemRetificada, cv.COLOR_BGR2GRAY);
    final lab = cv.cvtColor(imagemRetificada, cv.COLOR_BGR2Lab);

    final canais = cv.split(lab);
    final canalL = canais[0].clone();
    canais.dispose();
    lab.dispose();

    final cinzaSuav = cv.gaussianBlur(cinza, (3, 3), 0);
    final lSuav = cv.gaussianBlur(canalL, (3, 3), 0);
    cinza.dispose();
    canalL.dispose();

    cv.Mat sobelCinza;
    cv.Mat sobelL;
    cv.Mat kernel;

    if (eixoVertical) {
      sobelCinza = cv.sobel(cinzaSuav, cv.MatType.CV_32FC1.value, 0, 1, ksize: 3);
      sobelL = cv.sobel(lSuav, cv.MatType.CV_32FC1.value, 0, 1, ksize: 3);
      kernel = cv.getStructuringElement(cv.MORPH_RECT, (1, 5));
    } else {
      sobelCinza = cv.sobel(cinzaSuav, cv.MatType.CV_32FC1.value, 1, 0, ksize: 3);
      sobelL = cv.sobel(lSuav, cv.MatType.CV_32FC1.value, 1, 0, ksize: 3);
      kernel = cv.getStructuringElement(cv.MORPH_RECT, (5, 1));
    }

    final bhCinzaMat = cv.morphologyEx(cinzaSuav, cv.MORPH_BLACKHAT, kernel);
    final bhLMat = cv.morphologyEx(lSuav, cv.MORPH_BLACKHAT, kernel);

    final bhCinza = bhCinzaMat.convertTo(cv.MatType.CV_32FC1);
    final bhL = bhLMat.convertTo(cv.MatType.CV_32FC1);

    cinzaSuav.dispose();
    lSuav.dispose();
    kernel.dispose();
    bhCinzaMat.dispose();
    bhLMat.dispose();

    final scCont = sobelCinza.isContinuous ? sobelCinza : sobelCinza.clone();
    final slCont = sobelL.isContinuous ? sobelL : sobelL.clone();
    final bhcCont = bhCinza.isContinuous ? bhCinza : bhCinza.clone();
    final bhlCont = bhL.isContinuous ? bhL : bhL.clone();

    final int totalPixels = rows * cols;
    final Float32List dataSobelCinza = scCont.data.buffer.asFloat32List(scCont.data.offsetInBytes, totalPixels);
    final Float32List dataSobelL = slCont.data.buffer.asFloat32List(slCont.data.offsetInBytes, totalPixels);
    final Float32List dataBhCinza = bhcCont.data.buffer.asFloat32List(bhcCont.data.offsetInBytes, totalPixels);
    final Float32List dataBhL = bhlCont.data.buffer.asFloat32List(bhlCont.data.offsetInBytes, totalPixels);

    final Float32List sinalA = Float32List(totalPixels);
    final Float32List sinalB = Float32List(totalPixels);

    for (int i = 0; i < totalPixels; i++) {
      sinalA[i] = 0.5 * dataSobelCinza[i].abs() + 0.5 * dataSobelL[i].abs();
      sinalB[i] = 0.5 * dataBhCinza[i].abs() + 0.5 * dataBhL[i].abs();
    }

    sobelCinza.dispose();
    sobelL.dispose();
    bhCinza.dispose();
    bhL.dispose();
    if (scCont != sobelCinza) scCont.dispose();
    if (slCont != sobelL) slCont.dispose();
    if (bhcCont != bhCinza) bhcCont.dispose();
    if (bhlCont != bhL) bhlCont.dispose();

    final double escalaA = _percentil95(sinalA) + 1e-6;
    final double escalaB = _percentil95(sinalB) + 1e-6;

    final Float32List mapa2d = Float32List(totalPixels);
    for (int i = 0; i < totalPixels; i++) {
      mapa2d[i] = 0.55 * (sinalA[i] / escalaA) + 0.45 * (sinalB[i] / escalaB);
    }

    final int larguraTransversal = eixoVertical ? cols : rows;
    final int comprimentoEixo = eixoVertical ? rows : cols;

    final int numFatias = math.min(20, math.max(4, larguraTransversal ~/ 20));
    final List<int> fatias = List.generate(
      numFatias + 1,
      (k) => (k * larguraTransversal / numFatias).floor(),
    );

    final List<List<double>> mediasFatias = List.generate(
      comprimentoEixo,
      (_) => List.filled(numFatias, 0.0),
    );

    for (int pos = 0; pos < comprimentoEixo; pos++) {
      for (int idx = 0; idx < numFatias; idx++) {
        final int tStart = fatias[idx];
        final int tEnd = fatias[idx + 1];
        double soma = 0.0;
        int qtd = 0;
        for (int t = tStart; t < tEnd; t++) {
          final int pixelIdx = eixoVertical ? (pos * cols + t) : (t * cols + pos);
          soma += mapa2d[pixelIdx];
          qtd++;
        }
        mediasFatias[pos][idx] = qtd > 0 ? (soma / qtd) : 0.0;
      }
    }

    final List<double> todasMedias = [];
    for (int pos = 0; pos < comprimentoEixo; pos++) {
      todasMedias.addAll(mediasFatias[pos]);
    }
    todasMedias.sort();
    final double medianaLocal = _calcularMediana(todasMedias);

    final Float64List perfilBruto = Float64List(comprimentoEixo);
    for (int pos = 0; pos < comprimentoEixo; pos++) {
      final List<double> fatiasPos = List<double>.from(mediasFatias[pos]);

      int acimaMediana = 0;
      for (final v in fatiasPos) {
        if (v > medianaLocal) {
          acimaMediana++;
        }
      }
      final double taxaContinuidade = acimaMediana / numFatias;

      fatiasPos.sort();
      final int corteApara = math.max(1, (numFatias * 0.15).floor());
      double mediaAparada;

      if (numFatias - 2 * corteApara >= 1) {
        double somaAparada = 0.0;
        int qtdAparada = 0;
        for (int i = corteApara; i < numFatias - corteApara; i++) {
          somaAparada += fatiasPos[i];
          qtdAparada++;
        }
        mediaAparada = somaAparada / qtdAparada;
      } else {
        double somaTudo = 0.0;
        for (final v in fatiasPos) {
          somaTudo += v;
        }
        mediaAparada = somaTudo / numFatias;
      }

      perfilBruto[pos] = mediaAparada * taxaContinuidade;
    }

    final Float64List perfil = Float64List(comprimentoEixo);
    const int tamanhoKernel1D = 41;
    const int raioKernel = 20;
    const double sigma1D = 6.5;

    final Float64List kernel1D = Float64List(tamanhoKernel1D);
    double somaKernel = 0.0;
    for (int i = -raioKernel; i <= raioKernel; i++) {
      final double val = math.exp(-(i * i) / (2.0 * sigma1D * sigma1D));
      kernel1D[i + raioKernel] = val;
      somaKernel += val;
    }
    for (int i = 0; i < tamanhoKernel1D; i++) {
      kernel1D[i] /= somaKernel;
    }

    for (int pos = 0; pos < comprimentoEixo; pos++) {
      double tendenciaPos = 0.0;
      for (int i = -raioKernel; i <= raioKernel; i++) {
        int idx = pos + i;
        if (idx < 0) {
          idx = -idx;
        } else if (idx >= comprimentoEixo) {
          idx = 2 * (comprimentoEixo - 1) - idx;
        }
        final int idxRefletido = idx.clamp(0, comprimentoEixo - 1);
        tendenciaPos += perfilBruto[idxRefletido] * kernel1D[i + raioKernel];
      }
      perfil[pos] = math.max(0.0, perfilBruto[pos] - tendenciaPos);
    }

    return perfil;
  }

  double _percentil95(Float32List sinal) {
    final int total = sinal.length;
    if (total == 0) return 1.0;
    final List<double> amostras = [];
    for (int i = 0; i < total; i += 4) {
      amostras.add(sinal[i].toDouble());
    }
    if (amostras.isEmpty) return 1.0;
    amostras.sort();
    final int idx = (amostras.length * 0.95).floor().clamp(0, amostras.length - 1);
    return amostras[idx];
  }

  double _calcularMediana(List<double> lista) {
    if (lista.isEmpty) return 0.0;
    final int n = lista.length;
    if (n % 2 == 1) {
      return lista[n ~/ 2];
    } else {
      return (lista[n ~/ 2 - 1] + lista[n ~/ 2]) / 2.0;
    }
  }

  (int, int) _estimarDimensaoGrade(cv.Mat matRetificadaPreliminar) {
    final perfilY = _calcularPerfilVincos(matRetificadaPreliminar, eixoVertical: true);
    final perfilX = _calcularPerfilVincos(matRetificadaPreliminar, eixoVertical: false);

    Map<int, double> pontuarCandidatos(Float64List perfil, int tamanhoEixo) {
      final int janelaPico = math.max(3, (tamanhoEixo * 0.030).floor());
      final int janelaVale = math.max(3, (tamanhoEixo * 0.025).floor());

      final Map<int, double> pontuacoes = {};

      for (final n in [5, 6, 7]) {
        final double passo = tamanhoEixo / n;
        final List<double> proeminencias = [];

        for (int k = 1; k < n; k++) {
          final int posPico = (k * passo).round();
          final int picoStart = (posPico - janelaPico).clamp(0, tamanhoEixo - 1);
          final int picoEnd = (posPico + janelaPico).clamp(0, tamanhoEixo - 1);

          double maxPico = -1.0;
          for (int idx = picoStart; idx <= picoEnd; idx++) {
            if (perfil[idx] > maxPico) {
              maxPico = perfil[idx];
            }
          }
          if (maxPico < 0) maxPico = 0.0;

          final int posValeEsq = ((k - 0.5) * passo).round();
          final int vEsqStart = (posValeEsq - janelaVale).clamp(0, tamanhoEixo - 1);
          final int vEsqEnd = (posValeEsq + janelaVale).clamp(0, tamanhoEixo - 1);

          double somaVEsq = 0.0;
          int qtdVEsq = 0;
          for (int idx = vEsqStart; idx <= vEsqEnd; idx++) {
            somaVEsq += perfil[idx];
            qtdVEsq++;
          }
          final double meanVEsq = qtdVEsq > 0 ? (somaVEsq / qtdVEsq) : 0.0;

          final int posValeDir = ((k + 0.5) * passo).round();
          final int vDirStart = (posValeDir - janelaVale).clamp(0, tamanhoEixo - 1);
          final int vDirEnd = (posValeDir + janelaVale).clamp(0, tamanhoEixo - 1);

          double somaVDir = 0.0;
          int qtdVDir = 0;
          for (int idx = vDirStart; idx <= vDirEnd; idx++) {
            somaVDir += perfil[idx];
            qtdVDir++;
          }
          final double meanVDir = qtdVDir > 0 ? (somaVDir / qtdVDir) : 0.0;

          final double proeminencia = math.max(0.0, maxPico - 0.5 * (meanVEsq + meanVDir));
          proeminencias.add(proeminencia);
        }

        proeminencias.sort();
        pontuacoes[n] = _calcularMediana(proeminencias);
      }

      double maxPont = 0.0;
      for (final v in pontuacoes.values) {
        if (v > maxPont) maxPont = v;
      }
      if (maxPont > 0) {
        for (final n in [5, 6, 7]) {
          pontuacoes[n] = pontuacoes[n]! / maxPont;
        }
      }

      return pontuacoes;
    }

    final pontuacaoY = pontuarCandidatos(perfilY, matRetificadaPreliminar.rows);
    final pontuacaoX = pontuarCandidatos(perfilX, matRetificadaPreliminar.cols);

    int melhorQuadrado = 5;
    double maiorSomaQuadrado = -1.0;
    for (final n in [5, 6, 7]) {
      final double soma = (pontuacaoY[n] ?? 0.0) + (pontuacaoX[n] ?? 0.0);
      if (soma > maiorSomaQuadrado) {
        maiorSomaQuadrado = soma;
        melhorQuadrado = n;
      }
    }

    (int, int) melhorRetangular = (5, 6);
    double maiorSomaRetangular = -1.0;
    for (final lin in [5, 6, 7]) {
      for (final col in [5, 6, 7]) {
        if (lin == col) continue;
        final double soma = (pontuacaoY[lin] ?? 0.0) + (pontuacaoX[col] ?? 0.0);
        if (soma > maiorSomaRetangular) {
          maiorSomaRetangular = soma;
          melhorRetangular = (lin, col);
        }
      }
    }

    if (maiorSomaRetangular > maiorSomaQuadrado * 1.18) {
      return melhorRetangular;
    } else {
      return (melhorQuadrado, melhorQuadrado);
    }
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

    final int linhas = linhasMapeadas ?? 5;
    final int colunas = colunasMapeadas ?? 5;
    final int totalCelulas = linhas * colunas;

    final (cortesY, cortesX) = _calcularLinhasCorteAjustadas(matRetificada, linhas, colunas);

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
        const int margemInterna = 4;

        final int x1 = (cortesX[c].round() + margemInterna).clamp(0, largRet - 1);
        final int x2 = (cortesX[c + 1].round() - margemInterna).clamp(x1 + 1, largRet);
        final int y1 = (cortesY[l].round() + margemInterna).clamp(0, altRet - 1);
        final int y2 = (cortesY[l + 1].round() - margemInterna).clamp(y1 + 1, altRet);

        final int x = x1;
        final int y = y1;
        final int w = x2 - x1;
        final int h = y2 - y1;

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

        matCropBgr.dispose();
        matCropRgb.dispose();
        matResized.dispose();
        if (matCont != matResized) {
          matCont.dispose();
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
      matGradeDebug.dispose();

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
          matSingleCel.dispose();
        }

        final int tsMos = DateTime.now().millisecondsSinceEpoch;
        caminhoAmostraCelulasDebug = '$diretorioTemporario/depuracao_etapa3_amostra_celulas_$tsMos.jpg';
        cv.imwrite(caminhoAmostraCelulasDebug, matMosaico);
        matMosaico.dispose();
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
            matSinglePlane.dispose();
          }

          final int tsCam = DateTime.now().millisecondsSinceEpoch;
          final String pathCam = '$diretorioTemporario/depuracao_etapa3_camada${cIdx}_$tsCam.jpg';
          cv.imwrite(pathCam, matCamada);
          matCamada.dispose();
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

  List<double> _ajustarCortesEixo(
    Float64List perfil,
    int tamanhoEixo,
    int divisoes,
  ) {
    final double passo = tamanhoEixo / divisoes;
    final int janela = math.max(5, (tamanhoEixo * 0.05).round());

    final List<double?> posicoes = List.filled(divisoes + 1, null);
    posicoes[0] = 0.0;
    posicoes[divisoes] = tamanhoEixo.toDouble();

    for (int k = 1; k < divisoes; k++) {
      final double posTeorica = k * passo;
      final int winStart = (posTeorica - janela).round().clamp(1, tamanhoEixo - 1);
      final int winEnd = (posTeorica + janela).round().clamp(1, tamanhoEixo - 1);

      double somaJanela = 0.0;
      int qtdJanela = 0;
      double valorPico = -1.0;
      int posPico = winStart;

      for (int idx = winStart; idx <= winEnd; idx++) {
        final double val = perfil[idx];
        somaJanela += val;
        qtdJanela++;
        if (val > valorPico) {
          valorPico = val;
          posPico = idx;
        }
      }

      final double mediaJanela = qtdJanela > 0 ? (somaJanela / qtdJanela) : 0.0;

      if (valorPico > 0 && valorPico >= 1.35 * mediaJanela) {
        posicoes[k] = posPico.toDouble();
      } else {
        posicoes[k] = null;
      }
    }

    for (int k = 1; k < divisoes; k++) {
      if (posicoes[k] == null) {
        int idxEsq = k - 1;
        while (idxEsq >= 0 && posicoes[idxEsq] == null) {
          idxEsq--;
        }
        int idxDir = k + 1;
        while (idxDir <= divisoes && posicoes[idxDir] == null) {
          idxDir++;
        }
        final double valEsq = posicoes[idxEsq]!;
        final double valDir = posicoes[idxDir]!;
        final double fracao = (k - idxEsq) / (idxDir - idxEsq);
        posicoes[k] = valEsq + fracao * (valDir - valEsq);
      }
    }

    final List<double> cortes = posicoes.map((e) => e!).toList();
    cortes[0] = 0.0;
    cortes[divisoes] = tamanhoEixo.toDouble();

    final double espacamentoMinimo = math.max(10.0, passo * 0.45);
    for (int k = 1; k < divisoes; k++) {
      cortes[k] = math.max(cortes[k], cortes[k - 1] + espacamentoMinimo);
      cortes[k] = math.min(cortes[k], cortes[divisoes] - (divisoes - k) * espacamentoMinimo);
    }

    return cortes;
  }

  (List<double>, List<double>) _calcularLinhasCorteAjustadas(
    cv.Mat matRetificada,
    int linhas,
    int colunas,
  ) {
    final perfilY = _calcularPerfilVincos(matRetificada, eixoVertical: true);
    final perfilX = _calcularPerfilVincos(matRetificada, eixoVertical: false);

    final cortesY = _ajustarCortesEixo(perfilY, matRetificada.rows, linhas);
    final cortesX = _ajustarCortesEixo(perfilX, matRetificada.cols, colunas);

    return (cortesY, cortesX);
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

  List<cv.Point2f> _podarVerticesTriangulares(List<dynamic> pontosHull) {
    List<cv.Point2f> pts = pontosHull.map((pt) {
      if (pt is cv.Point2f) return pt;
      if (pt is cv.Point) return cv.Point2f(pt.x.toDouble(), pt.y.toDouble());
      if (pt is List && pt.length >= 2) {
        return cv.Point2f((pt[0] as num).toDouble(), (pt[1] as num).toDouble());
      }
      return cv.Point2f(0, 0);
    }).toList();

    while (pts.length > 4) {
      int piorIndex = -1;
      double menorArea = double.infinity;

      for (int i = 0; i < pts.length; i++) {
        final p1 = pts[(i - 1 + pts.length) % pts.length];
        final p2 = pts[i];
        final p3 = pts[(i + 1) % pts.length];

        final double area = 0.5 *
            (p1.x * (p2.y - p3.y) + p2.x * (p3.y - p1.y) + p3.x * (p1.y - p2.y))
                .abs();

        if (area < menorArea) {
          menorArea = area;
          piorIndex = i;
        }
      }

      if (piorIndex != -1) {
        pts.removeAt(piorIndex);
      } else {
        break;
      }
    }

    return pts;
  }

  List<cv.Point2f> _ordenarVertices(List<cv.Point2f> pts) {
    if (pts.length != 4) return pts;

    double cx = 0;
    double cy = 0;
    for (final p in pts) {
      cx += p.x;
      cy += p.y;
    }
    cx /= 4.0;
    cy /= 4.0;

    final List<Map<String, dynamic>> ordenadosPorAngulo = pts.map((p) {
      final angulo = math.atan2(p.y - cy, p.x - cx);
      return {'p': p, 'angulo': angulo};
    }).toList();

    ordenadosPorAngulo.sort((a, b) => (a['angulo'] as double).compareTo(b['angulo'] as double));

    final List<cv.Point2f> listaClockwise = ordenadosPorAngulo.map((item) => item['p'] as cv.Point2f).toList();

    int idxMenorSoma = 0;
    double menorSoma = listaClockwise[0].x + listaClockwise[0].y;
    for (int i = 1; i < 4; i++) {
      final soma = listaClockwise[i].x + listaClockwise[i].y;
      if (soma < menorSoma) {
        menorSoma = soma;
        idxMenorSoma = i;
      }
    }

    final List<cv.Point2f> verticesFinais = [];
    for (int i = 0; i < 4; i++) {
      verticesFinais.add(listaClockwise[(idxMenorSoma + i) % 4]);
    }

    return verticesFinais;
  }
}
