import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../../core/imagem_blob.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../data/models.dart';
import 'editar_foto_page.dart';
import '../../core/interacao.dart';

const _angulos = [
  'Frontal',
  'Perfil direito',
  'Perfil esquerdo',
  '3/4 direito',
  '3/4 esquerdo',
  'Corpo',
  'Outro',
];

String legendaFoto(Foto f) =>
    '${toBeginningOfSentenceCase(f.momento)} · ${f.angulo ?? 'Foto'} · '
    '${DateFormat('dd/MM/yyyy').format(f.tiradaEm)}';

class FotosPage extends ConsumerStatefulWidget {
  const FotosPage({super.key, required this.id});
  final String id;
  @override
  ConsumerState<FotosPage> createState() => _FotosPageState();
}

class _FotosPageState extends ConsumerState<FotosPage>
    with SingleTickerProviderStateMixin {
  // Duas "pastas": separador 0 = Antes, separador 1 = Depois.
  late final TabController _tab = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (mounted) setState(() {});
    });

  String get _momentoAtual => _tab.index == 0 ? 'antes' : 'depois';

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _adicionar() => umaVez(this, () async {
        final momento =
            _momentoAtual; // a foto vai para a pasta que está aberta
        final fonte = await showModalBottomSheet<ImageSource>(
          context: context,
          builder: (ctx) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.photo_camera_outlined),
                  title: const Text('Tirar fotografia'),
                  onTap: () => Navigator.pop(ctx, ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Escolher da galeria'),
                  subtitle: const Text('Pode escolher várias de uma vez'),
                  onTap: () => Navigator.pop(ctx, ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
        if (fonte == null) return;

        // 1600 px de lado maior mantém boa qualidade e ficheiros leves (PDF também).
        // Da galeria pode escolher várias de uma vez (fotografias antigas).
        final picker = ImagePicker();
        final xs = fonte == ImageSource.gallery
            ? await picker.pickMultiImage(maxWidth: 1600, imageQuality: 85)
            : [
                if (await picker.pickImage(
                        source: fonte, maxWidth: 1600, imageQuality: 85)
                    case final x?)
                  x
              ];
        if (xs.isEmpty || !mounted) return;
        final lista = <Uint8List>[];
        for (final x in xs) {
          lista.add(await x.readAsBytes());
        }
        if (!mounted) return;

        final meta = await showModalBottomSheet<_Meta>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          builder: (_) => _MetaSheet(
            imagens: lista,
            momentoInicial: momento,
            daGaleria: fonte == ImageSource.gallery,
          ),
        );
        if (meta == null) return;

        final repo = ref.read(repoProvider);
        try {
          for (final bytes in lista) {
            final id = const Uuid().v4();
            final chave = 'foto_$id';
            await repo.guardarBlob(chave, bytes);
            await repo.guardarFoto(Foto(
              id: id,
              pacienteId: widget.id,
              caminho: chave,
              angulo: meta.angulo,
              momento: meta.momento,
              tiradaEm: meta.data,
            ));
          }
        } catch (e, st) {
          if (mounted) {
            await avisarErro(context,
                'Não foi possível guardar a fotografia. Tente de novo.', e, st);
          }
          return;
        }
        // mostra a pasta onde a foto ficou
        if (mounted) _tab.animateTo(meta.momento == 'antes' ? 0 : 1);
      });

  Future<void> _ver(Foto f) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(
            title: Text(legendaFoto(f), style: const TextStyle(fontSize: 15)),
            actions: [
              IconButton(
                tooltip: 'Editar: riscar e sublinhar',
                icon: const Icon(Icons.draw_outlined),
                onPressed: () => umaVez('editar-${f.id}', () async {
                  final gravou = await Navigator.of(ctx).push<bool>(
                    MaterialPageRoute(builder: (_) => EditarFotoPage(foto: f)),
                  );
                  if (gravou == true && ctx.mounted) Navigator.pop(ctx);
                }),
              ),
              IconButton(
                tooltip: f.momento == 'antes'
                    ? 'Mover para DEPOIS'
                    : 'Mover para ANTES',
                icon: const Icon(Icons.swap_horiz),
                onPressed: () => umaVez('mover-${f.id}', () async {
                  await ref.read(repoProvider).guardarFoto(Foto(
                        id: f.id,
                        pacienteId: f.pacienteId,
                        consultaId: f.consultaId,
                        caminho: f.caminho,
                        angulo: f.angulo,
                        momento: f.momento == 'antes' ? 'depois' : 'antes',
                        tiradaEm: f.tiradaEm,
                      ));
                  if (ctx.mounted) Navigator.pop(ctx);
                }),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                onPressed: () => umaVez('apagar-${f.id}', () async {
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (c2) => AlertDialog(
                      title: const Text('Apagar fotografia?'),
                      content: const Text('Esta ação não pode ser desfeita.'),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(c2, false),
                            child: const Text('Cancelar')),
                        FilledButton(
                            onPressed: () => Navigator.pop(c2, true),
                            child: const Text('Apagar')),
                      ],
                    ),
                  );
                  if (ok != true) return;
                  await ref.read(repoProvider).apagarFoto(f);
                  if (ctx.mounted) Navigator.pop(ctx);
                }),
              ),
            ],
          ),
          body: InteractiveViewer(
            maxScale: 5,
            child: Center(
              child: ImagemBlob(f.caminho, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Widget _grade(List<Foto> fotos, String momento) {
    if (fotos.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'Ainda não há fotografias em "${toBeginningOfSentenceCase(momento)}".',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AuraCores.textoSuave),
          ),
        ),
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 200,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: fotos.length,
      itemBuilder: (_, i) {
        final f = fotos[i];
        return GestureDetector(
          onTap: () => _ver(f),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ImagemBlob(f.caminho, cacheWidth: 400),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    color: Colors.black54,
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Text(
                      '${f.angulo ?? ''} · ${DateFormat('dd/MM/yy').format(f.tiradaEm)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final consent = ref.watch(consentimentoProvider(widget.id)).valueOrNull;
    final todas = ref.watch(fotosProvider(widget.id)).valueOrNull ?? [];
    final valido = consent?.valido ?? false;
    final antes = todas.where((f) => f.momento == 'antes').toList();
    final depois = todas.where((f) => f.momento == 'depois').toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('Fotografias', style: fonteTitulo.copyWith(fontSize: 20)),
        actions: [
          if (todas.length >= 2)
            IconButton(
              tooltip: 'Comparar',
              icon: const Icon(Icons.compare),
              onPressed: () => context.abrir('/paciente/${widget.id}/comparar'),
            ),
        ],
        bottom: TabBar(
          controller: _tab,
          labelColor: AuraCores.texto,
          indicatorColor: AuraCores.rosa,
          tabs: [
            Tab(
                icon: const Icon(Icons.folder_outlined),
                text: 'Antes (${antes.length})'),
            Tab(
                icon: const Icon(Icons.folder_special_outlined),
                text: 'Depois (${depois.length})'),
          ],
        ),
      ),
      body: Column(
        children: [
          if (!valido)
            AuraCard(
              margin: const EdgeInsets.all(16),
              color: context.destaque,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Text(
                        'Para tirar fotografias é preciso o consentimento assinado.',
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AuraCores.rosa),
                      onPressed: () =>
                          context.abrir('/paciente/${widget.id}/consent'),
                      child: const Text('Assinar consentimento'),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [_grade(antes, 'antes'), _grade(depois, 'depois')],
            ),
          ),
        ],
      ),
      floatingActionButton: valido
          ? FloatingActionButton.extended(
              backgroundColor: AuraCores.rosa,
              foregroundColor: Colors.white,
              onPressed: _adicionar,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(_tab.index == 0 ? 'Foto de ANTES' : 'Foto de DEPOIS'),
            )
          : null,
    );
  }
}

