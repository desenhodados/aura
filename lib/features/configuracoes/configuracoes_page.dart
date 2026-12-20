import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../core/providers.dart';
import '../../core/tema.dart';
import '../../core/interacao.dart';
import '../../core/bloqueio/bloqueio.dart';
import '../../core/key_store.dart';
import '../../core/haptica/haptica.dart';

class ConfiguracoesPage extends ConsumerWidget {
  const ConfiguracoesPage({super.key});

  // ---- Helpers de UI ----

  Widget _seccao(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
        child: Text(
          t.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w600,
            color: AuraCores.textoSuave,
          ),
        ),
      );

  Widget _item({
    required IconData icone,
    required String titulo,
    required String subtitulo,
    required VoidCallback onTap,
  }) =>
      ListTile(
        leading: Icon(icone),
        title: Text(titulo),
        subtitle: Text(subtitulo),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modo = ref.watch(temaModoProvider);
    final ultima = ref.watch(ultimaCopiaProvider).valueOrNull;
    final perfil = ref.watch(perfilMedicoProvider).valueOrNull;
    final nMedicos =
        (ref.watch(medicosProvider).valueOrNull ?? const []).length;
    final fmt = DateFormat('dd/MM/yyyy HH:mm');

    return Scaffold(
      appBar: AppBar(
        title: Text('Configurações', style: fonteTitulo.copyWith(fontSize: 20)),
      ),
      body: ListView(
        children: [
          // ---------- Aparência ----------
          _seccao('Aparência'),
          SwitchListTile(
            secondary: Icon(
              modo == ThemeMode.dark
                  ? Icons.dark_mode_outlined
                  : Icons.light_mode_outlined,
            ),
            title: const Text('Modo escuro'),
            subtitle: Text(
              modo == ThemeMode.dark
                  ? 'Ativo: fundo escuro'
                  : 'Desligado: fundo claro',
            ),
            value: modo == ThemeMode.dark,
            onChanged: (v) {
              final novo = v ? ThemeMode.dark : ThemeMode.light;
              ref.read(temaModoProvider.notifier).state = novo;
              ref.read(repoProvider).guardarTema(v ? 'escuro' : 'claro');
              Haptica.toque();
            },
          ),
          const _HapticaTile(),

          // ---------- Documentos (APENAS UMA VEZ) ----------
          _seccao('Documentos'),
          _item(
            icone: Icons.badge_outlined,
            titulo: 'Médicos',
            subtitulo: perfil == null
                ? 'Adicionar, editar e remover médicos e assinaturas'
                : 'Ativo: ${perfil.nomeComTitulo}'
                    '${nMedicos > 1 ? ' · $nMedicos médicos' : ''}',
            onTap: () => context.abrir('/medicos'),
          ),
          _item(
            icone: Icons.description_outlined,
            titulo: 'Modelos de documentos',
            subtitulo:
                'Consentimentos informados e recomendações pós-tratamento',
            onTap: () => context.abrir('/modelos'),
          ),
          _item(
            icone: Icons.document_scanner_outlined,
            titulo: 'Digitalizar papel',
            subtitulo: 'Fotografar fichas e registos de tratamentos em papel '
                'e guardá-los no paciente',
            onTap: () => context.abrir('/digitalizar'),
          ),

          // ---------- Dados ----------
          // ---------- Segurança ----------
          _seccao('Segurança'),
          const _BloqueioTile(),

          _seccao('Dados'),
          _item(
            icone: Icons.backup_outlined,
            titulo: 'Backup',
            subtitulo: ultima == null
                ? 'Guardar uma cópia numa pasta à sua escolha'
                : 'Última cópia: ${fmt.format(ultima)}',
            onTap: () => context.abrir('/copia/backup'),
          ),
          _item(
            icone: Icons.settings_backup_restore_outlined,
            titulo: 'Restore',
            subtitulo: 'Repor os dados a partir de uma cópia guardada',
            onTap: () => context.abrir('/copia/restore'),
          ),
        ],
      ),
    );
  }
}

/// Ligar/desligar o bloqueio com a autenticação do aparelho.
class _BloqueioTile extends ConsumerStatefulWidget {
  const _BloqueioTile();
  @override
  ConsumerState<_BloqueioTile> createState() => _BloqueioTileState();
}

