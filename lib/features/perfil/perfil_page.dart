import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:signature/signature.dart';
import '../../core/interacao.dart';
import '../../core/medico.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';
import '../legal/legal_page.dart';

/// Dados do médico/a: pedidos no primeiro arranque ([inicio] = true) e
/// editáveis depois em Configurações. Usados em todos os documentos.
class PerfilPage extends ConsumerStatefulWidget {
  const PerfilPage({super.key, this.inicio = false});
  final bool inicio;
  @override
  ConsumerState<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends ConsumerState<PerfilPage> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _nome;
  late final TextEditingController _cedula;
  late final TextEditingController _clinica;
  late final TextEditingController _telefone;
  late final TextEditingController _email;
  bool? _feminino;
  bool _aGuardar = false;
  bool _tentou = false; // já carregou em Guardar (para mostrar avisos)

  // Assinatura (só no primeiro arranque; depois faz-se em Configurações).
  final _sig = SignatureController(
    penStrokeWidth: 3,
    penColor: Colors.black,
    exportBackgroundColor: Colors.white,
  );
  bool _desenhando = false; // bloqueia o scroll enquanto assina
  late final String _original;

  List<TextEditingController> get _campos =>
      [_nome, _cedula, _clinica, _telefone, _email];

  String _estado() =>
      [for (final c in _campos) c.text.trim(), '$_feminino'].join('|');

  bool get _alterado => _estado() != _original;

  @override
  void initState() {
    super.initState();
    final p = ref.read(repoProvider).perfilMedico;
    _nome = TextEditingController(text: p?.nome ?? '');
    _cedula = TextEditingController(text: p?.cedula ?? '');
    _clinica = TextEditingController(text: p?.clinica ?? '');
    _telefone = TextEditingController(text: p?.telefone ?? '');
    _email = TextEditingController(text: p?.email ?? '');
    _feminino = p?.feminino;
    _original = _estado();
    for (final c in _campos) {
      c.addListener(_atualizar);
    }
    _sig.addListener(_atualizar);
  }

