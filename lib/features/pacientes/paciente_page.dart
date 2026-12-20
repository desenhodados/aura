import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/avatar_paciente.dart';
import '../../core/contactos.dart';
import '../../core/formatos.dart';
import '../../core/imagem_blob.dart';
import '../../data/models.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../ficha/ficha_modelo.dart';
import '../ficha/editar_seccao_sheet.dart';
import '../home/nova_ficha_sheet.dart';
import 'apagar_paciente.dart';
import '../../core/interacao.dart';
import '../../core/animacoes.dart';

/// Ficha preenchida (só leitura) + consentimento, fotografias e PDF/impressão.
class PacientePage extends ConsumerWidget {
  const PacientePage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(pacienteProvider(id)).valueOrNull;
    final ficha = ref.watch(fichaProvider(id)).valueOrNull;
    final consent = ref.watch(consentimentoProvider(id)).valueOrNull;
    final fotos = ref.watch(fotosProvider(id)).valueOrNull ?? [];
    final obes = ref.watch(consultasObesidadeProvider(id)).valueOrNull ?? [];
    final trats =
        ref.watch(tratamentosRealizadosProvider(id)).valueOrNull ?? [];
    final consTrat =
        ref.watch(consentimentosTratProvider(id)).valueOrNull ?? [];
    final papeis = ref.watch(documentosPapelProvider(id)).valueOrNull ?? [];
    if (p == null) {
      return const Scaffold(body: AuraCarregar());
    }

    final fmt = DateFormat('dd/MM/yyyy');
    final dados = dadosDe(ficha);
    final trat = tratamentosDe(ficha);
    final idade = idadeDe(p.dataNascimento);

    final ident = <Linha>[
      if (p.dataNascimento != null)
        (
          rotulo: 'Data de nascimento',
          valor: '${fmt.format(p.dataNascimento!)}'
              '${idade != null ? ' · $idade anos' : ''}'
        ),
      if ((p.profissao ?? '').isNotEmpty)
        (rotulo: 'Profissão', valor: p.profissao!),
      if ((p.telemovel ?? '').isNotEmpty)
        (rotulo: 'Telemóvel', valor: p.telemovel!),
      if ((p.email ?? '').isNotEmpty) (rotulo: 'E-mail', valor: p.email!),
      if ((p.numeroCC ?? '').isNotEmpty)
        (rotulo: 'Cartão de Cidadão', valor: p.numeroCC!),
      if ((p.numeroUtente ?? '').isNotEmpty)
        (rotulo: 'Nº de utente', valor: p.numeroUtente!),
    ];

    final consentValido = consent?.valido ?? false;
    final estadoConsent = consent == null
        ? 'Por assinar'
        : consent.revogadoEm != null
            ? 'Revogado em ${fmt.format(consent.revogadoEm!)}'
            : 'Assinado em ${fmt.format(consent.assinadoEm)}';

