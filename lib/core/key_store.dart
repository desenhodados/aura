import 'dart:convert';
import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Gera e guarda (Keychain/Keystore) a chave AES de 32 bytes que encripta os dados.
///
/// Na versão web, com o bloqueio ativo e a chave de acesso a suportar PRF,
/// a chave deixa de ficar aqui: fica cifrada pela chave de acesso
/// (ver `bloqueio/bloqueio_web.dart`).
class KeyStore {
  static const _storage = FlutterSecureStorage();
  static const _k = 'db_key_v2';

  /// Chave em uso nesta sessão (depois de abrir os dados).
  /// Precisa-se dela para ativar/desativar o bloqueio sem reabrir a app.
  static List<int>? emUso;

  static Future<List<int>> obterChave() async {
    final guardada = await _storage.read(key: _k);
    if (guardada != null) return base64Url.decode(guardada);
    final rnd = Random.secure();
    final bytes = List<int>.generate(32, (_) => rnd.nextInt(256));
    await _storage.write(key: _k, value: base64UrlEncode(bytes));
    return bytes;
  }

  /// Há uma chave guardada aqui (sem proteção extra)?
  static Future<bool> temChave() async =>
      (await _storage.read(key: _k)) != null;

  /// Volta a guardar a chave aqui (ao desativar o bloqueio na web).
  static Future<void> guardarChave(List<int> chave) =>
      _storage.write(key: _k, value: base64UrlEncode(chave));

  /// Apaga a chave daqui (ao ativar o bloqueio na web com PRF: passa a
  /// existir só cifrada pela chave de acesso).
  static Future<void> apagarChave() => _storage.delete(key: _k);
}
