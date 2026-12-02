import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:signature/signature.dart';
import '../../core/aura_simbolo.dart';
import '../../core/interacao.dart';
import '../../core/medico.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';
import '../legal/legal_page.dart';
import '../../core/animacoes.dart';
import '../../core/haptica/haptica.dart';

/// Dados de um médico/a.
///
/// - Primeiro arranque ([inicio]) e "Adicionar médico" ([novo]): assistente
///   em dois passos: 1. dados profissionais; 2. assinatura (opcional).
/// - Editar ([medicoId], ou o médico ativo se null): só os dados.
class PerfilPage extends ConsumerStatefulWidget {
  const PerfilPage(
      {super.key, this.inicio = false, this.novo = false, this.medicoId});
  final bool inicio;
  final bool novo;
  final String? medicoId;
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
  bool _tentou = false; // já tentou avançar/guardar (para mostrar avisos)
  int _passo = 0; // no assistente: 0 = dados, 1 = assinatura
  String _id = ''; // médico a editar ('' = novo)

  /// Assistente em dois passos (primeiro arranque ou novo médico).
  bool get _assistente => widget.inicio || widget.novo;
  final _scroll = ScrollController();

  /// Muda de passo e volta ao topo da página.
  void _irParaPasso(int passo) {
    setState(() => _passo = passo);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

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
    final repo = ref.read(repoProvider);
    final p = widget.novo
        ? null
        : (widget.medicoId != null
            ? repo.medico(widget.medicoId!)
            : repo.perfilMedico);
    _id = p?.id ?? '';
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
    _scroll.dispose();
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
          id: _id,
          cedula: _cedula.text.trim(),
          clinica: _opcional(_clinica),
          telefone: _opcional(_telefone),
          email: _opcional(_email),
        );

  /// Valida os dados profissionais e mostra os avisos.
  bool _validarDados() {
    setState(() => _tentou = true);
    final valido = _form.currentState?.validate() ?? false;
    return valido && _feminino != null;
  }

  void _continuar() {
    if (!_validarDados()) return;
    FocusScope.of(context).unfocus();
    Haptica.acao();
    _irParaPasso(1);
  }

  /// Guarda os dados (e a assinatura, se [comAssinatura] e existir).
  Future<void> _guardar({bool comAssinatura = false}) async {
    if (_aGuardar) return;
    if (!_assistente && !_validarDados()) return;
    Haptica.acao();
    setState(() => _aGuardar = true);
    final String id;
    try {
      final repo = ref.read(repoProvider);
      id = await repo.guardarMedico(_perfil!);
      if (comAssinatura && _sig.isNotEmpty) {
        final png = await _sig.toPngBytes();
        if (png != null) await repo.guardarAssinaturaMedica(png, medicoId: id);
      }
    } catch (e, st) {
      if (!mounted) return;
      setState(() => _aGuardar = false);
      await avisarErro(
          context, 'Não foi possível guardar os dados. Tente de novo.', e, st);
      return;
    }
    if (!mounted) return;
    if (widget.inicio) {
      await mostrarSucesso(context, 'Tudo pronto!',
          subtitulo: 'Bem-vindo(a), ${_perfil!.nomeComTitulo}.');
      if (mounted) context.go('/');
      return;
    }
    if (widget.novo) {
      await mostrarSucesso(context, '${_perfil!.nomeComTitulo} adicionado(a)');
      if (!mounted) return;
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Dados guardados')));
    }
    // aberto a partir da lista de médicos: volta lá; se não houver ecrã
    // anterior (ex.: endereço aberto diretamente), vai para a lista
    if (context.canPop()) {
      context.pop(id);
    } else {
      context.go('/medicos');
    }
  }

  // ---------------------------------------------------------------------
  // Peças do ecrã
  // ---------------------------------------------------------------------

  InputDecoration _decoracao(String rotulo, IconData icone,
          {String? ajuda, String? exemplo}) =>
      InputDecoration(
        labelText: rotulo,
        hintText: exemplo,
        helperText: ajuda,
        prefixIcon: Icon(icone),
        filled: true,
        fillColor: context.superficie,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  /// Cartão com título (e subtítulo) para agrupar campos.
  Widget _cartao({
    required IconData icone,
    required String titulo,
    String? subtitulo,
    required List<Widget> filhos,
  }) =>
      AuraCard(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icone,
                      size: 20,
                      color: Theme.of(context).colorScheme.onSurfaceVariant),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(titulo,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              if (subtitulo != null)
                Padding(
                  padding: const EdgeInsets.only(left: 30, top: 2),
                  child: Text(subtitulo,
                      style: TextStyle(
                          fontSize: 13,
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                ),
              const SizedBox(height: 14),
              ...filhos,
            ],
          ),
        ),
      );

