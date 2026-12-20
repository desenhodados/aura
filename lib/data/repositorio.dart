import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:hive_ce_flutter/hive_flutter.dart';
import '../core/medico.dart' show marcarMedicoAntigo;
import 'models.dart';
import 'modelos_padrao.dart';

/// Armazenamento local ENCRIPTADO (AES) para registos, fotos e assinaturas.
/// Funciona em Android, iOS e web, sem geração de código.
class Repositorio {
  Repositorio._({
    required Box<String> pacientes,
    required Box<String> fichas,
    required Box<String> consentimentos,
    required Box<String> fotos,
    required LazyBox<Uint8List> blobs,
    required Box<String> meta,
    required Box<String> consultasOb,
    required Box<String> modelos,
    required Box<String> consTrat,
    required Box<String> tratamentos,
    required Box<String> papeis,
  })  : _pacientes = pacientes,
        _fichas = fichas,
        _consentimentos = consentimentos,
        _fotos = fotos,
        _blobs = blobs,
        _meta = meta,
        _consultasOb = consultasOb,
        _modelos = modelos,
        _consTrat = consTrat,
        _tratamentos = tratamentos,
        _papeis = papeis;

  final Box<String> _pacientes;
  final Box<String> _fichas;
  final Box<String> _consentimentos;
  final Box<String> _fotos;
  final LazyBox<Uint8List> _blobs;
  final Box<String> _meta;
  final Box<String> _consultasOb;
  final Box<String> _modelos;
  final Box<String> _consTrat;
  final Box<String> _tratamentos;

  /// Documentos em papel digitalizados.
  final Box<String> _papeis;
  final Map<String, Uint8List> _cache = {};

  static Future<Repositorio> abrir(List<int> chave) async {
    await Hive.initFlutter();
    final cifra = HiveAesCipher(chave);
    Future<Box<String>> caixa(String nome) =>
        Hive.openBox<String>(nome, encryptionCipher: cifra);

    final r = Repositorio._(
      pacientes: await caixa('pacientes'),
      fichas: await caixa('fichas'),
      consentimentos: await caixa('consentimentos'),
      fotos: await caixa('fotos'),
      blobs:
          await Hive.openLazyBox<Uint8List>('blobs', encryptionCipher: cifra),
      meta: await caixa('meta'),
      consultasOb: await caixa('consultas_ob'),
      modelos: await caixa('modelos'),
      consTrat: await caixa('cons_trat'),
      tratamentos: await caixa('tratamentos'),
      papeis: await caixa('papeis'),
    );
    await r._semearModelos();
    await r._migrarModelosMedico();
    await r._migrarParaVariosMedicos();
    return r;
  }

  /// Uma vez: os modelos guardados no telemóvel tinham o nome da
  /// Dra. Clara Jorge escrito no texto. Passam a usar marcadores
  /// ({nome_medico}, {cedula}...), preenchidos com os dados do médico/a.
  Future<void> _migrarModelosMedico({bool forcar = false}) async {
    if (!forcar && _meta.get('modelosMedicoV1') == '1') return;
    for (final k in _modelos.keys.toList()) {
      final m = Modelo.fromJson(_m(_modelos.get(k)!));
      final novo = marcarMedicoAntigo(m.texto);
      if (novo != m.texto) {
        await _modelos.put(
            k,
            jsonEncode(Modelo(
              id: m.id,
              tipo: m.tipo,
              titulo: m.titulo,
              tituloDoc: m.tituloDoc,
              texto: novo,
              atualizadoEm: m.atualizadoEm,
            ).toJson()));
      }
    }
    await _meta.put('modelosMedicoV1', '1');
  }

  // ---------- médicos (podem ser vários na mesma app) ----------
  //
  // 'medicos'     -> lista JSON de PerfilMedico (cada um com a sua assinatura)
  // 'medicoAtivo' -> id do médico/a que está a usar a app (documentos novos)
  // Versões anteriores tinham um só médico em 'perfilMedico' e a assinatura
  // em 'assinaturaMedica': são convertidos em [_migrarParaVariosMedicos].

