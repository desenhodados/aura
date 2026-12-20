import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/animacoes.dart';
import '../../core/imagem_blob.dart';
import '../../core/interacao.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';

/// Documentos em papel digitalizados de um paciente.
class PapeisPage extends ConsumerWidget {
  const PapeisPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(documentosPapelProvider(id)).valueOrNull;
    final nome = ref.watch(pacienteProvider(id)).valueOrNull?.nome;
    final fmt = DateFormat('dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Documentos em papel',
          style: fonteTitulo.copyWith(fontSize: 20),
        ),
      ),
      body: lista == null
          ? const AuraCarregar()
          : lista.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Ainda não há documentos em papel'
                  '${nome == null ? '' : ' de $nome'}.\n'
                  'Toque em "Digitalizar" para fotografar fichas ou '
                  'registos de tratamentos.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: AuraCores.textoSuave,
                    height: 1.4,
                  ),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
              children: [
                for (final (i, d) in lista.indexed)
                  Entrada(
                    key: ValueKey(d.id),
                    ordem: i,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: AuraCard(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => VerPapelPage(doc: d),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: ImagemBlob(
                                    d.paginas.first,
                                    largura: 64,
                                    altura: 86,
                                    cacheWidth: 200,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        d.titulo,
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${fmt.format(d.data)} · '
                                        '${d.paginas.length} '
                                        '${d.paginas.length == 1 ? 'página' : 'páginas'}',
                                        style: const TextStyle(
                                          color: AuraCores.textoSuave,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AuraCores.rosa,
        foregroundColor: Colors.white,
        onPressed: () => context.abrir('/paciente/$id/digitalizar'),
        icon: const Icon(Icons.document_scanner_outlined),
        label: const Text('Digitalizar'),
      ),
    );
  }
}

/// Mostra as páginas de um documento (deslizar para mudar de página,
/// afastar dois dedos para ampliar).
class VerPapelPage extends ConsumerStatefulWidget {
  const VerPapelPage({super.key, required this.doc});
  final DocumentoPapel doc;

  @override
  ConsumerState<VerPapelPage> createState() => _VerPapelPageState();
}

class _VerPapelPageState extends ConsumerState<VerPapelPage> {
  int _pagina = 0;

  Future<void> _apagar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Apagar documento?'),
        content: Text(
          'As ${widget.doc.paginas.length} página(s) de '
          '"${widget.doc.titulo}" são apagadas desta app. '
          'Esta ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(repoProvider).apagarDocumentoPapel(widget.doc);
      if (mounted) Navigator.of(context).pop();
    } catch (e, st) {
      if (mounted) {
        await avisarErro(
          context,
          'Não foi possível apagar o documento. Tente de novo.',
          e,
          st,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.doc;
    final n = d.paginas.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(d.titulo, style: const TextStyle(fontSize: 16)),
        actions: [
          IconButton(
            tooltip: 'Apagar documento',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => umaVez(this, _apagar),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              itemCount: n,
              onPageChanged: (i) => setState(() => _pagina = i),
              itemBuilder: (_, i) => InteractiveViewer(
                maxScale: 6,
                child: Center(
                  child: ImagemBlob(d.paginas[i], fit: BoxFit.contain),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(
                n == 1
                    ? DateFormat('dd/MM/yyyy').format(d.data)
                    : 'Página ${_pagina + 1} de $n · deslize para mudar',
                style: const TextStyle(color: AuraCores.textoSuave),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
