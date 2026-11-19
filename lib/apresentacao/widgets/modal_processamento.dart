import 'package:material_ui/material_ui.dart';

/// Modal amigável em Material 3 exibido durante a inferência em segundo plano.
class ModalProcessamento extends StatelessWidget {
  final String mensagem;

  const ModalProcessamento({
    super.key,
    this.mensagem = 'Analisando seu reino...',
  });

  static Future<void> exibir(BuildContext context, {String? mensagem}) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ModalProcessamento(
        mensagem: mensagem ?? 'Analisando seu reino...',
      ),
    );
  }

  static void fechar(BuildContext context) {
    Navigator.of(context, rootNavigator: true).pop();
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final esquemaCores = tema.colorScheme;

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
      ),
      backgroundColor: esquemaCores.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 72,
                  height: 72,
                  child: CircularProgressIndicator(
                    strokeWidth: 5,
                    color: esquemaCores.primary,
                    backgroundColor: esquemaCores.primaryContainer,
                  ),
                ),
                Icon(
                  Icons.auto_awesome_rounded,
                  size: 32,
                  color: esquemaCores.primary,
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              mensagem,
              style: tema.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: esquemaCores.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Identificando terrenos, coroas e calculando pontuação...',
              style: tema.textTheme.bodySmall?.copyWith(
                color: esquemaCores.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
