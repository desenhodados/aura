/// Na web, pede ao navegador para não apagar os dados da Aura sozinho
/// (por falta de espaço ou por o site não ser aberto há algum tempo).
/// Nas apps instaladas (Android/iOS) não faz nada: os dados já são permanentes.
library;

export 'armazenamento_io.dart'
    if (dart.library.js_interop) 'armazenamento_web.dart';
