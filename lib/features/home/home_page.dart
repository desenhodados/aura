import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/aura_simbolo.dart';
import '../../core/aniversarios.dart';
import '../../core/aura_drawer.dart';
import '../../core/avatar_paciente.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';
import '../aniversarios/aniversarios_page.dart';
import '../ficha/ficha_modelo.dart';
import '../pacientes/apagar_paciente.dart';
import 'nova_ficha_sheet.dart';
import '../../core/interacao.dart';
import '../../core/animacoes.dart';
import '../../core/haptica/haptica.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pacientes = ref.watch(pacientesProvider);
    final progresso =
        ref.watch(progressoFichasProvider).valueOrNull ?? const <String, int>{};

    return Scaffold(
      drawer: const AuraDrawer(),
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const AuraSimbolo(tamanho: 38),
            const SizedBox(width: 8),
            Text('Aura',
                style: fonteTitulo.copyWith(fontSize: 26, letterSpacing: 4)),
          ],
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (v) => ref.read(pesquisaProvider.notifier).state = v,
              decoration: InputDecoration(
                hintText: 'Pesquisar por nome, telemóvel ou nº de utente',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: context.superficie,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide(color: context.borda),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(28),
                  borderSide: BorderSide(color: context.borda),
                ),
              ),
            ),
          ),
          // os avisos abrem e fecham suavemente
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            child: const Column(
              children: [_AvisoAniversarios(), _AvisoCopia(), _AvisoBloqueio()],
            ),
          ),
          Expanded(
            child: pacientes.when(
              loading: () => const AuraCarregar(),
              error: (e, _) {
                debugPrint('Aura: erro ao carregar pacientes: $e');
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Não foi possível carregar a lista de pacientes. '
                      'Feche e volte a abrir a app.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                );
              },
              data: (lista) => lista.isEmpty
                  ? const Entrada(child: _EstadoVazio())
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                      itemCount: lista.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      // os pacientes aparecem em cascata
                      itemBuilder: (_, i) => Entrada(
                        key: ValueKey(lista[i].id),
                        ordem: i,
                        child: _CartaoPaciente(lista[i],
                            seccoes: progresso[lista[i].id] ?? 0),
                      ),
                    ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AuraCores.rosa,
        foregroundColor: Colors.white,
        onPressed: () async {
          Haptica.acao();
          final id = await abrirIdentificacao(context);
          if (id != null && context.mounted)
            context.abrir('/paciente/$id/ficha?novo=1');
        },
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Nova ficha'),
      ),
    );
  }
}

class _CartaoPaciente extends ConsumerWidget {
  const _CartaoPaciente(this.p, {required this.seccoes});
  final Paciente p;

  /// Nº de secções da ficha já preenchidas.
  final int seccoes;

  int? get _idade {
    final n = p.dataNascimento;
    if (n == null) return null;
    final hoje = DateTime.now();
    var idade = hoje.year - n.year;
    if (hoje.month < n.month || (hoje.month == n.month && hoje.day < n.day)) {
      idade--;
    }
    return idade;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detalhes = [
      if (_idade != null) '$_idade anos',
      if (p.telemovel != null && p.telemovel!.isNotEmpty) p.telemovel!,
    ].join(' · ');

    return AuraCard(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: AvatarPaciente(p, raio: 24),
        title:
            Text(p.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(
          detalhes.isEmpty
              ? 'Criada a ${DateFormat('dd/MM/yyyy').format(p.criadoEm)}'
              : detalhes,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ProgressoFicha(seccoes),
            PopupMenuButton<String>(
              tooltip: 'Opções',
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.more_vert),
              onSelected: (v) {
                if (v == 'editar') context.abrir('/paciente/${p.id}/ficha');
                if (v == 'identificacao')
                  abrirIdentificacao(context, paciente: p);
                if (v == 'apagar')
                  apagarPacienteComConfirmacao(context, ref, p);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'editar',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.edit_outlined),
                    title: Text('Editar ficha'),
                  ),
                ),
                PopupMenuItem(
                  value: 'identificacao',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.badge_outlined),
                    title: Text('Editar identificação'),
                  ),
                ),
                PopupMenuItem(
                  value: 'apagar',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_outline, color: Colors.red),
                    title: Text('Apagar', style: TextStyle(color: Colors.red)),
                  ),
                ),
              ],
            ),
          ],
        ),
        onTap: () => context.abrir('/paciente/${p.id}'),
      ),
    );
  }
}

