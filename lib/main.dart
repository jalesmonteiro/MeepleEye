import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'apresentacao/telas/tela_escolha_jogo.dart';
import 'nucleo/provedores/provedor_configuracoes.dart';
import 'nucleo/provedores/provedor_motor_ia.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const ProviderScope(
      child: AplicativoMeepleEye(),
    ),
  );
}

/// Widget raiz do aplicativo MeepleEye.
class AplicativoMeepleEye extends ConsumerWidget {
  const AplicativoMeepleEye({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Inicialização silenciosa do motor de IA em segundo plano via Isolate
    ref.listen(provedorMotorIa, (_, next) {});

    final config = ref.watch(provedorConfiguracoes);

    return MaterialApp(
      title: 'MeepleEye - Pontuação por Visão Computacional',
      debugShowCheckedModeBanner: false,
      themeMode: config.modoEscuro ? ThemeMode.dark : ThemeMode.light,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF5D4037), // Tom amadeirado/jogos de tabuleiro
          brightness: Brightness.light,
        ),
        cardTheme: const CardThemeData(
          elevation: 2,
          margin: EdgeInsets.zero,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8D6E63),
          brightness: Brightness.dark,
        ),
      ),
      home: const TelaEscolhaJogo(),
    );
  }
}