  /// Uma vez: passa o médico único (versões anteriores) para a lista.
  Future<void> _migrarParaVariosMedicos() async {
    if (_meta.containsKey('medicos')) return;
    final antigo = _meta.get('perfilMedico');
    if (antigo == null) return; // ainda sem médico: fica para o arranque
    final m = PerfilMedico.fromJson(_m(antigo))
        .com(id: _novoIdMedico(), assinatura: _meta.get('assinaturaMedica'));
    await _guardarLista([m]);
    await _meta.put('medicoAtivo', m.id);
    await _meta.delete('perfilMedico');
    await _meta.delete('assinaturaMedica');
  }

  static String _novoIdMedico() =>
      'med_${DateTime.now().microsecondsSinceEpoch}';

  Future<void> _guardarLista(List<PerfilMedico> lista) =>
      _meta.put('medicos', jsonEncode([for (final m in lista) m.toJson()]));

  /// Todos os médicos registados nesta app.
  List<PerfilMedico> get medicos {
    final s = _meta.get('medicos');
    if (s == null) return <PerfilMedico>[]; // lista alterável (não const)
    return [
      for (final j in jsonDecode(s) as List)
        PerfilMedico.fromJson(Map<String, dynamic>.from(j as Map)),
    ];
  }

  Stream<List<PerfilMedico>> medicosStream() =>
      _observar<List<PerfilMedico>>(_meta, () => medicos);

