import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart' show debugPrint;

/// Pede armazenamento persistente (navigator.storage.persist()): o navegador
/// deixa de poder apagar os dados da Aura para libertar espaço.
/// Não mostra nada ao utilizador; se o navegador recusar, fica tudo igual.
Future<void> pedirArmazenamentoPersistente() async {
  try {
    final nav = globalContext['navigator'] as JSObject?;
    final storage = nav?['storage'] as JSObject?;
    if (storage == null || !storage.has('persist')) return;
    final jaEsta = await storage
        .callMethod<JSPromise<JSBoolean>>('persisted'.toJS)
        .toDart;
    if (jaEsta.toDart) return;
    final ok = await storage
        .callMethod<JSPromise<JSBoolean>>('persist'.toJS)
        .toDart;
    debugPrint('Aura: armazenamento persistente: ${ok.toDart}');
  } catch (e) {
    debugPrint('Aura: não foi possível pedir armazenamento persistente: $e');
  }
}
