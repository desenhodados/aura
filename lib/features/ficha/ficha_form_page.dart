import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/interacao.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';
import '../../data/repositorio.dart';
import 'ficha_campos.dart';
import 'ficha_modelo.dart';
import '../../core/animacoes.dart';
import '../../core/haptica/haptica.dart';

/// Ficha em passos, com gravação automática.
class FichaFormPage extends ConsumerStatefulWidget {
  const FichaFormPage({super.key, required this.pacienteId, this.novo = false});
  final String pacienteId;
  final bool novo;
  @override
  ConsumerState<FichaFormPage> createState() => _FichaFormPageState();
}

class _FichaFormPageState extends ConsumerState<FichaFormPage> {
  late final Repositorio _repo;
  final Map<String, dynamic> _dados = {};
  final List<Map<String, String>> _trat = [];
  int _passo = 0;
  bool _paraTras = false; // sentido da animação entre passos
  bool _carregado = false;
  bool _alterado = false;
  Timer? _debounce;
  DateTime _ultimoPasso = DateTime.fromMillisecondsSinceEpoch(0);

  /// Muda de passo, ignorando um segundo toque imediato
  /// (um toque duplo em "Seguinte" saltava uma secção inteira).
  void _irPara(int passo) {
    final agora = DateTime.now();
    if (agora.difference(_ultimoPasso) < const Duration(milliseconds: 400)) {
      return;
    }
    _ultimoPasso = agora;
    FocusScope.of(context).unfocus();
    Haptica.toque();
    setState(() {
      _paraTras = passo < _passo;
      _passo = passo;
    });
  }

  int get _total => secoes.length + 1; // +1 = tratamentos propostos

  @override
  void initState() {
    super.initState();
    _repo = ref.read(repoProvider);
    _carregar();
  }

  Future<void> _carregar() async {
    final f = await _repo.lerFicha(widget.pacienteId);
    _dados.addAll(dadosDe(f));
    _trat.addAll(tratamentosDe(f));
    // retoma onde ficou da última vez (em vez de recomeçar no passo 1)
    final retomar = passoParaRetomar(_dados);
    if (!mounted) return;
    setState(() {
      _passo = retomar;
      _carregado = true;
    });
    if (retomar > 0) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Continua onde ficou: ${secoes[retomar].titulo}'),
        action: SnackBarAction(
          label: 'Ir ao início',
          onPressed: () {
            if (mounted) setState(() => _passo = 0);
          },
        ),
      ));
    }
  }

  void _alterou() {
    _alterado = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), _guardar);
  }

  Future<void> _guardar() async {
    _alterado = false;
    await _repo.guardarFicha(Ficha(
      pacienteId: widget.pacienteId,
      dadosJson: jsonEncode(_dados),
      tratamentosPropostosJson: jsonEncode(_trat),
      atualizadaEm: DateTime.now(),
    ));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    if (_carregado && _alterado) _guardar();
    super.dispose();
  }

  Future<void> _concluir() => umaVez(this, () async {
        _debounce?.cancel();
        try {
          await _guardar();
        } catch (e, st) {
          if (mounted) {
            await avisarErro(context,
                'Não foi possível guardar a ficha. Tente de novo.', e, st);
          }
          return;
        }
        if (!mounted) return;
        if (widget.novo) {
          await mostrarSucesso(context, 'Ficha concluída');
          if (!mounted) return;
          context.pushReplacement('/paciente/${widget.pacienteId}');
        } else {
          context.pop();
        }
      });

  @override
  Widget build(BuildContext context) {
    final ultimo = _passo == _total - 1;
    return Scaffold(
      appBar: AppBar(
        title: Text('Ficha de avaliação',
            style: fonteTitulo.copyWith(fontSize: 20)),
      ),
      body: !_carregado
          ? const AuraCarregar()
          : Column(
              children: [
                // a barra enche suavemente ao mudar de passo
                TweenAnimationBuilder<double>(
                  tween: Tween(end: (_passo + 1) / _total),
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v,
                    color: AuraCores.rosa,
                    backgroundColor: context.destaque,
                  ),
                ),
                Expanded(
                  child: TrocaAnimada(
                    chave: _passo,
                    paraTras: _paraTras,
                    child: ListView(
                      key: ValueKey(_passo),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      children: _passo < secoes.length
                          ? [
                              Text('Passo ${_passo + 1} de $_total',
                                  style: const TextStyle(
                                      color: AuraCores.textoSuave)),
                              const SizedBox(height: 4),
                              Text(secoes[_passo].titulo,
                                  style: fonteTitulo.copyWith(fontSize: 24)),
                              const SizedBox(height: 16),
                              ...secoes[_passo].campos.map(_campo),
                            ]
                          : _passoTratamentos(),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Row(
                      children: [
                        if (_passo > 0)
                          OutlinedButton(
                            onPressed: () => _irPara(_passo - 1),
                            child: const Text('Anterior'),
                          ),
                        const Spacer(),
                        FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: AuraCores.rosa),
                          onPressed:
                              ultimo ? _concluir : () => _irPara(_passo + 1),
                          child: Text(ultimo ? 'Concluir' : 'Seguinte'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  // ---------- campos ----------

  Widget _campo(Campo c) =>
      construirCampo(context, c, _dados, setState, _alterou);

  // ---------- tratamentos propostos ----------

  List<Widget> _passoTratamentos() => [
        Text('Passo $_total de $_total',
            style: const TextStyle(color: AuraCores.textoSuave)),
        const SizedBox(height: 4),
        Text('Tratamentos propostos',
            style: fonteTitulo.copyWith(fontSize: 24)),
        const SizedBox(height: 16),
        ..._trat.asMap().entries.map((e) => AuraCard(
              child: ListTile(
                title: Text(e.value['tratamento'] ?? ''),
                subtitle: Text(e.value['data'] ?? ''),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () {
                    setState(() => _trat.removeAt(e.key));
                    _alterou();
                  },
                ),
              ),
            )),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _adicionarTratamento,
          icon: const Icon(Icons.add),
          label: const Text('Adicionar tratamento'),
        ),
      ];

  Future<void> _adicionarTratamento() async {
    final ctrl = TextEditingController();
    var data = DateTime.now();
    final ok = await showDialog<bool>(
      context: context,
      // tocar fora não fecha: perdia-se o que estava escrito
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Tratamento proposto'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Tratamento'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(DateFormat('dd/MM/yyyy').format(data)),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx,
                    initialDate: data,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                    locale: const Locale('pt', 'PT'),
                  );
                  if (d != null) setD(() => data = d);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Adicionar')),
          ],
        ),
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      setState(() => _trat.add({
            'data': DateFormat('dd/MM/yyyy').format(data),
            'tratamento': ctrl.text.trim(),
          }));
      _alterou();
    }
  }
}
