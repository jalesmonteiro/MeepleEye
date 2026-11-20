/// Modelo de dados com as imagens intermediárias e logs de auditoria técnica do pipeline.
class AuditoriaPipeline {
  final String caminhoImagemDetector;
  final String logsDetector;
  final String jsonDiagnosticoEtapa1;
  final String caminhoImagemCantos;
  final String caminhoImagemRetificada;
  final String logsGeometria;
  final String jsonDiagnosticoEtapa2;
  final String caminhoImagemGrade;
  final String caminhoAmostraCelulas;
  final String caminhoCamada0;
  final String caminhoCamada1;
  final String caminhoCamada2;
  final String logsFatiamento;
  final String jsonDiagnosticoEtapa3;
  final String logsClassificador;
  final String jsonDiagnosticoEtapa4;
  final DateTime dataHora;

  const AuditoriaPipeline({
    required this.caminhoImagemDetector,
    required this.logsDetector,
    this.jsonDiagnosticoEtapa1 = '',
    required this.caminhoImagemCantos,
    required this.caminhoImagemRetificada,
    required this.logsGeometria,
    this.jsonDiagnosticoEtapa2 = '',
    required this.caminhoImagemGrade,
    required this.caminhoAmostraCelulas,
    this.caminhoCamada0 = '',
    this.caminhoCamada1 = '',
    this.caminhoCamada2 = '',
    required this.logsFatiamento,
    this.jsonDiagnosticoEtapa3 = '',
    required this.logsClassificador,
    this.jsonDiagnosticoEtapa4 = '',
    required this.dataHora,
  });

  Map<String, dynamic> paraJson() {
    return {
      'caminhoImagemDetector': caminhoImagemDetector,
      'logsDetector': logsDetector,
      'jsonDiagnosticoEtapa1': jsonDiagnosticoEtapa1,
      'caminhoImagemCantos': caminhoImagemCantos,
      'caminhoImagemRetificada': caminhoImagemRetificada,
      'logsGeometria': logsGeometria,
      'jsonDiagnosticoEtapa2': jsonDiagnosticoEtapa2,
      'caminhoImagemGrade': caminhoImagemGrade,
      'caminhoAmostraCelulas': caminhoAmostraCelulas,
      'caminhoCamada0': caminhoCamada0,
      'caminhoCamada1': caminhoCamada1,
      'caminhoCamada2': caminhoCamada2,
      'logsFatiamento': logsFatiamento,
      'jsonDiagnosticoEtapa3': jsonDiagnosticoEtapa3,
      'logsClassificador': logsClassificador,
      'jsonDiagnosticoEtapa4': jsonDiagnosticoEtapa4,
      'dataHora': dataHora.toIso8601String(),
    };
  }

  factory AuditoriaPipeline.doJson(Map<String, dynamic> json) {
    return AuditoriaPipeline(
      caminhoImagemDetector: json['caminhoImagemDetector'] as String? ?? '',
      logsDetector: json['logsDetector'] as String? ?? '',
      jsonDiagnosticoEtapa1: json['jsonDiagnosticoEtapa1'] as String? ?? '',
      caminhoImagemCantos: json['caminhoImagemCantos'] as String? ?? '',
      caminhoImagemRetificada: json['caminhoImagemRetificada'] as String? ?? '',
      logsGeometria: json['logsGeometria'] as String? ?? '',
      jsonDiagnosticoEtapa2: json['jsonDiagnosticoEtapa2'] as String? ?? '',
      caminhoImagemGrade: json['caminhoImagemGrade'] as String? ?? '',
      caminhoAmostraCelulas: json['caminhoAmostraCelulas'] as String? ?? '',
      caminhoCamada0: json['caminhoCamada0'] as String? ?? '',
      caminhoCamada1: json['caminhoCamada1'] as String? ?? '',
      caminhoCamada2: json['caminhoCamada2'] as String? ?? '',
      logsFatiamento: json['logsFatiamento'] as String? ?? '',
      jsonDiagnosticoEtapa3: json['jsonDiagnosticoEtapa3'] as String? ?? '',
      logsClassificador: json['logsClassificador'] as String? ?? '',
      jsonDiagnosticoEtapa4: json['jsonDiagnosticoEtapa4'] as String? ?? '',
      dataHora: DateTime.tryParse(json['dataHora'] as String? ?? '') ?? DateTime.now(),
    );
  }
}