class _BloqueioTileState extends ConsumerState<_BloqueioTile> {
  bool _ocupado = false;

  void _aviso(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _ativar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bloquear a app'),
        content: const Text(
          'A Aura vai pedir o Face ID, a impressão digital, o padrão ou o PIN '
          'deste aparelho sempre que for aberta e depois de '
          '$minutosAteBloquear minutos fora da app.\n\n'
          'Na versão web é criada uma chave de acesso "Aura" neste aparelho. '
          'Se essa chave de acesso for apagada das definições do aparelho, '
          'a app deixa de abrir e os dados só podem ser recuperados a partir '
          'de uma cópia de segurança. Recomendamos fazer uma cópia antes.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AuraCores.rosa),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ativar')),
        ],
      ),
    );
    if (ok != true) return;
    final chave = KeyStore.emUso;
    if (chave == null) return;
    await Bloqueio.ativar(chave);
    final protege = await Bloqueio.protegeChave();
    _aviso(protege
        ? 'Bloqueio ativado. Os dados ficam protegidos pela autenticação do aparelho.'
        : 'Bloqueio ativado. Neste navegador, a autenticação protege o acesso à app.');
  }

  Future<void> _desativar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desligar o bloqueio?'),
        content: const Text(
            'A app deixa de pedir a autenticação do aparelho e qualquer pessoa '
            'com acesso a este aparelho pode ver os dados dos pacientes.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Desligar')),
        ],
      ),
    );
    if (ok != true) return;
    final chave = KeyStore.emUso;
    if (chave == null) return;
    await Bloqueio.confirmar(); // só quem se autentica pode desligar
    await Bloqueio.desativar(chave);
    _aviso('Bloqueio desligado.');
  }

  Future<void> _mudar(bool ligar) => umaVez(this, () async {
        Haptica.toque();
        setState(() => _ocupado = true);
        try {
          ligar ? await _ativar() : await _desativar();
        } on BloqueioErro catch (e) {
          if (mounted) _aviso(e.mensagem);
        } catch (e, st) {
          if (mounted) {
            await avisarErro(context,
                'Não foi possível alterar o bloqueio. Tente de novo.', e, st);
          }
        } finally {
          ref.invalidate(estadoBloqueioProvider);
          if (mounted) setState(() => _ocupado = false);
        }
      });

  @override
  Widget build(BuildContext context) {
    final estado = ref.watch(estadoBloqueioProvider).valueOrNull;
    final disponivel = estado?.disponivel ?? false;
    final ativo = estado?.ativo ?? false;
    String sub;
    if (estado == null) {
      sub = 'A verificar este aparelho...';
    } else if (!disponivel) {
      sub = 'Este aparelho ou navegador não tem impressão digital, rosto, '
          'padrão ou PIN configurado.';
    } else if (ativo) {
      sub = estado.protegeChave
          ? 'Ativo: pede a autenticação do aparelho e protege a chave dos dados.'
          : 'Ativo: pede a autenticação do aparelho ao abrir a app.';
    } else {
      sub = 'Pedir Face ID, impressão digital, padrão ou PIN do aparelho ao '
          'abrir a app.';
    }
    return SwitchListTile(
      secondary: const Icon(Icons.fingerprint),
      title: const Text('Bloquear a app'),
      subtitle: Text(sub),
      value: ativo,
      onChanged: (!disponivel || _ocupado) ? null : _mudar,
    );
  }
}

/// Ligar/desligar a vibração ao tocar.
class _HapticaTile extends ConsumerStatefulWidget {
  const _HapticaTile();
  @override
  ConsumerState<_HapticaTile> createState() => _HapticaTileState();
}

class _HapticaTileState extends ConsumerState<_HapticaTile> {
  @override
  Widget build(BuildContext context) => SwitchListTile(
        secondary: const Icon(Icons.vibration),
        title: const Text('Vibração'),
        subtitle: Text(Haptica.ativa
            ? 'Pequenas vibrações ao tocar e nos momentos importantes'
            : 'Desligada'),
        value: Haptica.ativa,
        onChanged: (v) async {
          setState(() => Haptica.ativa = v);
          Haptica.acao(); // ao ligar, sente-se logo como é
          await ref.read(repoProvider).guardarHaptica(v);
        },
      );
}