  void _atualizar() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in _campos) {
      c.dispose();
    }
    _sig.dispose();
    super.dispose();
  }

  String? _opcional(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  PerfilMedico? get _perfil => _feminino == null
      ? null
      : PerfilMedico(
          nome: _nome.text.trim(),
          feminino: _feminino!,
          cedula: _cedula.text.trim(),
          clinica: _opcional(_clinica),
          telefone: _opcional(_telefone),
          email: _opcional(_email),
        );

  Future<void> _guardar() async {
    if (_aGuardar) return;
    setState(() => _tentou = true);
    final valido = _form.currentState!.validate();
    if (_feminino == null) return; // mostra o aviso "Escolhe uma opção"
    if (!valido) return;
    setState(() => _aGuardar = true);
    try {
      final repo = ref.read(repoProvider);
      await repo.guardarPerfilMedico(_perfil!);
      // assinatura feita no ecrã de boas-vindas (opcional)
      if (widget.inicio && _sig.isNotEmpty) {
        final png = await _sig.toPngBytes();
        if (png != null) await repo.guardarAssinaturaMedica(png);
      }
      if (!mounted) return;
      if (widget.inicio) {
        context.go('/');
      } else {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Dados guardados')));
        context.pop();
      }
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _aGuardar = false);
      await avisarErro(
          context, 'Não foi possível guardar os dados. Tenta de novo.', e, st);
    }
  }

  Widget _seccaoAssinatura() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text('A sua assinatura (opcional)',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              TextButton.icon(
                onPressed: _sig.isEmpty ? null : _sig.clear,
                icon: const Icon(Icons.refresh),
                label: const Text('Limpar'),
              ),
            ],
          ),
          const Text(
            'Aparece nos consentimentos informados. Podes fazê-la agora ou '
            'mais tarde em Configurações > A sua assinatura.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: AuraCores.rosaDourado),
              borderRadius: BorderRadius.circular(12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Listener(
              onPointerDown: (_) => setState(() => _desenhando = true),
              onPointerUp: (_) => setState(() => _desenhando = false),
              onPointerCancel: (_) => setState(() => _desenhando = false),
              child: Stack(
                children: [
                  Signature(
                    controller: _sig,
                    height: 180,
                    backgroundColor: Colors.white,
                  ),
                  if (_sig.isEmpty)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: Text('Assina aqui com o dedo',
                              style: TextStyle(color: Colors.black38)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final perfil = _perfil;
    final nomeOk = _nome.text.trim().isNotEmpty;
    const espaco = SizedBox(height: 12);

    final corpo = Form(
      key: _form,
      child: ListView(
        physics: _desenhando ? const NeverScrollableScrollPhysics() : null,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            widget.inicio
                ? 'Antes de começar, indica os teus dados. Aparecem nos '
                    'consentimentos, nas recomendações e nos PDFs.'
                : 'Estes dados aparecem nos consentimentos, nas recomendações '
                    'e nos PDFs. Os documentos já assinados não mudam.',
          ),
          const SizedBox(height: 16),
          const Text('Nos documentos aparece como',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Médica · Dra.')),
              ButtonSegment(value: false, label: Text('Médico · Dr.')),
            ],
            selected: _feminino == null ? <bool>{} : {_feminino!},
            onSelectionChanged: (s) =>
                setState(() => _feminino = s.isEmpty ? null : s.first),
          ),
          // Sempre presente (vazio quando não há erro): se aparecesse e
          // desaparecesse, os campos abaixo eram recriados e perdiam os
          // avisos e o cursor.
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 12),
            child: Text(_feminino == null && _tentou ? 'Escolhe uma opção' : '',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.error, fontSize: 12)),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _nome,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nome (sem Dr./Dra.)',
              hintText: 'Ex.: Clara Jorge',
              border: OutlineInputBorder(),
            ),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Indica o nome' : null,
          ),
          espaco,
          TextFormField(
            controller: _cedula,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Nº da cédula profissional',
              border: OutlineInputBorder(),
            ),
            validator: (v) => (v ?? '').trim().isEmpty
                ? 'Indica o nº da cédula profissional'
                : null,
          ),
          espaco,
          TextFormField(
            controller: _clinica,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Clínica (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          espaco,
          TextFormField(
            controller: _telefone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'Telefone (opcional)',
              border: OutlineInputBorder(),
            ),
          ),
          espaco,
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'E-mail (opcional)',
              border: OutlineInputBorder(),
            ),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return null;
              return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                  ? null
                  : 'E-mail inválido';
            },
          ),
          if (perfil != null && nomeOk) ...[
            const SizedBox(height: 16),
            AuraCard(
              color: context.destaque,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Exemplo num consentimento',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(substituirMarcadoresMedico(
                        '"Que {a_dra} {nome_medico}, com cédula profissional '
                        'nº {cedula}, me explicou… A minha consulta com '
                        '{a_dra} {nome_medico} e a conversa com {ela}…"',
                        perfil)),
                  ],
                ),
              ),
            ),
          ],
          if (widget.inicio)
            // com chave: o exemplo acima aparece/desaparece e a assinatura
            // não pode ser recriada a meio
            KeyedSubtree(
              key: const ValueKey('assinatura'),
              child: _seccaoAssinatura(),
            ),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AuraCores.rosa,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            onPressed: _aGuardar ? null : _guardar,
            child: Text(_aGuardar
                ? 'A guardar...'
                : (widget.inicio ? 'Guardar e começar' : 'Guardar')),
          ),
          if (widget.inicio) ...[
            const SizedBox(height: 12),
            const Text(
              'Ao guardar, aceitas os Termos de Utilização e a Política de '
              'Privacidade da Aura.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13),
            ),
            const LigacoesLegais(),
          ],
        ],
      ),
    );

    final pagina = Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !widget.inicio,
        title: Text(widget.inicio ? 'Bem-vindo(a) à Aura' : 'Os seus dados',
            style: fonteTitulo.copyWith(fontSize: 20)),
      ),
      body: corpo,
    );

    // No primeiro arranque não há para onde voltar: "voltar" não faz nada.
    if (widget.inicio) return PopScope(canPop: false, child: pagina);
    return ProtegerSaida(alterado: _alterado && !_aGuardar, child: pagina);
  }
}