  PerfilMedico? medico(String id) {
    for (final m in medicos) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Médico/a ativo (o que aparece nos documentos novos).
  /// Se o id guardado já não existir, usa o primeiro da lista.
  PerfilMedico? get perfilMedico {
    final lista = medicos;
    if (lista.isEmpty) return null;
    final id = _meta.get('medicoAtivo');
    return lista.firstWhere((m) => m.id == id, orElse: () => lista.first);
  }

  Stream<PerfilMedico?> perfilMedicoStream() =>
      _observar<PerfilMedico?>(_meta, () => perfilMedico);

  Future<void> definirMedicoAtivo(String id) => _meta.put('medicoAtivo', id);

  /// Adiciona (sem id) ou atualiza (com id) um médico. Devolve o id.
  /// O primeiro médico registado fica ativo.
  Future<String> guardarMedico(PerfilMedico p) async {
    final lista = medicos;
    if (p.id.isEmpty) {
      // assinatura guardada antes de haver médico (versões anteriores)
      final solta = lista.isEmpty ? _meta.get('assinaturaMedica') : null;
      final novo =
          p.com(id: _novoIdMedico(), assinatura: p.assinatura ?? solta);
      if (solta != null) await _meta.delete('assinaturaMedica');
      lista.add(novo);
      await _guardarLista(lista);
      if (lista.length == 1) await definirMedicoAtivo(novo.id);
      return novo.id;
    }
    final i = lista.indexWhere((m) => m.id == p.id);
    if (i < 0) {
      lista.add(p);
    } else {
      // os dados vêm do formulário; a assinatura mantém-se a guardada
      lista[i] = p.com(
          assinatura: lista[i].assinatura,
          semAssinatura: lista[i].assinatura == null);
    }
    await _guardarLista(lista);
    if (lista.length == 1) await definirMedicoAtivo(p.id);
    return p.id;
  }

  /// Compatível com o código anterior: guarda os dados do médico ativo
  /// (ou cria o primeiro médico).
  Future<void> guardarPerfilMedico(PerfilMedico p) async {
    final ativo = perfilMedico;
    await guardarMedico(
        p.id.isEmpty && ativo != null ? p.com(id: ativo.id) : p);
  }

  /// Remove um médico e a sua assinatura. Os documentos já assinados não
  /// mudam: guardam a sua própria cópia do texto e da assinatura.
  Future<void> removerMedico(String id) async {
    final lista = medicos;
    final m = lista.where((x) => x.id == id).toList();
    if (m.isEmpty) return;
    if (m.first.assinatura != null) await apagarBlob(m.first.assinatura!);
    lista.removeWhere((x) => x.id == id);
    await _guardarLista(lista);
    if (_meta.get('medicoAtivo') == id) {
      if (lista.isEmpty) {
        await _meta.delete('medicoAtivo');
      } else {
        await definirMedicoAtivo(lista.first.id);
      }
    }
  }

  /// Na primeira vez, cria os modelos de consentimento e de recomendações.
  Future<void> _semearModelos({bool forcar = false}) async {
    if (!forcar && _meta.get('modelosSemeados') == '1') return;
    for (final m in modelosPadrao) {
      if (!_modelos.containsKey(m.id)) {
        await _modelos.put(m.id, jsonEncode(m.toJson()));
      }
    }
    await _meta.put('modelosSemeados', '1');
  }

  static Map<String, dynamic> _m(String s) =>
      Map<String, dynamic>.from(jsonDecode(s) as Map);

  /// Emite o valor atual e volta a emitir sempre que a "caixa" muda.
  Stream<T> _observar<T>(Box<String> box, T Function() ler) async* {
    yield ler();
    await for (final _ in box.watch()) {
      yield ler();
    }
  }

  // ---------- pacientes ----------
  Stream<List<Paciente>> pacientes(String termo) =>
      _observar<List<Paciente>>(_pacientes, () {
        final t = termo.trim().toLowerCase();
        final lista = _pacientes.values
            .map((s) => Paciente.fromJson(_m(s)))
            .where((p) =>
                t.isEmpty ||
                p.nome.toLowerCase().contains(t) ||
                (p.telemovel ?? '').contains(t) ||
                (p.numeroUtente ?? '').contains(t) ||
                (p.numeroCC ?? '').toLowerCase().contains(t))
            .toList()
          ..sort(
              (a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
        return lista;
      });

  Stream<Paciente?> paciente(String id) => _observar<Paciente?>(_pacientes, () {
        final s = _pacientes.get(id);
        return s == null ? null : Paciente.fromJson(_m(s));
      });

  Future<Paciente?> lerPaciente(String id) async {
    final s = _pacientes.get(id);
    return s == null ? null : Paciente.fromJson(_m(s));
  }

  Future<void> guardarPaciente(Paciente p) =>
      _pacientes.put(p.id, jsonEncode(p.toJson()));

  /// Apaga o paciente e TUDO o que lhe pertence: ficha, consentimentos,
  /// assinaturas, fotografias, consultas de obesidade.
  Future<void> apagarPaciente(String id) async {
    await apagarFotosDe(id);
    final cons = _consentimentos.values
        .map((s) => Consentimento.fromJson(_m(s)))
        .where((c) => c.pacienteId == id)
        .toList();
    for (final c in cons) {
      await apagarBlob(c.caminhoAssinatura);
      await _consentimentos.delete(c.id);
    }
    final ct = _consTrat.values
        .map((s) => ConsentimentoTratamento.fromJson(_m(s)))
        .where((c) => c.pacienteId == id)
        .toList();
    for (final c in ct) {
      await apagarConsentimentoTrat(c);
    }
    final ob = _consultasOb.values
        .map((s) => ConsultaObesidade.fromJson(_m(s)))
        .where((c) => c.pacienteId == id)
        .toList();
    for (final c in ob) {
      await _consultasOb.delete(c.id);
    }
    final trs = _tratamentos.values
        .map((s) => TratamentoRealizado.fromJson(_m(s)))
        .where((x) => x.pacienteId == id)
        .toList();
    for (final x in trs) {
      await apagarTratamentoRealizado(x);
    }
    for (final d in _documentosPapelDe(id)) {
      await apagarDocumentoPapel(d);
    }
    await _fichas.delete(id);
    await _pacientes.delete(id);
    // os registos apagados ficavam no ficheiro (cifrados) até à próxima
    // compactação: compacta já, para não sobrarem restos do paciente
    for (final b in [
      _pacientes,
      _fichas,
      _consentimentos,
      _fotos,
      _consultasOb,
      _consTrat,
      _tratamentos,
      _papeis,
    ]) {
      await b.compact();
    }
    await _blobs.compact();
  }

  // ---------- tratamentos realizados e próximo tratamento ----------
  Stream<List<TratamentoRealizado>> tratamentosRealizados(String pacienteId) =>
      _observar<List<TratamentoRealizado>>(_tratamentos, () {
        final l = _tratamentos.values
            .map((s) => TratamentoRealizado.fromJson(_m(s)))
            .where((x) => x.pacienteId == pacienteId)
            .toList()
          ..sort((a, b) => b.data.compareTo(a.data));
        return l;
      });

  Future<void> guardarTratamentoRealizado(TratamentoRealizado x) =>
      _tratamentos.put(x.id, jsonEncode(x.toJson()));

  Future<void> apagarTratamentoRealizado(TratamentoRealizado x) async {
    if (x.rotuloFoto != null) await apagarBlob(x.rotuloFoto!);
    await _tratamentos.delete(x.id);
  }

  /// "Próximo tratamento": usa a lista de tratamentos propostos da ficha.
  Future<void> adicionarTratamentoProposto(
      String pacienteId, String data, String texto) async {
    final f = _lerFicha(pacienteId);
    final lista = f == null
        ? <dynamic>[]
        : List<dynamic>.from(jsonDecode(f.tratamentosPropostosJson) as List);
    lista.add({'data': data, 'tratamento': texto});
    await _guardarPropostos(pacienteId, f, lista);
  }

  Future<void> editarTratamentoProposto(
      String pacienteId, int indice, String data, String texto) async {
    final f = _lerFicha(pacienteId);
    if (f == null) return;
    final lista =
        List<dynamic>.from(jsonDecode(f.tratamentosPropostosJson) as List);
    if (indice < 0 || indice >= lista.length) return;
    lista[indice] = {'data': data, 'tratamento': texto};
    await _guardarPropostos(pacienteId, f, lista);
  }

  Future<void> removerTratamentoProposto(String pacienteId, int indice) async {
    final f = _lerFicha(pacienteId);
    if (f == null) return;
    final lista =
        List<dynamic>.from(jsonDecode(f.tratamentosPropostosJson) as List);
    if (indice < 0 || indice >= lista.length) return;
    lista.removeAt(indice);
    await _guardarPropostos(pacienteId, f, lista);
  }

  Future<void> _guardarPropostos(
          String pacienteId, Ficha? f, List<dynamic> lista) =>
      guardarFicha(Ficha(
        pacienteId: pacienteId,
        dadosJson: f?.dadosJson ?? '{}',
        tratamentosPropostosJson: jsonEncode(lista),
        atualizadaEm: DateTime.now(),
      ));

  // ---------- mensagem de parabéns ----------
  String? get mensagemAniversario => _meta.get('msgAniversario');

  Future<void> guardarMensagemAniversario(String texto) =>
      _meta.put('msgAniversario', texto);

  // ---------- fichas ----------
  Stream<Ficha?> ficha(String pacienteId) =>
      _observar<Ficha?>(_fichas, () => _lerFicha(pacienteId));

  Future<Ficha?> lerFicha(String pacienteId) async => _lerFicha(pacienteId);

  Ficha? _lerFicha(String pacienteId) {
    final s = _fichas.get(pacienteId);
    return s == null ? null : Ficha.fromJson(_m(s));
  }

  Future<void> guardarFicha(Ficha f) =>
      _fichas.put(f.pacienteId, jsonEncode(f.toJson()));

  /// Todas as fichas (id do paciente → ficha).
  Stream<Map<String, Ficha>> todasFichas() => _observar<Map<String, Ficha>>(
      _fichas,
      () => {
            for (final k in _fichas.keys)
              k.toString(): Ficha.fromJson(_m(_fichas.get(k)!)),
          });

  Stream<Set<String>> fichasPreenchidas() => _observar<Set<String>>(
      _fichas, () => _fichas.keys.map((k) => k.toString()).toSet());

  // ---------- consentimento de imagens ----------
  Stream<Consentimento?> consentimento(String pacienteId) =>
      _observar<Consentimento?>(_consentimentos, () {
        Consentimento? melhor;
        for (final s in _consentimentos.values) {
          final c = Consentimento.fromJson(_m(s));
          if (c.pacienteId != pacienteId) continue;
          if (melhor == null || c.assinadoEm.isAfter(melhor.assinadoEm)) {
            melhor = c;
          }
        }
        return melhor;
      });

  Future<void> guardarConsentimento(Consentimento c) =>
      _consentimentos.put(c.id, jsonEncode(c.toJson()));

  // ---------- fotografias ----------
  Stream<List<Foto>> fotos(String pacienteId) =>
      _observar<List<Foto>>(_fotos, () {
        final lista = _fotos.values
            .map((s) => Foto.fromJson(_m(s)))
            .where((f) => f.pacienteId == pacienteId)
            .toList()
          ..sort((a, b) => a.tiradaEm.compareTo(b.tiradaEm));
        return lista;
      });

  Future<void> guardarFoto(Foto f) => _fotos.put(f.id, jsonEncode(f.toJson()));

  Future<void> apagarFoto(Foto f) async {
    await apagarBlob(f.caminho);
    await _fotos.delete(f.id);
  }

  Future<void> apagarFotosDe(String pacienteId) async {
    final lista = _fotos.values
        .map((s) => Foto.fromJson(_m(s)))
        .where((f) => f.pacienteId == pacienteId)
        .toList();
    for (final f in lista) {
      await apagarFoto(f);
    }
    // a foto de perfil também é uma imagem do paciente
    final s = _pacientes.get(pacienteId);
    if (s != null) {
      final p = Paciente.fromJson(_m(s));
      if (p.fotoPerfil != null) {
        await apagarBlob(p.fotoPerfil!);
        await guardarPaciente(p.comFotoPerfil(null));
      }
    }
  }

  // ---------- documentos em papel digitalizados ----------
  List<DocumentoPapel> _documentosPapelDe(String pacienteId) => _papeis.values
      .map((s) => DocumentoPapel.fromJson(_m(s)))
      .where((d) => d.pacienteId == pacienteId)
      .toList()
    ..sort((a, b) => b.data.compareTo(a.data));

  Stream<List<DocumentoPapel>> documentosPapel(String pacienteId) =>
      _observar<List<DocumentoPapel>>(
          _papeis, () => _documentosPapelDe(pacienteId));

  Future<void> guardarDocumentoPapel(DocumentoPapel d) =>
      _papeis.put(d.id, jsonEncode(d.toJson()));

  Future<void> apagarDocumentoPapel(DocumentoPapel d) async {
    for (final p in d.paginas) {
      await apagarBlob(p);
    }
    await _papeis.delete(d.id);
  }

  // ---------- consultas de obesidade ----------
  Stream<List<ConsultaObesidade>> consultasObesidade(String pacienteId) =>
      _observar<List<ConsultaObesidade>>(_consultasOb, () {
        final l = _consultasOb.values
            .map((s) => ConsultaObesidade.fromJson(_m(s)))
            .where((c) => c.pacienteId == pacienteId)
            .toList()
          ..sort((a, b) => a.data.compareTo(b.data));
        return l;
      });

  Future<void> guardarConsultaObesidade(ConsultaObesidade c) =>
      _consultasOb.put(c.id, jsonEncode(c.toJson()));

  Future<void> apagarConsultaObesidade(String id) => _consultasOb.delete(id);

  // ---------- modelos de documentos ----------
  Stream<List<Modelo>> modelos(String tipo) =>
      _observar<List<Modelo>>(_modelos, () {
        final l = _modelos.values
            .map((s) => Modelo.fromJson(_m(s)))
            .where((m) => m.tipo == tipo)
            .toList()
          ..sort((a, b) =>
              a.titulo.toLowerCase().compareTo(b.titulo.toLowerCase()));
        return l;
      });

  Future<Modelo?> lerModelo(String id) async {
    final s = _modelos.get(id);
    return s == null ? null : Modelo.fromJson(_m(s));
  }

  Future<void> guardarModelo(Modelo m) =>
      _modelos.put(m.id, jsonEncode(m.toJson()));

  Future<void> apagarModelo(String id) => _modelos.delete(id);

  /// Repõe os modelos originais que tenham sido apagados (não mexe nos editados).
  Future<void> reporModelosPadrao() => _semearModelos(forcar: true);

  // ---------- consentimentos informados (tratamentos) ----------
  Stream<List<ConsentimentoTratamento>> consentimentosTrat(String pacienteId) =>
      _observar<List<ConsentimentoTratamento>>(_consTrat, () {
        final l = _consTrat.values
            .map((s) => ConsentimentoTratamento.fromJson(_m(s)))
            .where((c) => c.pacienteId == pacienteId)
            .toList()
          ..sort((a, b) => b.assinadoEm.compareTo(a.assinadoEm));
        return l;
      });

  Future<ConsentimentoTratamento?> lerConsentimentoTrat(String id) async {
    final s = _consTrat.get(id);
    return s == null ? null : ConsentimentoTratamento.fromJson(_m(s));
  }

  Future<void> guardarConsentimentoTrat(ConsentimentoTratamento c) =>
      _consTrat.put(c.id, jsonEncode(c.toJson()));

  Future<void> apagarConsentimentoTrat(ConsentimentoTratamento c) async {
    await apagarBlob(c.caminhoAssinatura);
    if (c.caminhoAssinaturaMedica != null) {
      await apagarBlob(c.caminhoAssinaturaMedica!);
    }
    await _consTrat.delete(c.id);
  }

  // ---------- assinatura de cada médico/a (guardada uma vez) ----------
  /// Assinatura do médico [medicoId] (por omissão, o ativo).
  Stream<String?> assinaturaMedica([String? medicoId]) =>
      _observar<String?>(_meta, () => chaveAssinaturaDe(medicoId));

  String? chaveAssinaturaDe([String? medicoId]) =>
      (medicoId == null ? perfilMedico : medico(medicoId))?.assinatura;

  String? get chaveAssinaturaMedica => chaveAssinaturaDe();

  Future<void> guardarAssinaturaMedica(Uint8List png,
      {String? medicoId}) async {
    final m = medicoId == null ? perfilMedico : medico(medicoId);
    if (m == null) return;
    final chave = 'assinatura_medica_${DateTime.now().millisecondsSinceEpoch}';
    await guardarBlob(chave, png);
    await _trocarAssinatura(m, chave);
  }

  Future<void> removerAssinaturaMedica({String? medicoId}) async {
    final m = medicoId == null ? perfilMedico : medico(medicoId);
    if (m == null) return;
    await _trocarAssinatura(m, null);
  }

  Future<void> _trocarAssinatura(PerfilMedico m, String? chave) async {
    final lista = medicos;
    final i = lista.indexWhere((x) => x.id == m.id);
    if (i < 0) return;
    final antiga = lista[i].assinatura;
    lista[i] = lista[i].com(assinatura: chave, semAssinatura: chave == null);
    await _guardarLista(lista);
    if (antiga != null && antiga != chave) await apagarBlob(antiga);
  }

  // ---------- cópia de segurança ----------
  Stream<DateTime?> ultimaCopia() => _observar<DateTime?>(_meta, () {
        final s = _meta.get('ultimaCopia');
        return s == null ? null : DateTime.parse(s);
      });

  String? get temaGuardado => _meta.get('tema');

  /// Vibração ao tocar (ligada por omissão).
  bool get hapticaAtiva => _meta.get('haptica') != '0';

  Future<void> guardarHaptica(bool ativa) =>
      _meta.put('haptica', ativa ? '1' : '0');

  Future<void> guardarTema(String valor) => _meta.put('tema', valor);

  Future<void> registarCopia() =>
      _meta.put('ultimaCopia', DateTime.now().toIso8601String());

  /// Tudo o que está guardado (registos + fotos + assinaturas) num só objeto.
  Future<Map<String, dynamic>> exportar() async {
    final blobs = <String, String>{};
    for (final k in _blobs.keys) {
      final b = await _blobs.get(k);
      if (b != null) blobs[k.toString()] = base64Encode(b);
    }
    return {
      'formato': 2,
      'criadoEm': DateTime.now().toIso8601String(),
      'pacientes': _pacientes.values.map(_m).toList(),
      'fichas': _fichas.values.map(_m).toList(),
      'consentimentos': _consentimentos.values.map(_m).toList(),
      'fotos': _fotos.values.map(_m).toList(),
      'consultasObesidade': _consultasOb.values.map(_m).toList(),
      'modelos': _modelos.values.map(_m).toList(),
      'consentimentosTrat': _consTrat.values.map(_m).toList(),
      'tratamentosRealizados': _tratamentos.values.map(_m).toList(),
      'documentosPapel': _papeis.values.map(_m).toList(),
      'medicos': _meta.get('medicos'),
      'medicoAtivo': _meta.get('medicoAtivo'),
      'blobs': blobs,
    };
  }

  /// [substituir] = apaga tudo primeiro; senão junta (ids iguais são atualizados).
  ///
  /// Seguro: primeiro valida a cópia toda (sem tocar em nada); com
  /// [substituir], guarda em memória o que existe e, se a importação falhar a
  /// meio, repõe tudo como estava.
  Future<void> importar(Map<String, dynamic> d,
      {required bool substituir}) async {
    validarCopia(d);
    if (!substituir) {
      await _gravarCopia(d, substituir: false);
      return;
    }
    final anterior = await exportar();
    try {
      await _gravarCopia(d, substituir: true);
    } catch (e) {
      try {
        await _gravarCopia(anterior, substituir: true);
      } catch (e2) {
        // ignore: avoid_print
        print('Aura: falhou também a reposição dos dados anteriores: $e2');
      }
      rethrow;
    }
  }

  /// Verifica a cópia sem gravar nada. Lança [FormatException] com uma
  /// mensagem simples se algum registo não estiver em condições.
  static void validarCopia(Map<String, dynamic> d) {
    void registos(String chave, void Function(Map<String, dynamic>) ler) {
      final v = d[chave];
      if (v == null) return;
      if (v is! List) throw FormatException('Cópia danificada ($chave).');
      for (final e in v) {
        try {
          final m = Map<String, dynamic>.from(e as Map);
          ler(m);
        } catch (_) {
          throw FormatException('Cópia danificada: um registo de "$chave" '
              'não pode ser lido. Nada foi alterado.');
        }
      }
    }

    registos('pacientes', (m) {
      Paciente.fromJson(m);
      if (m['id'] is! String) throw const FormatException('');
    });
    registos('fichas', (m) {
      Ficha.fromJson(m);
      if (m['pacienteId'] is! String) throw const FormatException('');
    });
    registos('consentimentos', Consentimento.fromJson);
    registos('fotos', Foto.fromJson);
    registos('consultasObesidade', ConsultaObesidade.fromJson);
    registos('modelos', Modelo.fromJson);
    registos('consentimentosTrat', ConsentimentoTratamento.fromJson);
    registos('tratamentosRealizados', TratamentoRealizado.fromJson);
    registos('documentosPapel', DocumentoPapel.fromJson);
    final blobs = d['blobs'];
    if (blobs != null) {
      if (blobs is! Map) throw const FormatException('Cópia danificada.');
      for (final v in blobs.values) {
        if (v is! String) {
          throw const FormatException(
              'Cópia danificada: uma fotografia ou assinatura não pode ser '
              'lida. Nada foi alterado.');
        }
      }
    }
    final medicos = d['medicos'];
    if (medicos != null) {
      try {
        for (final j in jsonDecode(medicos as String) as List) {
          PerfilMedico.fromJson(Map<String, dynamic>.from(j as Map));
        }
      } catch (_) {
        throw const FormatException(
            'Cópia danificada: os dados dos médicos não podem ser lidos. '
            'Nada foi alterado.');
      }
    }
  }

  Future<void> _gravarCopia(Map<String, dynamic> d,
      {required bool substituir}) async {
    if (substituir) {
      await _pacientes.clear();
      await _fichas.clear();
      await _consentimentos.clear();
      await _fotos.clear();
      await _consultasOb.clear();
      await _modelos.clear();
      await _consTrat.clear();
      await _tratamentos.clear();
      await _papeis.clear();
      await _blobs.clear();
      await _meta.delete('assinaturaMedica');
      await _meta.delete('perfilMedico');
      await _meta.delete('medicos');
      await _meta.delete('medicoAtivo');
      _cache.clear();
    }
    List<Map<String, dynamic>> lista(String k) => ((d[k] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    for (final m in lista('pacientes')) {
      await _pacientes.put(m['id'] as String, jsonEncode(m));
    }
    for (final m in lista('fichas')) {
      await _fichas.put(m['pacienteId'] as String, jsonEncode(m));
    }
    for (final m in lista('consentimentos')) {
      await _consentimentos.put(m['id'] as String, jsonEncode(m));
    }
    for (final m in lista('fotos')) {
      await _fotos.put(m['id'] as String, jsonEncode(m));
    }
    for (final m in lista('consultasObesidade')) {
      await _consultasOb.put(m['id'] as String, jsonEncode(m));
    }
    for (final m in lista('modelos')) {
      await _modelos.put(m['id'] as String, jsonEncode(m));
    }
    for (final m in lista('consentimentosTrat')) {
      await _consTrat.put(m['id'] as String, jsonEncode(m));
    }
    for (final m in lista('tratamentosRealizados')) {
      await _tratamentos.put(m['id'] as String, jsonEncode(m));
    }
    for (final m in lista('documentosPapel')) {
      await _papeis.put(m['id'] as String, jsonEncode(m));
    }
    final blobs = Map<String, dynamic>.from((d['blobs'] as Map?) ?? const {});
    for (final e in blobs.entries) {
      await _blobs.put(e.key, base64Decode(e.value as String));
    }
    await _importarMedicos(d, blobs.keys.toSet());
    _cache.clear();
    // cópias antigas não têm modelos: repõe os originais
    if (_modelos.isEmpty) await _semearModelos(forcar: true);
    // cópias antigas podem ter modelos com o nome escrito no texto
    await _migrarModelosMedico(forcar: true);
  }

  /// Médicos de uma cópia: junta à lista os que ainda não existem.
  /// Aceita cópias novas (lista de médicos) e antigas (um só médico).
  Future<void> _importarMedicos(
      Map<String, dynamic> d, Set<String> blobsDaCopia) async {
    final vindos = <PerfilMedico>[];
    final lista = d['medicos'] as String?;
    if (lista != null) {
      for (final j in jsonDecode(lista) as List) {
        vindos.add(PerfilMedico.fromJson(Map<String, dynamic>.from(j as Map)));
      }
    } else if (d['perfilMedico'] is String) {
      final ass = d['assinaturaMedica'] as String?;
      vindos.add(PerfilMedico.fromJson(_m(d['perfilMedico'] as String)).com(
          id: _novoIdMedico(),
          assinatura: ass != null && blobsDaCopia.contains(ass) ? ass : null,
          semAssinatura: ass == null || !blobsDaCopia.contains(ass)));
    }
    if (vindos.isEmpty) return;
    final atuais = medicos;
    bool existe(PerfilMedico m) => atuais
        .any((a) => a.id == m.id || (a.nome == m.nome && a.cedula == m.cedula));
    final novos = [
      for (final m in vindos)
        if (!existe(m)) m
    ];
    if (novos.isEmpty) return;
    await _guardarLista([...atuais, ...novos]);
    if (perfilMedico == null || !_meta.containsKey('medicoAtivo')) {
      final ativo = d['medicoAtivo'] as String?;
      await definirMedicoAtivo(
          novos.any((m) => m.id == ativo) ? ativo! : novos.first.id);
    }
  }

  // ---------- ficheiros (fotos, assinaturas) ----------
  Future<void> guardarBlob(String chave, Uint8List bytes) async {
    await _blobs.put(chave, bytes);
    _cache[chave] = bytes;
  }

  Future<Uint8List?> lerBlob(String chave) async {
    final c = _cache[chave];
    if (c != null) return c;
    final b = await _blobs.get(chave);
    if (b != null) {
      if (_cache.length > 40) _cache.remove(_cache.keys.first);
      _cache[chave] = b;
    }
    return b;
  }

  Future<void> apagarBlob(String chave) async {
    _cache.remove(chave);
    await _blobs.delete(chave);
  }
}
