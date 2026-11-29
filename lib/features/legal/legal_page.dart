import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/documento_pdf.dart';
import '../../core/interacao.dart';
import '../../core/pdf_partilhavel.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../core/texto_doc.dart';
import 'textos_legais.dart';

/// Política de Privacidade ([privacidade] = true) ou Termos de Utilização.
class LegalPage extends ConsumerWidget {
  const LegalPage({super.key, required this.privacidade});
  final bool privacidade;

  String get _titulo =>
      privacidade ? 'Política de Privacidade' : 'Termos de Utilização';
  String get _texto => privacidade ? politicaPrivacidade : termosUtilizacao;

  Future<void> _pdf(BuildContext context, WidgetRef ref) =>
      umaVez(this, () async {
        final medico = ref.read(repoProvider).perfilMedico;
        final nome = privacidade
            ? 'Aura_Politica_de_Privacidade.pdf'
            : 'Aura_Termos_de_Utilizacao.pdf';
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(
                title:
                    Text(_titulo, style: fonteTitulo.copyWith(fontSize: 20))),
            body: PdfPartilhavel(
              nomeFicheiro: nome,
              assunto: 'Aura - $_titulo',
              corpo: 'Segue em anexo: $_titulo da aplicação Aura.',
              aviso: 'Vais partilhar o documento "$_titulo". Não contém dados '
                  'de pacientes.',
              gerar: () => gerarPdfDocumento(
                titulo: _titulo.toUpperCase(),
                // o título já vai no cabeçalho do PDF: tira-o do texto
                texto: _texto.trim().split('\n').skip(1).join('\n'),
                cabecalho: [
                  if (privacidade && medico != null)
                    (
                      'Responsável pelos dados dos pacientes',
                      medico.responsavel
                    ),
                ],
                rodape: 'Aura · $_titulo · $dataTextosLegais',
                medico: medico,
              ),
            ),
          ),
        ));
      });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final medico = ref.watch(perfilMedicoProvider).valueOrNull;
    return Scaffold(
      appBar: AppBar(
        title: Text(_titulo, style: fonteTitulo.copyWith(fontSize: 20)),
        actions: [
          IconButton(
            tooltip: 'PDF / Partilhar',
            icon: const Icon(Icons.picture_as_pdf_outlined),
            onPressed: () => _pdf(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (privacidade && medico != null) ...[
            AuraCard(
              color: context.destaque,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                        'Neste dispositivo, o responsável pelos dados '
                        'dos pacientes é:',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(medico.responsavel),
                    if (medico.contactos.isNotEmpty) Text(medico.contactos),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          AuraCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TextoDocumento(_texto),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ligações para os dois documentos (menu, Sobre nós, primeiro arranque).
class LigacoesLegais extends StatelessWidget {
  const LigacoesLegais({super.key, this.alinhamento = WrapAlignment.center});
  final WrapAlignment alinhamento;

  @override
  Widget build(BuildContext context) => Wrap(
        alignment: alinhamento,
        children: [
          TextButton(
            onPressed: () => context.abrir('/privacidade'),
            child: const Text('Política de Privacidade'),
          ),
          TextButton(
            onPressed: () => context.abrir('/termos'),
            child: const Text('Termos de Utilização'),
          ),
        ],
      );
}
