import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import '../key_store.dart';
import 'bloqueio_comum.dart';

/// Android / iOS: autenticação do aparelho (impressão digital, rosto,
/// padrão ou PIN). A chave dos dados já está protegida pelo Keystore /
/// Keychain, por isso aqui o bloqueio só controla o acesso.
class Bloqueio {
  static const _s = FlutterSecureStorage();
  static const _k = 'aura_bloqueio';
  static final _auth = LocalAuthentication();

  static Future<bool> disponivel() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (e) {
      debugPrint('Aura: bloqueio indisponível: $e');
      return false;
    }
  }

  static Future<bool> ativo() async => (await _s.read(key: _k)) == '1';

  static Future<bool> protegeChave() async => true;

  static Future<void> _autenticar() async {
    bool ok;
    try {
      ok = await _auth.authenticate(
        localizedReason: 'Confirme a sua identidade para abrir a Aura',
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('Aura: falha na autenticação: $e');
      throw const BloqueioErro(
          'Não foi possível confirmar a identidade. Tente de novo.');
    }
    if (!ok) {
      throw const BloqueioErro('Autenticação cancelada.');
    }
  }

  static Future<void> ativar(List<int> chave) async {
    await _autenticar();
    await _s.write(key: _k, value: '1');
  }

  static Future<void> desativar(List<int> chave) => _s.delete(key: _k);

  static Future<List<int>> desbloquear() async {
    await _autenticar();
    return KeyStore.obterChave();
  }

  static Future<void> confirmar() => _autenticar();
}
