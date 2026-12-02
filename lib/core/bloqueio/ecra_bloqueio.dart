import 'package:flutter/material.dart';
import '../aura_simbolo.dart';
import '../tema.dart';
import 'bloqueio.dart';
import '../haptica/haptica.dart';

/// Ecrã "Aura bloqueada": pede a autenticação do aparelho.
/// O pedido é feito ao tocar no botão (na web, o navegador exige um toque).
class EcraBloqueio extends StatefulWidget {
  const EcraBloqueio({super.key, required this.aoDesbloquear});

  /// Pede a autenticação; lança [BloqueioErro] se falhar.
  final Future<void> Function() aoDesbloquear;

  @override
  State<EcraBloqueio> createState() => _EcraBloqueioState();
}

class _EcraBloqueioState extends State<EcraBloqueio> {
  bool _ocupado = false;
  String? _erro;

  Future<void> _desbloquear() async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await widget.aoDesbloquear();
      Haptica.sucesso();
    } on BloqueioErro catch (e) {
      Haptica.erro();
      if (mounted) setState(() => _erro = e.mensagem);
    } catch (e) {
      debugPrint('Aura: erro ao desbloquear: $e');
      if (mounted) {
        setState(() => _erro = 'Não foi possível abrir a app. Tente de novo.');
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final suave = Theme.of(context).colorScheme.onSurfaceVariant;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AuraSimbolo(tamanho: 110),
                const SizedBox(height: 10),
                Text('Aura bloqueada',
                    style: fonteTitulo.copyWith(fontSize: 26)),
                const SizedBox(height: 8),
                Text(
                  'Para proteger os dados dos pacientes, confirme a sua '
                  'identidade com o Face ID, a impressão digital, o padrão '
                  'ou o PIN do aparelho.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: suave, height: 1.4),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AuraCores.rosa,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _ocupado ? null : _desbloquear,
                    icon: _ocupado
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.fingerprint),
                    label: Text(_ocupado ? 'A confirmar...' : 'Desbloquear'),
                  ),
                ),
                if (_erro != null) ...[
                  const SizedBox(height: 16),
                  Text(_erro!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Envolve a app: volta a pedir a autenticação depois de
/// [minutosAteBloquear] minutos fora da app e, enquanto está em segundo
/// plano, esconde o conteúdo (não aparece na lista de apps recentes).
class GuardaBloqueio extends StatefulWidget {
  const GuardaBloqueio({super.key, required this.child});
  final Widget child;

  @override
  State<GuardaBloqueio> createState() => _GuardaBloqueioState();
}

class _GuardaBloqueioState extends State<GuardaBloqueio>
    with WidgetsBindingObserver {
  DateTime? _saiuEm;
  bool _oculto = false;
  bool _bloqueado = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState estado) async {
    if (estado == AppLifecycleState.hidden ||
        estado == AppLifecycleState.paused) {
      _saiuEm ??= DateTime.now();
      if (await Bloqueio.ativo() && mounted) setState(() => _oculto = true);
    } else if (estado == AppLifecycleState.resumed) {
      final saiu = _saiuEm;
      _saiuEm = null;
      final bloquear = saiu != null &&
          DateTime.now().difference(saiu) >=
              const Duration(minutes: minutosAteBloquear) &&
          await Bloqueio.ativo();
      if (mounted) {
        setState(() {
          _oculto = false;
          if (bloquear) _bloqueado = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Stack(
        children: [
          widget.child,
          if (_bloqueado)
            Positioned.fill(
              child: EcraBloqueio(aoDesbloquear: () async {
                await Bloqueio.confirmar();
                if (mounted) setState(() => _bloqueado = false);
              }),
            )
          else if (_oculto)
            Positioned.fill(
              child: ColoredBox(
                color: Theme.of(context).scaffoldBackgroundColor,
                child: const Center(child: AuraSimbolo(tamanho: 110)),
              ),
            ),
        ],
      );
}