class _Meta {
  const _Meta(this.angulo, this.momento, this.data);
  final String angulo;
  final String momento;

  /// Data em que a fotografia foi tirada (pode ser antiga, da galeria).
  final DateTime data;
}

class _MetaSheet extends StatefulWidget {
  const _MetaSheet({
    required this.imagens,
    required this.momentoInicial,
    this.daGaleria = false,
  });
  final List<Uint8List> imagens;
  final String momentoInicial;
  final bool daGaleria;
  @override
  State<_MetaSheet> createState() => _MetaSheetState();
}

class _MetaSheetState extends State<_MetaSheet> {
  String _angulo = _angulos.first;
  late String _momento = widget.momentoInicial;
  DateTime _data = DateTime.now();

  int get n => widget.imagens.length;

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(1990),
      lastDate: DateTime.now(),
      locale: const Locale('pt', 'PT'),
      helpText: 'Data em que foi tirada',
    );
    if (d == null) return;
    final agora = DateTime.now();
    // mantém a hora, para as fotografias do mesmo dia ficarem por ordem
    setState(() => _data = DateTime(
        d.year, d.month, d.day, agora.hour, agora.minute, agora.second));
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(
            20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(widget.imagens.first,
                            width: 90,
                            height: 90,
                            fit: BoxFit.cover,
                            cacheWidth: 300),
                      ),
                      if (n > 1)
                        Positioned(
                          right: -6,
                          bottom: -6,
                          child: CircleAvatar(
                            radius: 15,
                            backgroundColor: AuraCores.rosa,
                            foregroundColor: Colors.white,
                            child: Text('$n',
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                        n == 1
                            ? 'Detalhes da fotografia'
                            : 'Detalhes das $n fotografias',
                        style: fonteTitulo.copyWith(fontSize: 22)),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'antes', label: Text('ANTES')),
                  ButtonSegment(value: 'depois', label: Text('DEPOIS')),
                ],
                selected: {_momento},
                onSelectionChanged: (s) => setState(() => _momento = s.first),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: _angulos
                    .map((a) => ChoiceChip(
                          label: Text(a),
                          selected: _angulo == a,
                          onSelected: (_) => setState(() => _angulo = a),
                        ))
                    .toList(),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: _escolherData,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(
                    'Tirada a ${DateFormat('dd/MM/yyyy').format(_data)}'),
              ),
              if (widget.daGaleria)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Se as fotografias são antigas, indique a data em que '
                    'foram tiradas.',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(color: AuraCores.textoSuave, fontSize: 12.5),
                  ),
                ),
              if (n > 1)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'O momento, o ângulo e a data aplicam-se a todas. '
                    'Depois pode mover cada uma para ANTES ou DEPOIS, '
                    'ao abri-la.',
                    textAlign: TextAlign.center,
                    style:
                        TextStyle(color: AuraCores.textoSuave, fontSize: 12.5),
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AuraCores.rosa,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                onPressed: () =>
                    Navigator.pop(context, _Meta(_angulo, _momento, _data)),
                child: Text(n == 1
                    ? 'Guardar em ${_momento.toUpperCase()}'
                    : 'Guardar $n em ${_momento.toUpperCase()}'),
              ),
            ],
          ),
        ),
      );
}