  /// Cabeçalho do assistente: símbolo e boas-vindas (só no primeiro
  /// arranque) e os passos.
  Widget _cabecalho() {
    final suave = Theme.of(context).colorScheme.onSurfaceVariant;
    Widget etapa(int n, String nome) {
      final ativa = _passo == n - 1;
      final feita = _passo > n - 1;
      return Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              height: 4,
              decoration: BoxDecoration(
                color: ativa || feita ? AuraCores.rosa : context.destaque,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 6),
            Text('$n. $nome',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: ativa ? FontWeight.w700 : FontWeight.w500,
                  color: ativa ? null : suave,
                )),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.inicio) ...[
          const SizedBox(height: 8),
          const Center(child: AuraSimbolo(tamanho: 72)),
          const SizedBox(height: 6),
          Text('Bem-vindo(a) à Aura',
              textAlign: TextAlign.center,
              style: fonteTitulo.copyWith(fontSize: 26)),
          const SizedBox(height: 6),
          Text(
            'Configure o seu perfil profissional. Estes dados identificam-no(a) '
            'nos consentimentos, nas recomendações e nos documentos PDF.',
            textAlign: TextAlign.center,
            style: TextStyle(color: suave, height: 1.35),
          ),
          const SizedBox(height: 20),
        ] else ...[
          Text(
            'Os dados e a assinatura do novo médico/a ficam guardados nesta '
            'app. Pode escolher quem assina em cada consentimento.',
            style: TextStyle(color: suave, height: 1.35),
          ),
          const SizedBox(height: 16),
        ],
        Row(
          children: [
            etapa(1, 'Dados profissionais'),
            const SizedBox(width: 10),
            etapa(2, 'Assinatura'),
          ],
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  /// Passo 1 (e página de Configurações): dados profissionais.
  List<Widget> _camposDados() {
    final perfil = _perfil;
    final nomeOk = _nome.text.trim().isNotEmpty;
    const espaco = SizedBox(height: 12);
    return [
      _cartao(
        icone: Icons.badge_outlined,
        titulo: 'Identificação profissional',
        subtitulo: 'Obrigatório',
        filhos: [
          Text('Tratamento nos documentos',
              style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 6),
          SegmentedButton<bool>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: true, label: Text('Médica · Dra.')),
              ButtonSegment(value: false, label: Text('Médico · Dr.')),
            ],
            selected: _feminino == null ? <bool>{} : {_feminino!},
            onSelectionChanged: (s) {
              Haptica.toque();
              setState(() => _feminino = s.isEmpty ? null : s.first);
            },
          ),
          // Sempre presente (vazio sem erro): se aparecesse e desaparecesse,
          // os campos abaixo eram recriados e perdiam os avisos e o cursor.
          Padding(
            padding: const EdgeInsets.only(top: 6, left: 12),
            child: Text(_feminino == null && _tentou ? 'Escolha uma opção' : '',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.error, fontSize: 12)),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _nome,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: _decoracao('Nome completo', Icons.person_outline,
                exemplo: 'Ex.: Clara Jorge', ajuda: 'Sem "Dr." nem "Dra."'),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Indique o nome' : null,
          ),
          espaco,
          TextFormField(
            controller: _cedula,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.next,
            decoration: _decoracao(
                'Nº da cédula profissional', Icons.verified_user_outlined,
                ajuda: 'Ordem dos Médicos'),
            validator: (v) => (v ?? '').trim().isEmpty
                ? 'Indique o nº da cédula profissional'
                : null,
          ),
          espaco,
        ],
      ),
      const SizedBox(height: 12),
      _cartao(
        icone: Icons.apartment_outlined,
        titulo: 'Clínica e contactos',
        subtitulo: 'Opcional · aparecem no cabeçalho dos PDFs',
        filhos: [
          TextFormField(
            controller: _clinica,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: _decoracao('Clínica', Icons.local_hospital_outlined),
          ),
          espaco,
          TextFormField(
            controller: _telefone,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.next,
            decoration: _decoracao('Telefone', Icons.phone_outlined),
          ),
          espaco,
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            decoration: _decoracao('E-mail', Icons.alternate_email),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return null;
              return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)
                  ? null
                  : 'E-mail inválido';
            },
          ),
          espaco,
        ],
      ),
      // com chave: aparece/desaparece sem afetar o que está à volta
      KeyedSubtree(
        key: const ValueKey('previsualizacao'),
        child: perfil != null && nomeOk
            ? Padding(
                padding: const EdgeInsets.only(top: 12),
                child: AuraCard(
                  color: context.destaque,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.visibility_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Pré-visualização num consentimento',
                                style: TextStyle(fontWeight: FontWeight.w600)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          substituirMarcadoresMedico(
                              '"Que {a_dra} {nome_medico}, com cédula '
                              'profissional nº {cedula}, me explicou… A minha '
                              'consulta com {a_dra} {nome_medico} e a conversa '
                              'com {ela}…"',
                              perfil),
                          style: const TextStyle(
                              fontStyle: FontStyle.italic, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            : const SizedBox.shrink(),
      ),
    ];
  }

  /// Passo 2 do primeiro arranque: assinatura.
  List<Widget> _camposAssinatura() {
    final perfil = _perfil;
    final suave = Theme.of(context).colorScheme.onSurfaceVariant;
    return [
      _cartao(
        icone: Icons.draw_outlined,
        titulo: widget.novo && perfil != null
            ? 'Assinatura de ${perfil.nomeComTitulo}'
            : 'A sua assinatura',
        subtitulo: 'Colocada automaticamente nos consentimentos informados',
        filhos: [
          Container(
            decoration: BoxDecoration(
              border: Border.all(color: context.borda, width: 1.2),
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
                    height: 220,
                    backgroundColor: Colors.white,
                  ),
                  if (_sig.isEmpty)
                    const Positioned.fill(
                      child: IgnorePointer(
                        child: Center(
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.gesture,
                                  color: Colors.black38, size: 20),
                              SizedBox(width: 8),
                              Text('Assine aqui com o dedo',
                                  style: TextStyle(color: Colors.black45)),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // como fica por baixo da assinatura nos documentos
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Column(
              children: [
                Divider(height: 1, color: suave.withValues(alpha: 0.5)),
                const SizedBox(height: 6),
                Text(
                  perfil == null
                      ? 'Assinatura do Médico/a'
                      : 'Assinatura do Médico/a · ${perfil.identificacao}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: suave),
                ),
              ],
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _sig.isEmpty ? null : _sig.clear,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Limpar'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Text(
        'Pode também assinar mais tarde em Configurações › Médicos.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: suave),
      ),
    ];
  }

  ButtonStyle get _estiloPrincipal => FilledButton.styleFrom(
        backgroundColor: AuraCores.rosa,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );

  /// Botões fixos no fundo do ecrã (não ficam escondidos no fim da lista).
  Widget _barraBotoes() {
    final List<Widget> botoes;
    if (!_assistente) {
      botoes = [
        FilledButton(
          style: _estiloPrincipal,
          onPressed: _aGuardar ? null : () => _guardar(),
          child: Text(_aGuardar ? 'A guardar...' : 'Guardar'),
        ),
      ];
    } else if (_passo == 0) {
      botoes = [
        FilledButton.icon(
          style: _estiloPrincipal,
          onPressed: _continuar,
          iconAlignment: IconAlignment.end,
          icon: const Icon(Icons.arrow_forward),
          label: const Text('Continuar para a assinatura'),
        ),
      ];
    } else {
      botoes = [
        Row(
          children: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _aGuardar ? null : () => _irParaPasso(0),
              child: const Text('Voltar'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                style: _estiloPrincipal,
                onPressed: _aGuardar || _sig.isEmpty
                    ? null
                    : () => _guardar(comAssinatura: true),
                child: Text(_aGuardar ? 'A guardar...' : 'Concluir'),
              ),
            ),
          ],
        ),
        TextButton(
          onPressed: _aGuardar ? null : () => _guardar(),
          child: const Text('Assinar mais tarde'),
        ),
        if (widget.inicio) ...[
          const Text(
            'Ao concluir, aceita os Termos de Utilização e a Política de '
            'Privacidade da Aura.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
          const LigacoesLegais(),
        ],
      ];
    }
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: botoes,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final assinatura = _assistente && _passo == 1;
    final corpo = Form(
      key: _form,
      // depois da 1ª tentativa, os avisos atualizam-se enquanto se escreve
      autovalidateMode: _tentou
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: ListView(
        controller: _scroll,
        physics: _desenhando ? const NeverScrollableScrollPhysics() : null,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (_assistente) _cabecalho(),
          if (!_assistente) ...[
            Text(
              'Estes dados aparecem nos consentimentos, nas recomendações e '
              'nos PDFs. Os documentos já assinados não mudam.',
              style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
          ],
          TrocaAnimada(
            chave: assinatura,
            paraTras: !assinatura,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: assinatura ? _camposAssinatura() : _camposDados(),
            ),
          ),
        ],
      ),
    );

    final pagina = Scaffold(
      appBar: widget.inicio
          ? null
          : AppBar(
              title: Text(
                  widget.novo
                      ? 'Adicionar médico'
                      : (widget.medicoId == null
                          ? 'Os seus dados'
                          : 'Dados do médico'),
                  style: fonteTitulo.copyWith(fontSize: 20)),
            ),
      body: SafeArea(bottom: false, child: corpo),
      bottomNavigationBar: _barraBotoes(),
    );

    // Primeiro arranque: não há para onde voltar; "voltar" no passo 2
    // regressa ao passo 1.
    if (widget.novo) {
      // novo médico: no passo 2 "voltar" regressa ao passo 1; no passo 1
      // pergunta antes de perder o que foi escrito
      return PopScope(
        canPop: _passo == 0 && (!_alterado || _aGuardar),
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop || _aGuardar) return;
          if (_passo == 1) {
            _irParaPasso(0);
          } else if (await confirmarSairSemGuardar(context) &&
              context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child: pagina,
      );
    }
    if (widget.inicio) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _passo == 1 && !_aGuardar) {
            _irParaPasso(0);
          }
        },
        child: pagina,
      );
    }
    return ProtegerSaida(alterado: _alterado && !_aGuardar, child: pagina);
  }
}