    return Scaffold(
      appBar: AppBar(
        title: Text(p.nome, style: fonteTitulo.copyWith(fontSize: 22)),
        actions: [
          IconButton(
            tooltip: 'Editar ficha',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => context.abrir('/paciente/$id/ficha'),
          ),
          IconButton(
            tooltip: 'PDF / Imprimir',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed:
                ficha == null ? null : () => context.abrir('/paciente/$id/pdf'),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais opções',
            onSelected: (v) async {
              if (v == 'identificacao') {
                await abrirIdentificacao(context, paciente: p);
              }
              if (v == 'apagar') {
                final apagado =
                    await apagarPacienteComConfirmacao(context, ref, p);
                if (apagado && context.mounted) context.pop();
              }
            },
            itemBuilder: (_) => const [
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
                  title: Text('Apagar paciente',
                      style: TextStyle(color: Colors.red)),
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: _emCascata([
          _Cabecalho(p, podeFotografar: consentValido),
          _Contactos(p),

          // Consentimento por assinar: logo no topo e em destaque,
          // porque sem ele não se pode fotografar.
          if (!consentValido) ...[
            _ConsentimentoPendente(
              texto: consent?.revogadoEm != null
                  ? '$estadoConsent. É preciso um novo para voltar a fotografar.'
                  : 'Sem ele não é possível tirar fotografias.',
              aoAssinar: () => context.abrir('/paciente/$id/consent'),
            ),
            const SizedBox(height: 12),
          ],

          if (ident.isNotEmpty)
            _CartaoSecao('Identificação', ident,
                aoEditar: () => abrirIdentificacao(context, paciente: p)),

          // Consentimento assinado: discreto, só para consultar
          if (consentValido) ...[
            AuraCard(
              child: ListTile(
                leading: const Icon(Icons.verified_outlined,
                    color: Color(0xFF7BA37B)),
                title: const Text('Consentimento de imagens'),
                subtitle: Text(estadoConsent),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.abrir('/paciente/$id/consent'),
              ),
            ),
            const SizedBox(height: 12),
          ],

          // Fotografias (anexadas à ficha)
          AuraCard(
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => context.abrir('/paciente/$id/fotos'),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.photo_camera_outlined,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Text(
                            fotos.isEmpty
                                ? 'Fotografias'
                                : 'Fotografias (${fotos.length})',
                            style: const TextStyle(fontSize: 16),
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    if (fotos.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 72,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: fotos.length > 8 ? 8 : fotos.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (_, i) => ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: ImagemBlob(fotos[i].caminho,
                                largura: 72, altura: 72, cacheWidth: 200),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          _CartaoAcao(
            icone: Icons.monitor_weight_outlined,
            titulo: 'Consultas de obesidade',
            subtitulo: obes.isEmpty
                ? 'Peso, altura, IMC e notas por consulta'
                : '${obes.length} consulta(s) · último peso ${fmtNum(obes.last.peso)} kg · IMC ${fmtNum(obes.last.imc)}',
            aoTocar: () => context.abrir('/paciente/$id/obesidade'),
          ),
          _CartaoAcao(
            icone: Icons.vaccines_outlined,
            titulo: 'Tratamentos',
            subtitulo: trats.isEmpty
                ? 'Realizados (lote, técnica, resultado) e próximo tratamento'
                : '${trats.length} realizado(s) · último: ${trats.first.tratamento}',
            aoTocar: () => context.abrir('/paciente/$id/tratamentos'),
          ),
          _CartaoAcao(
            icone: Icons.edit_document,
            titulo: 'Consentimentos informados',
            subtitulo: consTrat.isEmpty
                ? 'Um por tratamento, com assinatura'
                : '${consTrat.length} assinado(s)',
            aoTocar: () => context.abrir('/paciente/$id/consentimentos'),
          ),
          _CartaoAcao(
            icone: Icons.mark_email_read_outlined,
            titulo: 'Recomendações pós-tratamento',
            subtitulo: 'Enviar por WhatsApp, e-mail ou PDF',
            aoTocar: () => context.abrir('/paciente/$id/recomendacoes'),
          ),
          _CartaoAcao(
            icone: Icons.document_scanner_outlined,
            titulo: 'Documentos em papel',
            subtitulo: papeis.isEmpty
                ? 'Fotografar fichas e registos de tratamentos em papel'
                : '${papeis.length} documento(s) digitalizado(s)',
            aoTocar: () => context.abrir(papeis.isEmpty
                ? '/paciente/$id/digitalizar'
                : '/paciente/$id/papeis'),
          ),
          if (ficha == null)
            AuraCard(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Text('Esta ficha ainda não foi preenchida.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AuraCores.rosa),
                      onPressed: () => context.abrir('/paciente/$id/ficha'),
                      child: const Text('Preencher ficha'),
                    ),
                  ],
                ),
              ),
            )
          else ...[
            for (final s in secoes)
              if (linhasPreenchidas(s, dados).isNotEmpty)
                _CartaoSecao(s.titulo, linhasPreenchidas(s, dados),
                    aoEditar: () => abrirEditorSeccao(context, id, s)),
            if (trat.isNotEmpty)
              _CartaoSecao(
                'Tratamentos propostos',
                [
                  for (final t in trat)
                    (rotulo: t['data'] ?? '', valor: t['tratamento'] ?? ''),
                ],
                aoEditar: () => context.abrir('/paciente/$id/tratamentos'),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton.icon(
                onPressed: () => abrirEscolherSeccao(context, id, dados),
                icon: const Icon(Icons.edit_note),
                label: const Text('Preencher ou editar outra secção'),
              ),
            ),
          ],
        ]),
      ),
      bottomNavigationBar: ficha == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AuraCores.rosa,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                  onPressed: () => context.abrir('/paciente/$id/pdf'),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text('Converter em PDF / Imprimir'),
                ),
              ),
            ),
    );
  }
}

/// Aviso em destaque (âmbar) quando falta o consentimento de imagens.
class _ConsentimentoPendente extends StatelessWidget {
  const _ConsentimentoPendente({required this.texto, required this.aoAssinar});
  final String texto;
  final VoidCallback aoAssinar;

  @override
  Widget build(BuildContext context) => Card(
        color: context.alertaFundo,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.alertaCor, width: 1.2),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
          child: Row(
            children: [
              Icon(Icons.draw_outlined, color: context.alertaCor, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Consentimento de imagens por assinar',
                        style: TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(texto),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AuraCores.rosa,
                  foregroundColor: Colors.white,
                ),
                onPressed: aoAssinar,
                child: const Text('Assinar'),
              ),
            ],
          ),
        ),
      );
}

