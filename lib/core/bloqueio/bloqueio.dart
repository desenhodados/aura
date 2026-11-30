/// Bloqueio da app com a autenticação do próprio aparelho: impressão
/// digital, rosto (Face ID), padrão ou PIN, conforme o que estiver configurado.
///
/// - Android/iOS: `local_auth` (a chave dos dados já está no Keystore/Keychain).
/// - Web: chave de acesso (passkey / WebAuthn). Com a extensão PRF, a chave
///   dos dados passa a ficar cifrada pela chave de acesso.
///
/// API (igual nas duas versões):
/// - `Bloqueio.disponivel()`  : o aparelho/navegador suporta?
/// - `Bloqueio.ativo()`       : o bloqueio está ligado?
/// - `Bloqueio.protegeChave()`: além de pedir a autenticação, protege a chave
///                              dos dados? (web sem PRF: não)
/// - `Bloqueio.ativar(chave)` / `Bloqueio.desativar(chave)`
/// - `Bloqueio.desbloquear()` : pede a autenticação e devolve a chave dos dados
/// - `Bloqueio.confirmar()`   : só pede a autenticação (bloqueio por inatividade)
library;

export 'bloqueio_comum.dart';
export 'bloqueio_io.dart' if (dart.library.js_interop) 'bloqueio_web.dart';
