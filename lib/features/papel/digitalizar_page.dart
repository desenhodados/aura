import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../core/animacoes.dart';
import '../../core/haptica/haptica.dart';
import '../../core/interacao.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';
import '../home/nova_ficha_sheet.dart';

/// Digitalizar fichas e registos de tratamentos em papel: fotografa as
/// folhas (uma ou várias páginas) e guarda-as no paciente, encriptadas,
/// tal como as fotografias. Não lê o texto: as folhas ficam como imagem.
///
/// Sem [pacienteId] (aberto nas Configurações), começa por escolher o
/// paciente, ou criar um novo.
class DigitalizarPage extends ConsumerStatefulWidget {
  const DigitalizarPage({super.key, this.pacienteId});
  final String? pacienteId;

  @override
  ConsumerState<DigitalizarPage> createState() => _DigitalizarPageState();
}

class _DigitalizarPageState extends ConsumerState<DigitalizarPage> {
  late String? _pacienteId = widget.pacienteId;
  String _tipo = 'ficha';
  DateTime _data = DateTime.now();
  final _descricao = TextEditingController();
  final List<Uint8List> _paginas = [];
  bool _aGuardar = false;

  @override
  void dispose() {
    _descricao.dispose();
    super.dispose();
  }

  // ---------- paciente ----------
  Future<void> _escolherPaciente() async {
    final id = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => const _EscolherPaciente(),
    );
    if (id == null || !mounted) return;
    if (id == _novo) {
      final novo = await abrirIdentificacao(context);
      if (novo != null && mounted) setState(() => _pacienteId = novo);
    } else {
      setState(() => _pacienteId = id);
    }
  }

  // ---------- páginas ----------
  // Lado maior até 2000 px: o texto escrito à mão continua legível ao ampliar.
  static const _largura = 2000.0;
  static const _qualidade = 80;

  Future<void> _fotografar() => umaVez(this, () async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: _largura,
      imageQuality: _qualidade,
    );
    if (x == null) return;
    final b = await x.readAsBytes();
    if (!mounted) return;
    Haptica.acao();
    setState(() => _paginas.add(b));
  });

  Future<void> _galeria() => umaVez(this, () async {
    final xs = await ImagePicker().pickMultiImage(
      maxWidth: _largura,
      imageQuality: _qualidade,
    );
    if (xs.isEmpty) return;
    final novas = <Uint8List>[];
    for (final x in xs) {
      novas.add(await x.readAsBytes());
    }
    if (!mounted) return;
    Haptica.acao();
    setState(() => _paginas.addAll(novas));
  });

  void _mover(int de, int para) {
    if (para < 0 || para >= _paginas.length) return;
    Haptica.toque();
    setState(() => _paginas.insert(para, _paginas.removeAt(de)));
  }

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(1990),
      lastDate: DateTime.now(),
      locale: const Locale('pt', 'PT'),
      helpText: 'Data do documento em papel',
    );
    if (d != null) setState(() => _data = d);
  }

  // ---------- guardar ----------
  Future<void> _guardar() async {
    final pid = _pacienteId;
    if (pid == null || _paginas.isEmpty || _aGuardar) return;
    Haptica.acao();
    setState(() => _aGuardar = true);
    final repo = ref.read(repoProvider);
    final id = const Uuid().v4();
    final chaves = <String>[];
    try {
      for (var i = 0; i < _paginas.length; i++) {
        final chave = 'papel_${id}_$i';
        await repo.guardarBlob(chave, _paginas[i]);
        chaves.add(chave);
      }
      final descricao = _descricao.text.trim();
      await repo.guardarDocumentoPapel(
        DocumentoPapel(
          id: id,
          pacienteId: pid,
          tipo: _tipo,
          descricao: descricao.isEmpty ? null : descricao,
          data: _data,
          paginas: chaves,
          criadoEm: DateTime.now(),
        ),
      );
    } catch (e, st) {
      // não deixa páginas soltas de um documento que não ficou guardado
      for (final c in chaves) {
        try {
          await repo.apagarBlob(c);
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() => _aGuardar = false);
      await avisarErro(
        context,
        'Não foi possível guardar o documento. Tente de novo.',
        e,
        st,
      );
      return;
    }
    if (!mounted) return;
    final n = _paginas.length;
    _paginas.clear(); // já guardado: sair não pede confirmação
    await mostrarSucesso(
      context,
      'Documento guardado',
      subtitulo: n == 1 ? '1 página' : '$n páginas',
    );
    if (!mounted) return;
    if (widget.pacienteId != null) {
      context.pop();
    } else {
      context.pushReplacement('/paciente/$pid/papeis');
    }
  }

  @override
  Widget build(BuildContext context) {
    final suave = Theme.of(context).colorScheme.onSurfaceVariant;
    final pid = _pacienteId;
    final paciente = pid == null
        ? null
        : ref.watch(pacienteProvider(pid)).valueOrNull;
    final podeGuardar = pid != null && _paginas.isNotEmpty && !_aGuardar;

    return ProtegerSaida(
      alterado: _paginas.isNotEmpty && !_aGuardar,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            'Digitalizar papel',
            style: fonteTitulo.copyWith(fontSize: 20),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text(
              'Fotografe as fichas e os registos de tratamentos em papel. '
              'As folhas ficam guardadas no paciente, encriptadas neste '
              'aparelho, e entram no backup.',
              style: TextStyle(color: suave, height: 1.35),
            ),
            const SizedBox(height: 16),

            // 1. Paciente
            if (widget.pacienteId == null) ...[
              const _Titulo('1. Paciente'),
              AuraCard(
                child: ListTile(
                  leading: Icon(
                    paciente == null
                        ? Icons.person_search_outlined
                        : Icons.person_outline,
                  ),
                  title: Text(paciente?.nome ?? 'Escolher paciente'),
                  subtitle: Text(
                    paciente == null
                        ? 'Um paciente que já existe, ou um novo'
                        : 'Toque para trocar',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _aGuardar ? null : _escolherPaciente,
                ),
              ),
              const SizedBox(height: 20),
            ],

            // 2. Documento
            _Titulo(widget.pacienteId == null ? '2. Documento' : 'Documento'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in DocumentoPapel.tipos.entries)
                  ChoiceChip(
                    label: Text(e.value),
                    selected: _tipo == e.key,
                    onSelected: (_) {
                      Haptica.toque();
                      setState(() => _tipo = e.key);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descricao,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Descrição (opcional)',
                hintText: 'Ex.: ficha de 2023, tratamentos de 2024',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _escolherData,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                'Data do documento: ${DateFormat('dd/MM/yyyy').format(_data)}',
              ),
            ),
            const SizedBox(height: 20),

            // 3. Páginas
            _Titulo(widget.pacienteId == null ? '3. Páginas' : 'Páginas'),
            Text(
              'Dica: pouse a folha numa mesa com boa luz e fotografe de cima, '
              'com a folha a ocupar todo o ecrã. Se já tem as folhas '
              'fotografadas, toque em "Da galeria" e escolha várias de uma vez.',
              style: TextStyle(color: suave, fontSize: 13, height: 1.35),
            ),
            const SizedBox(height: 12),
            if (_paginas.isNotEmpty)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 170,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.72,
                ),
                itemCount: _paginas.length,
                itemBuilder: (_, i) => _Miniatura(
                  bytes: _paginas[i],
                  numero: i + 1,
                  aoRemover: () {
                    Haptica.toque();
                    setState(() => _paginas.removeAt(i));
                  },
                  aoAntes: i > 0 ? () => _mover(i, i - 1) : null,
                  aoDepois: i < _paginas.length - 1
                      ? () => _mover(i, i + 1)
                      : null,
                ),
              ),
            if (_paginas.isNotEmpty) const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AuraCores.rosa,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _aGuardar ? null : _fotografar,
                    icon: const Icon(Icons.document_scanner_outlined),
                    label: Text(
                      _paginas.isEmpty
                          ? 'Fotografar página'
                          : 'Fotografar outra página',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    onPressed: _aGuardar ? null : _galeria,
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Da galeria'),
                  ),
                ),
              ],
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AuraCores.rosa,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: podeGuardar ? _guardar : null,
              child: Text(
                _aGuardar
                    ? 'A guardar...'
                    : pid == null
                    ? 'Escolha o paciente'
                    : _paginas.isEmpty
                    ? 'Fotografe pelo menos uma página'
                    : 'Guardar documento (${_paginas.length} '
                          '${_paginas.length == 1 ? 'página' : 'páginas'})',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Titulo extends StatelessWidget {
  const _Titulo(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(texto, style: fonteTitulo.copyWith(fontSize: 18)),
  );
}

class _Miniatura extends StatelessWidget {
  const _Miniatura({
    required this.bytes,
    required this.numero,
    required this.aoRemover,
    this.aoAntes,
    this.aoDepois,
  });
  final Uint8List bytes;
  final int numero;
  final VoidCallback aoRemover;
  final VoidCallback? aoAntes;
  final VoidCallback? aoDepois;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: context.destaque,
          child: Image.memory(bytes, fit: BoxFit.cover, cacheWidth: 400),
        ),
        Positioned(
          top: 4,
          right: 4,
          child: IconButton.filled(
            tooltip: 'Remover página',
            style: IconButton.styleFrom(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
            ),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close, size: 18),
            onPressed: aoRemover,
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            color: Colors.black54,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Mover para trás',
                  color: Colors.white,
                  disabledColor: Colors.white24,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_left),
                  onPressed: aoAntes,
                ),
                Expanded(
                  child: Text(
                    'Página $numero',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5),
                  ),
                ),
                IconButton(
                  tooltip: 'Mover para a frente',
                  color: Colors.white,
                  disabledColor: Colors.white24,
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.chevron_right),
                  onPressed: aoDepois,
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

