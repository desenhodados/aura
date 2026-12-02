import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';
import 'haptica/haptica.dart';
import 'tema.dart';

/// Animações da Aura. Todas respeitam a opção do aparelho "Reduzir
/// movimento" (MediaQuery.disableAnimations): nesse caso aparecem sem
/// movimento.

bool _semMovimento(BuildContext context) =>
    MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Transições entre ecrãs: no iPhone mantém o deslizar do iOS (com o gesto
/// de voltar); nos outros, um desvanecer com avanço suave.
const transicoesAura = PageTransitionsTheme(builders: {
  TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
  TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
  TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
  TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
  TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
  TargetPlatform.fuchsia: FadeForwardsPageTransitionsBuilder(),
});

/// Faz [child] aparecer com um desvanecer e um pequeno deslizar para cima.
/// Em listas, [ordem] atrasa cada item um pouco (efeito em cascata).
class Entrada extends StatefulWidget {
  const Entrada({super.key, required this.child, this.ordem = 0});
  final Widget child;
  final int ordem;

  @override
  State<Entrada> createState() => _EntradaState();
}

class _EntradaState extends State<Entrada> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380));
  late final Animation<double> _curva =
      CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    // no máximo ~0,4 s de atraso, mesmo em listas grandes
    final atraso = Duration(milliseconds: 45 * widget.ordem.clamp(0, 8));
    Future<void>.delayed(atraso, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_semMovimento(context)) return widget.child;
    return FadeTransition(
      opacity: _curva,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.06), end: Offset.zero)
            .animate(_curva),
        child: widget.child,
      ),
    );
  }
}

/// Troca suave entre conteúdos (ex.: passos, estados). Muda quando a
/// [chave] muda; [paraTras] faz o deslizar no sentido contrário.
class TrocaAnimada extends StatelessWidget {
  const TrocaAnimada(
      {super.key,
      required this.chave,
      required this.child,
      this.paraTras = false});
  final Object chave;
  final Widget child;
  final bool paraTras;

  @override
  Widget build(BuildContext context) {
    if (_semMovimento(context)) {
      return KeyedSubtree(key: ValueKey(chave), child: child);
    }
    final d = paraTras ? -0.08 : 0.08;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 320),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (atual, anteriores) => Stack(
        alignment: Alignment.topCenter,
        children: [...anteriores, if (atual != null) atual],
      ),
      transitionBuilder: (filho, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: Offset(d, 0), end: Offset.zero).animate(anim),
          child: filho,
        ),
      ),
      child: KeyedSubtree(key: ValueKey(chave), child: child),
    );
  }
}

/// Animação "a carregar" da Aura (Lottie), em vez da roda cinzenta.
class AuraCarregar extends StatelessWidget {
  const AuraCarregar({super.key, this.tamanho = 96, this.texto});
  final double tamanho;
  final String? texto;

  @override
  Widget build(BuildContext context) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: tamanho,
              height: tamanho,
              child: Lottie.asset(
                'assets/lottie/carregar.json',
                animate: !_semMovimento(context),
                // se a animação não abrir, mostra a roda normal
                errorBuilder: (_, __, ___) =>
                    const CircularProgressIndicator(color: AuraCores.rosa),
              ),
            ),
            if (texto != null) ...[
              const SizedBox(height: 8),
              Text(texto!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ],
        ),
      );
}

/// Ecrã de sucesso: visto animado (Lottie), título e vibração de sucesso.
/// Fecha-se sozinho ao fim de [duracao] ou com um toque.
Future<void> mostrarSucesso(BuildContext context, String titulo,
    {String? subtitulo,
    Duration duracao = const Duration(milliseconds: 1700)}) async {
  Haptica.sucesso();
  final semMovimento = _semMovimento(context);
  var aberto = true;
  final nav = Navigator.of(context, rootNavigator: true);
  Future<void>.delayed(duracao, () {
    if (aberto && nav.mounted) nav.pop();
  });
  await showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: 'Fechar',
    barrierColor: Colors.black.withValues(alpha: 0.25),
    transitionDuration:
        semMovimento ? Duration.zero : const Duration(milliseconds: 220),
    transitionBuilder: (_, anim, __, filho) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: Tween(begin: 0.92, end: 1.0)
            .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
        child: filho,
      ),
    ),
    pageBuilder: (ctx, _, __) => Center(
      child: Material(
        color: Theme.of(ctx).scaffoldBackgroundColor,
        borderRadius: BorderRadius.circular(24),
        elevation: 6,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => Navigator.of(ctx).pop(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 280),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 132,
                    height: 132,
                    child: Lottie.asset(
                      'assets/lottie/sucesso.json',
                      repeat: false,
                      animate: !semMovimento,
                      errorBuilder: (_, __, ___) => const Icon(
                          Icons.check_circle,
                          color: AuraCores.rosa,
                          size: 96),
                    ),
                  ),
                  Text(titulo,
                      textAlign: TextAlign.center,
                      style: fonteTitulo.copyWith(fontSize: 22)),
                  if (subtitulo != null) ...[
                    const SizedBox(height: 6),
                    Text(subtitulo,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                            height: 1.35)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  aberto = false;
}
