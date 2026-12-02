import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/animacoes.dart';
import '../../core/interacao.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';

/// Lista dos médicos que usam esta app: adicionar, editar, assinatura,
/// escolher o médico ativo e remover.
class MedicosPage extends ConsumerWidget {
  const MedicosPage({super.key});

  Future<void> _remover(
      BuildContext context, WidgetRef ref, PerfilMedico m, bool ultimo) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remover ${m.nomeComTitulo}?'),
        content: Text(
          'Os dados e a assinatura deste médico/a são apagados desta app. '
          'Os documentos já assinados não mudam: mantêm o nome e a '
          'assinatura com que foram assinados.'
          '${ultimo ? '\n\nÉ o único médico registado: a seguir, a app pede '
              'os dados de um médico.' : ''}',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              style:
                  FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Remover')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(repoProvider).removerMedico(m.id);
      if (!context.mounted) return;
      if (ultimo) {
        context.go('/perfil/inicio');
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${m.nomeComTitulo} removido(a)')));
      }
    } catch (e, st) {
      if (context.mounted) {
        await avisarErro(context,
            'Não foi possível remover o médico. Tente de novo.', e, st);
      }
    }
  }

  Future<void> _tornarAtivo(
      BuildContext context, WidgetRef ref, PerfilMedico m) async {
    await ref.read(repoProvider).definirMedicoAtivo(m.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${m.nomeComTitulo} é agora o médico ativo')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(medicosProvider).valueOrNull ?? const [];
    final ativo = ref.watch(perfilMedicoProvider).valueOrNull;
    final suave = Theme.of(context).colorScheme.onSurfaceVariant;

    return Scaffold(
      appBar: AppBar(
        title: Text('Médicos', style: fonteTitulo.copyWith(fontSize: 20)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          Text(
            'O médico ativo aparece nos documentos novos (recomendações, '
            'PDFs e consentimento de imagens). Em cada consentimento '
            'informado pode escolher quem assina.',
            style: TextStyle(color: suave, height: 1.35),
          ),
          const SizedBox(height: 16),
          for (final (i, m) in lista.indexed)
            Entrada(
              key: ValueKey(m.id),
              ordem: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _CartaoMedico(
                  medico: m,
                  ativo: m.id == ativo?.id,
                  aoEditar: () => context.abrir('/perfil?medico=${m.id}'),
                  aoAssinatura: () =>
                      context.abrir('/assinatura-medica?medico=${m.id}'),
                  aoTornarAtivo: () => _tornarAtivo(context, ref, m),
                  aoRemover: () => _remover(context, ref, m, lista.length == 1),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AuraCores.rosa,
        foregroundColor: Colors.white,
        onPressed: () => context.abrir('/perfil/novo'),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Adicionar médico'),
      ),
    );
  }
}

class _CartaoMedico extends StatelessWidget {
  const _CartaoMedico({
    required this.medico,
    required this.ativo,
    required this.aoEditar,
    required this.aoAssinatura,
    required this.aoTornarAtivo,
    required this.aoRemover,
  });
  final PerfilMedico medico;
  final bool ativo;
  final VoidCallback aoEditar;
  final VoidCallback aoAssinatura;
  final VoidCallback aoTornarAtivo;
  final VoidCallback aoRemover;

  String get _iniciais {
    final p = medico.nome.trim().split(RegExp(r'\s+'));
    final a = p.first.isEmpty ? '?' : p.first[0];
    final b = p.length > 1 ? p.last[0] : '';
    return (a + b).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final suave = Theme.of(context).colorScheme.onSurfaceVariant;
    final temAssinatura = medico.assinatura != null;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: context.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
            color: ativo ? AuraCores.rosa : context.borda,
            width: ativo ? 1.5 : 1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: aoEditar,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: context.destaque,
                child: Text(_iniciais,
                    style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: context.escuro
                            ? AuraCores.rosaDourado
                            : AuraCores.texto)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(medico.nomeComTitulo,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                        if (ativo)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: AuraCores.rosa,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text('Ativo',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600)),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        'Cédula profissional nº ${medico.cedula}',
                        if ((medico.clinica ?? '').trim().isNotEmpty)
                          medico.clinica!.trim(),
                      ].join(' · '),
                      style: TextStyle(color: suave, fontSize: 13),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                            temAssinatura
                                ? Icons.check_circle
                                : Icons.warning_amber_rounded,
                            size: 16,
                            color: temAssinatura
                                ? const Color(0xFF7BA37B)
                                : context.alertaCor),
                        const SizedBox(width: 6),
                        Text(
                            temAssinatura
                                ? 'Assinatura guardada'
                                : 'Sem assinatura',
                            style: TextStyle(fontSize: 13, color: suave)),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Opções',
                onSelected: (v) {
                  if (v == 'ativo') aoTornarAtivo();
                  if (v == 'editar') aoEditar();
                  if (v == 'assinatura') aoAssinatura();
                  if (v == 'remover') aoRemover();
                },
                itemBuilder: (_) => [
                  if (!ativo)
                    const PopupMenuItem(
                      value: 'ativo',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.how_to_reg_outlined),
                        title: Text('Tornar médico ativo'),
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'editar',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.edit_outlined),
                      title: Text('Editar dados'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'assinatura',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.draw_outlined),
                      title: Text(temAssinatura
                          ? 'Alterar assinatura'
                          : 'Guardar assinatura'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'remover',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline, color: Colors.red),
                      title: Text('Remover médico',
                          style: TextStyle(color: Colors.red)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
