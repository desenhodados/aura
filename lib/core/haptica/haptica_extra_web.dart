import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// No navegador, o Flutter já vibra através de navigator.vibrate (Android).
/// O Safari do iPhone não tem navigator.vibrate: no iOS 18+ um interruptor
/// (<input type="checkbox" switch>) dá um toque leve ao mudar de estado.
/// Cria-se um invisível, "carrega-se" nele e remove-se logo a seguir.
void toqueWeb() {
  try {
    final nav = globalContext['navigator'] as JSObject?;
    if (nav == null || nav.has('vibrate')) return; // Android/Chrome: já vibrou
    final doc = globalContext['document'] as JSObject;
    final label = doc.callMethod<JSObject>('createElement'.toJS, 'label'.toJS);
    final input = doc.callMethod<JSObject>('createElement'.toJS, 'input'.toJS);
    input['type'] = 'checkbox'.toJS;
    input.callMethod<JSAny?>('setAttribute'.toJS, 'switch'.toJS, ''.toJS);
    label.callMethod<JSAny?>(
        'setAttribute'.toJS, 'aria-hidden'.toJS, 'true'.toJS);
    (label['style'] as JSObject)['display'] = 'none'.toJS;
    label.callMethod<JSAny?>('appendChild'.toJS, input);
    (doc['head'] as JSObject).callMethod<JSAny?>('appendChild'.toJS, label);
    label.callMethod<JSAny?>('click'.toJS);
    label.callMethod<JSAny?>('remove'.toJS);
  } catch (_) {
    // sem vibração neste navegador: não faz mal
  }
}