const _novo = '__novo__';

/// Lista de pacientes com pesquisa; devolve o id escolhido, ou [_novo].
class _EscolherPaciente extends ConsumerStatefulWidget {
  const _EscolherPaciente();
  @override
  ConsumerState<_EscolherPaciente> createState() => _EscolherPacienteState();
}

class _EscolherPacienteState extends ConsumerState<_EscolherPaciente> {
  String _termo = '';

  @override
  Widget build(BuildContext context) {
    final todos = ref.watch(todosPacientesProvider).valueOrNull ?? const [];
    final t = _termo.trim().toLowerCase();
    final lista = t.isEmpty
        ? todos
        : todos
              .where(
                (p) =>
                    p.nome.toLowerCase().contains(t) ||
                    (p.telemovel ?? '').contains(t) ||
                    (p.numeroUtente ?? '').contains(t),
              )
              .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Escolher paciente',
              style: fonteTitulo.copyWith(fontSize: 20),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _termo = v),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Pesquisar por nome, telemóvel ou nº de utente',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
            ),
          ),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: AuraCores.rosa,
              foregroundColor: Colors.white,
              child: Icon(Icons.person_add_alt_1),
            ),
            title: const Text('Novo paciente'),
            subtitle: const Text('Criar a identificação e depois digitalizar'),
            onTap: () => Navigator.pop(context, _novo),
          ),
          const Divider(height: 1),
          Expanded(
            child: lista.isEmpty
                ? Center(
                    child: Text(
                      todos.isEmpty
                          ? 'Ainda não há pacientes.'
                          : 'Nenhum paciente encontrado.',
                      style: const TextStyle(color: AuraCores.textoSuave),
                    ),
                  )
                : ListView.builder(
                    itemCount: lista.length,
                    itemBuilder: (_, i) {
                      final p = lista[i];
                      return ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: Text(p.nome),
                        subtitle: (p.telemovel ?? '').isEmpty
                            ? null
                            : Text(p.telemovel!),
                        onTap: () => Navigator.pop(context, p.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
