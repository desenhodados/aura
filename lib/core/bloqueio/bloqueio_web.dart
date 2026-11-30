import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import '../key_store.dart';
import 'bloqueio_comum.dart';

/// Web: chave de acesso (passkey / WebAuthn) do próprio aparelho.
/// O navegador pede Face ID, Touch ID, impressão digital, padrão ou PIN.
///
/// Com a extensão PRF (iOS 18+, Android com Chrome, ...), a chave de acesso
/// devolve um segredo que só existe quando a pessoa se autentica. Esse
/// segredo cifra a chave dos dados, que deixa de ficar guardada sem
/// proteção no navegador. Sem PRF, o bloqueio só controla o acesso.
///
/// Guardado no localStorage (`aura_bloqueio_v1`):
/// { v, cred, sal, prf, [nonce, mac, ct] }  (bytes em base64)
class Bloqueio {
  static const _config = 'aura_bloqueio_v1';
  static const _info = 'aura-bloqueio-v1';

  // ---------- utilidades JS ----------

  static JSObject _obj(Map<String, JSAny?> m) {
    final o = JSObject();
    m.forEach((k, v) => o[k] = v);
    return o;
  }

  static Uint8List _aleatorio(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }

  static Uint8List _bytes(JSAny? buffer) =>
      (buffer as JSArrayBuffer).toDart.asUint8List();

  static JSObject? get _armazem => globalContext['localStorage'] as JSObject?;

  static Map<String, dynamic>? _lerConfig() {
    final v = _armazem?.callMethod<JSAny?>('getItem'.toJS, _config.toJS);
    if (v == null) return null;
    return Map<String, dynamic>.from(jsonDecode((v as JSString).toDart) as Map);
  }

  static void _escreverConfig(Map<String, dynamic>? c) {
    if (c == null) {
      _armazem?.callMethod<JSAny?>('removeItem'.toJS, _config.toJS);
    } else {
      _armazem?.callMethod<JSAny?>(
          'setItem'.toJS, _config.toJS, jsonEncode(c).toJS);
    }
  }

  static JSObject get _credenciais =>
      (globalContext['navigator'] as JSObject)['credentials'] as JSObject;

  /// Resultado PRF de uma credencial (null se o aparelho não suportar).
  static Uint8List? _prfDe(JSObject cred) {
    try {
      final ext = cred.callMethod<JSObject>('getClientExtensionResults'.toJS);
      final prf = ext['prf'] as JSObject?;
      final res = prf?['results'] as JSObject?;
      final first = res?['first'];
      return first == null ? null : _bytes(first);
    } catch (_) {
      return null;
    }
  }

  static bool _prfAtivado(JSObject cred) {
    try {
      final ext = cred.callMethod<JSObject>('getClientExtensionResults'.toJS);
      final prf = ext['prf'] as JSObject?;
      return (prf?['enabled'] as JSBoolean?)?.toDart ?? false;
    } catch (_) {
      return false;
    }
  }

  static JSObject _extensaoPrf(Uint8List sal) => _obj({
        'prf': _obj({
          'eval': _obj({'first': sal.toJS}),
        }),
      });

  /// Pede a autenticação com a chave de acesso [credId]; devolve a credencial.
  static Future<JSObject> _obter(Uint8List credId, Uint8List sal) async {
    final opcoes = _obj({
      'publicKey': _obj({
        'challenge': _aleatorio(32).toJS,
        'allowCredentials': <JSAny?>[
          _obj({'type': 'public-key'.toJS, 'id': credId.toJS}),
        ].toJS,
        'userVerification': 'required'.toJS,
        'timeout': 60000.toJS,
        'extensions': _extensaoPrf(sal),
      }),
    });
    try {
      final p =
          _credenciais.callMethod<JSPromise<JSObject?>>('get'.toJS, opcoes);
      final cred = await p.toDart;
      if (cred == null) throw const BloqueioErro('Autenticação cancelada.');
      return cred;
    } on BloqueioErro {
      rethrow;
    } catch (e) {
      debugPrint('Aura: chave de acesso (get) falhou: $e');
      throw const BloqueioErro(
          'Não foi possível confirmar a identidade. Tente de novo.');
    }
  }

  // ---------- cifra da chave dos dados ----------