/// Ficha completa: visto verde. Incompleta: "Ficha 6/11", para lembrar
/// que ficou por acabar.
class _ProgressoFicha extends StatelessWidget {
  const _ProgressoFicha(this.n);
  final int n;

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        // muda com um pequeno "pop" quando o progresso muda
        duration: const Duration(milliseconds: 300),
        transitionBuilder: (filho, anim) => ScaleTransition(
          scale: CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
          child: FadeTransition(opacity: anim, child: filho),
        ),
        child: KeyedSubtree(key: ValueKey(n), child: _conteudo(context)),
      );

  Widget _conteudo(BuildContext context) {
    final total = secoes.length;
    if (n >= total) {
      return const Tooltip(
        message: 'Ficha completa',
        child: Icon(Icons.check_circle, color: Color(0xFF7BA37B)),
      );
    }
    return Tooltip(
      message:
          n == 0 ? 'Ficha por preencher' : '$n de $total secções preenchidas',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: context.destaque,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Ficha $n/$total',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _EstadoVazio extends StatelessWidget {
  const _EstadoVazio();
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: 0.8,
                child: const AuraSimbolo(tamanho: 150),
              ),
              const SizedBox(height: 12),
              Text('Ainda sem pacientes',
                  style: fonteTitulo.copyWith(fontSize: 22)),
              const SizedBox(height: 6),
              const Text(
                'Toque em "Nova ficha" para registar a primeira avaliação.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
}

/// Lembrete quando há dados e a última cópia tem mais de 7 dias (ou não existe).
class _AvisoCopia extends ConsumerWidget {
  const _AvisoCopia();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ultima = ref.watch(ultimaCopiaProvider).valueOrNull;
    final temDados =
        (ref.watch(pacientesProvider).valueOrNull ?? const []).isNotEmpty;
    final dias =
        ultima == null ? null : DateTime.now().difference(ultima).inDays;
    if (!temDados || (dias != null && dias < 7)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        // âmbar: há risco de perder dados (não é um simples lembrete)
        color: context.alertaFundo,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.alertaCor, width: 1.2),
        ),
        child: ListTile(
          dense: true,
          leading: Icon(Icons.warning_amber_rounded, color: context.alertaCor),
          title: Text(
              dias == null
                  ? 'Ainda não fez cópia de segurança'
                  : 'Última cópia há $dias dias',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text('Se perder o telemóvel, perde as fichas.'),
          trailing: TextButton(
            onPressed: () => context.abrir('/copia'),
            child: const Text('Fazer agora'),
          ),
        ),
      ),
    );
  }
}

/// Aviso quando há aniversários hoje ou nos próximos 7 dias.
class _AvisoAniversarios extends ConsumerWidget {
  const _AvisoAniversarios();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final todos = ref.watch(todosPacientesProvider).valueOrNull ?? [];
    final lista = proximosAniversarios(todos, DateTime.now(), dias: 7);
    if (lista.isEmpty) return const SizedBox.shrink();
    final hoje = lista.where((a) => a.dias == 0).toList();

    String titulo;
    if (hoje.length == 1) {
      titulo =
          'Hoje faz anos: ${hoje.first.paciente.nome} (${hoje.first.idade} anos)';
    } else if (hoje.length > 1) {
      titulo = 'Hoje fazem anos ${hoje.length} pacientes';
    } else {
      final a = lista.first;
      titulo =
          'Próximo aniversário: ${a.paciente.nome} · ${textoQuando(a.dias)}';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: AuraCard(
        color: context.destaque,
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.cake_outlined),
          title: Text(titulo),
          trailing: hoje.length == 1
              ? TextButton(
                  onPressed: () => abrirParabens(context, hoje.first.paciente),
                  child: const Text('Parabéns'),
                )
              : const Icon(Icons.chevron_right),
          onTap: () => context.abrir('/aniversarios'),
        ),
      ),
    );
  }
}

/// Sugere ativar o bloqueio (Face ID / impressão digital / padrão / PIN)
/// enquanto não estiver ativo e o aparelho o suportar.
class _AvisoBloqueio extends ConsumerWidget {
  const _AvisoBloqueio();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = ref.watch(estadoBloqueioProvider).valueOrNull;
    final temDados =
        (ref.watch(pacientesProvider).valueOrNull ?? const []).isNotEmpty;
    if (e == null || !e.disponivel || e.ativo || !temDados) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Card(
        color: context.alertaFundo,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.alertaCor, width: 1.2),
        ),
        child: ListTile(
          dense: true,
          leading: Icon(Icons.fingerprint, color: context.alertaCor),
          title: const Text('Proteja os dados dos pacientes',
              style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: const Text(
              'Peça Face ID, impressão digital ou PIN ao abrir a app.'),
          trailing: TextButton(
            onPressed: () => context.abrir('/configuracoes'),
            child: const Text('Ativar'),
          ),
        ),
      ),
    );
  }
}
