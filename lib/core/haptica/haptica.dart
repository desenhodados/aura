import 'package:flutter/services.dart';
import 'haptica_extra_io.dart'
    if (dart.library.js_interop) 'haptica_extra_web.dart' as extra;

/// Resposta tátil (pequenas vibrações) ao tocar e nos momentos importantes.
///
/// - Android (app ou Chrome) e iOS instalado: vibração do sistema.
/// - Web no iPhone: o Safari não deixa as páginas vibrar; no iOS 18+ usa-se
///   o "interruptor" do Safari, que dá um toque leve ao mudar de estado.
///
/// Pode ser desligada em Configurações › Aparência › Vibração.
class Haptica {
  /// Ligada/desligada (lido das configurações ao abrir a app).
  static bool ativa = true;

  /// Toque leve: seleções, mudar de passo, abrir um ecrã.
  static void toque() {
    if (!ativa) return;
    HapticFeedback.selectionClick();
    extra.toqueWeb();
  }

  /// Toque um pouco mais firme: ações principais (Guardar, Continuar...).
  static void acao() {
    if (!ativa) return;
    HapticFeedback.lightImpact();
    extra.toqueWeb();
  }

  /// Sucesso: dois toques curtos.
  static Future<void> sucesso() async {
    if (!ativa) return;
    HapticFeedback.mediumImpact();
    extra.toqueWeb();
    await Future<void>.delayed(const Duration(milliseconds: 140));
    HapticFeedback.lightImpact();
    extra.toqueWeb();
  }

  /// Erro ou aviso: um toque forte.
  static void erro() {
    if (!ativa) return;
    HapticFeedback.heavyImpact();
    extra.toqueWeb();
  }
}