  static Future<SecretKey> _chaveDeEmbrulho(Uint8List prf, List<int> sal) =>
      Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
        secretKey: SecretKey(prf),
        nonce: sal,
        info: utf8.encode(_info),
      );

  // ---------- API ----------

  static Future<bool> disponivel() async {
    try {
      final pkc = globalContext['PublicKeyCredential'] as JSObject?;
      if (pkc == null) return false;
      final p = pkc.callMethod<JSPromise<JSBoolean>>(
          'isUserVerifyingPlatformAuthenticatorAvailable'.toJS);
      return (await p.toDart).toDart;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> ativo() async => _lerConfig() != null;

  static Future<bool> protegeChave() async => _lerConfig()?['prf'] == true;

  /// Cria a chave de acesso "Aura" neste aparelho e, se possível, passa a
  /// guardar a chave dos dados cifrada por ela.
  static Future<void> ativar(List<int> chave) async {
    final sal = _aleatorio(32);
    final opcoes = _obj({
      'publicKey': _obj({
        'rp': _obj({'name': 'Aura'.toJS}),
        'user': _obj({
          'id': _aleatorio(16).toJS,
          'name': 'Aura'.toJS,
          'displayName': 'Aura'.toJS,
        }),
        'challenge': _aleatorio(32).toJS,
        'pubKeyCredParams': <JSAny?>[
          _obj({'type': 'public-key'.toJS, 'alg': (-7).toJS}),
          _obj({'type': 'public-key'.toJS, 'alg': (-257).toJS}),
        ].toJS,
        'authenticatorSelection': _obj({
          'authenticatorAttachment': 'platform'.toJS,
          'userVerification': 'required'.toJS,
          'residentKey': 'preferred'.toJS,
        }),
        'timeout': 60000.toJS,
        'extensions': _extensaoPrf(sal),
      }),
    });

    JSObject cred;
    try {
      final p =
          _credenciais.callMethod<JSPromise<JSObject?>>('create'.toJS, opcoes);
      final c = await p.toDart;
      if (c == null) throw const BloqueioErro('Ativação cancelada.');
      cred = c;
    } on BloqueioErro {
      rethrow;
    } catch (e) {
      debugPrint('Aura: chave de acesso (create) falhou: $e');
      throw const BloqueioErro(
          'Não foi possível criar a chave de acesso neste aparelho.');
    }
    final credId = _bytes(cred['rawId']);

    // Alguns aparelhos só dão o segredo PRF ao autenticar (2.º pedido).
    var prf = _prfDe(cred);
    if (prf == null && _prfAtivado(cred)) {
      prf = _prfDe(await _obter(credId, sal));
    }

    final config = <String, dynamic>{
      'v': 1,
      'cred': base64Encode(credId),
      'sal': base64Encode(sal),
      'prf': prf != null,
    };
    if (prf != null) {
      final caixa = await AesGcm.with256bits()
          .encrypt(chave, secretKey: await _chaveDeEmbrulho(prf, sal));
      config['nonce'] = base64Encode(caixa.nonce);
      config['mac'] = base64Encode(caixa.mac.bytes);
      config['ct'] = base64Encode(caixa.cipherText);
    }
    // Primeiro guarda a configuração (com a chave cifrada); só depois
    // apaga a chave sem proteção. Se algo falhar a meio, nada se perde.
    _escreverConfig(config);
    if (prf != null) await KeyStore.apagarChave();
  }

  /// Desliga o bloqueio. A chave dos dados volta a ficar no navegador.
  static Future<void> desativar(List<int> chave) async {
    await KeyStore.guardarChave(chave);
    _escreverConfig(null);
  }

  /// Pede a autenticação e devolve a chave dos dados.
  static Future<List<int>> desbloquear() async {
    final c = _lerConfig();
    if (c == null) return KeyStore.obterChave();
    final sal = base64Decode(c['sal'] as String);
    final cred = await _obter(base64Decode(c['cred'] as String), sal);
    if (c['prf'] != true) return KeyStore.obterChave();

    final prf = _prfDe(cred);
    if (prf == null) {
      throw const BloqueioErro(
          'A chave de acesso não devolveu o segredo esperado. '
          'Use a mesma chave de acesso com que ativou o bloqueio.');
    }
    try {
      return await AesGcm.with256bits().decrypt(
        SecretBox(
          base64Decode(c['ct'] as String),
          nonce: base64Decode(c['nonce'] as String),
          mac: Mac(base64Decode(c['mac'] as String)),
        ),
        secretKey: await _chaveDeEmbrulho(prf, sal),
      );
    } catch (e) {
      debugPrint('Aura: não foi possível decifrar a chave: $e');
      throw const BloqueioErro(
          'Não foi possível abrir os dados com esta chave de acesso.');
    }
  }

  /// Só confirma a identidade (ao voltar à app depois de algum tempo).
  static Future<void> confirmar() async {
    final c = _lerConfig();
    if (c == null) return;
    await _obter(
        base64Decode(c['cred'] as String), base64Decode(c['sal'] as String));
  }
}