/// Cada elemento da página aparece com um pequeno deslizar, em cascata.
List<Widget> _emCascata(List<Widget> filhos) => [
      for (var i = 0; i < filhos.length; i++)
        Entrada(ordem: i, child: filhos[i]),
    ];

class _CartaoSecao extends StatelessWidget {
  const _CartaoSecao(this.titulo, this.linhas, {this.aoEditar});
  final String titulo;
  final List<Linha> linhas;
  final VoidCallback? aoEditar;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AuraCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(titulo,
                          style: fonteTitulo.copyWith(fontSize: 18)),
                    ),
                    if (aoEditar != null)
                      IconButton(
                        tooltip: 'Editar',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        onPressed: aoEditar,
                      ),
                  ],
                ),
                const Divider(height: 20),
                for (final l in linhas)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(l.rotulo,
                              style: const TextStyle(
                                  color: AuraCores.textoSuave,
                                  fontWeight: FontWeight.w600)),
                        ),
                        Expanded(flex: 3, child: Text(l.valor)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

/// Foto do paciente (tipo passe). Toca para tirar, escolher ou remover.
class _Cabecalho extends ConsumerWidget {
  const _Cabecalho(this.p, {required this.podeFotografar});
  final Paciente p;
  final bool podeFotografar;

  Future<void> _escolher(BuildContext context, WidgetRef ref) async {
    if (!podeFotografar) {
      final ir = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Foto do paciente'),
          content: const Text(
              'Para guardar a foto do paciente é preciso o consentimento de imagens assinado.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Agora não')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Ir para o consentimento')),
          ],
        ),
      );
      if (ir == true && context.mounted) {
        context.abrir('/paciente/${p.id}/consent');
      }
      return;
    }

    final acao = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Tirar fotografia'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Escolher da galeria'),
              onTap: () => Navigator.pop(ctx, 'galeria'),
            ),
            if (p.fotoPerfil != null)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Remover foto'),
                onTap: () => Navigator.pop(ctx, 'remover'),
              ),
          ],
        ),
      ),
    );
    if (acao == null) return;

    final repo = ref.read(repoProvider);
    if (acao == 'remover') {
      await repo.apagarBlob(p.fotoPerfil!);
      await repo.guardarPaciente(p.comFotoPerfil(null));
      return;
    }

    final x = await ImagePicker().pickImage(
      source: acao == 'camera' ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 85,
    );
    if (x == null) return;
    final bytes = await x.readAsBytes();
    // chave nova de cada vez, para a imagem atualizar logo
    final chave = 'perfil_${p.id}_${DateTime.now().millisecondsSinceEpoch}';
    await repo.guardarBlob(chave, bytes);
    if (p.fotoPerfil != null) await repo.apagarBlob(p.fotoPerfil!);
    await repo.guardarPaciente(p.comFotoPerfil(chave));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
        padding: const EdgeInsets.only(bottom: 16, top: 4),
        child: Center(
          child: GestureDetector(
            onTap: () => _escolher(context, ref),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                AvatarPaciente(p, raio: 52),
                const Positioned(
                  right: -2,
                  bottom: -2,
                  child: CircleAvatar(
                    radius: 17,
                    backgroundColor: AuraCores.rosa,
                    child:
                        Icon(Icons.photo_camera, size: 17, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _CartaoAcao extends StatelessWidget {
  const _CartaoAcao({
    required this.icone,
    required this.titulo,
    required this.subtitulo,
    required this.aoTocar,
  });
  final IconData icone;
  final String titulo;
  final String subtitulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: AuraCard(
          child: ListTile(
            leading: Icon(icone),
            title: Text(titulo),
            subtitle: Text(subtitulo),
            trailing: const Icon(Icons.chevron_right),
            onTap: aoTocar,
          ),
        ),
      );
}

/// Atalhos para falar com a paciente: WhatsApp, e-mail e chamada.
class _Contactos extends StatelessWidget {
  const _Contactos(this.p);
  final Paciente p;

  Future<void> _abrir(BuildContext context, Future<bool> Function() f) async {
    var ok = false;
    try {
      ok = await f();
    } catch (_) {}
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Não foi possível abrir.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tel = (p.telemovel ?? '').trim();
    final mail = (p.email ?? '').trim();
    if (tel.isEmpty && mail.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          if (tel.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => _abrir(context, () => abrirWhatsApp(tel, '')),
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: const Text('WhatsApp'),
            ),
          if (mail.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => _abrir(context, () => abrirEmail(mail, '', '')),
              icon: const Icon(Icons.email_outlined, size: 18),
              label: const Text('E-mail'),
            ),
          if (tel.isNotEmpty)
            OutlinedButton.icon(
              onPressed: () => _abrir(context, () => abrirChamada(tel)),
              icon: const Icon(Icons.call_outlined, size: 18),
              label: const Text('Ligar'),
            ),
        ],
      ),
    );
  }
}
