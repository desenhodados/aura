import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/armazenamento/armazenamento.dart';
import 'core/bloqueio/bloqueio.dart';
import 'core/bloqueio/ecra_bloqueio.dart';
import 'core/key_store.dart';
import 'core/providers.dart';
import 'core/tema.dart';
import 'data/repositorio.dart';
import 'features/configuracoes/configuracoes_page.dart';
import 'features/feedback/feedback_page.dart';
import 'features/sobre/sobre_page.dart';
import 'features/aniversarios/aniversarios_page.dart';
import 'features/tratamentos/tratamentos_page.dart';
import 'features/consent/consent_page.dart';
import 'features/consentimentos/assinar_consent_trat_page.dart';
import 'features/consentimentos/assinatura_medica_page.dart';
import 'features/consentimentos/consent_trat_pdf_page.dart';
import 'features/consentimentos/consentimentos_trat_page.dart';
import 'features/modelos/modelos_page.dart';
import 'features/obesidade/obesidade_page.dart';
import 'features/recomendacoes/recomendacoes_page.dart';

import 'features/copia/copia_page.dart';
import 'features/papel/digitalizar_page.dart';
import 'features/papel/papeis_page.dart';
import 'features/ficha/ficha_form_page.dart';
import 'features/ficha/ficha_pdf_page.dart';
import 'features/fotos/comparador_page.dart';
import 'features/fotos/fotos_page.dart';
import 'features/home/home_page.dart';
import 'features/pacientes/paciente_page.dart';
import 'features/perfil/medicos_page.dart';
import 'features/perfil/perfil_page.dart';
import 'features/legal/legal_page.dart';
import 'features/splash/splash_page.dart';
import 'core/haptica/haptica.dart';
import 'core/animacoes.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Se uma parte do ecrã falhar, mostra uma frase simples em vez do erro técnico
  // (a caixa cinzenta/vermelha). Em modo de desenvolvimento mantém o detalhe.
  if (kReleaseMode) {
    ErrorWidget.builder = (_) => const Material(
          color: Colors.transparent,
          child: Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Não foi possível mostrar esta parte. Volte atrás e tente de novo.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
  }
  runApp(const AuraArranque());
}

/// Arranque: se o bloqueio estiver ativo, pede a autenticação do aparelho
/// antes de abrir os dados (na web, a chave dos dados só existe depois dela).
class AuraArranque extends StatefulWidget {
  const AuraArranque({super.key});
  @override
  State<AuraArranque> createState() => _AuraArranqueState();
}

class _AuraArranqueState extends State<AuraArranque> {
  Repositorio? _repo;
  bool _bloqueado = false;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  Future<void> _iniciar() async {
    if (await Bloqueio.ativo()) {
      if (mounted) setState(() => _bloqueado = true);
      return;
    }
    await _abrir(await KeyStore.obterChave());
  }

  Future<void> _abrir(List<int> chave) async {
    final repo = await Repositorio.abrir(chave);
    KeyStore.emUso = chave;
    Haptica.ativa = repo.hapticaAtiva;
    // pede ao navegador para não apagar os dados sozinho (só na web)
    pedirArmazenamentoPersistente();
    if (mounted) setState(() => _repo = repo);
  }

  @override
  Widget build(BuildContext context) {
    final repo = _repo;
    if (repo != null) {
      return ProviderScope(
        overrides: [repoProvider.overrideWithValue(repo)],
        child: const AuraApp(),
      );
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: temaAura(),
      darkTheme: temaAuraEscuro(),
      locale: const Locale('pt', 'PT'),
      supportedLocales: const [Locale('pt', 'PT')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: _bloqueado
          ? EcraBloqueio(
              aoDesbloquear: () async => _abrir(await Bloqueio.desbloquear()))
          : const Scaffold(body: AuraCarregar()),
    );
  }
}

CustomTransitionPage<void> _fade(Widget child) => CustomTransitionPage<void>(
      child: child,
      transitionDuration: const Duration(milliseconds: 700),
      transitionsBuilder: (_, animation, __, c) =>
          FadeTransition(opacity: animation, child: c),
    );

final _router = GoRouter(
  initialLocation: '/splash',
  routes: [
    GoRoute(path: '/copia', builder: (_, __) => const CopiaPage()),
    GoRoute(
        path: '/digitalizar', builder: (_, __) => const DigitalizarPage()),
    GoRoute(
      path: '/paciente/:id/digitalizar',
      builder: (_, s) => DigitalizarPage(pacienteId: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/papeis',
      builder: (_, s) => PapeisPage(id: s.pathParameters['id']!),
    ),
    GoRoute(
        path: '/aniversarios', builder: (_, __) => const AniversariosPage()),
    GoRoute(
      path: '/paciente/:id/tratamentos',
      builder: (_, s) => TratamentosPage(id: s.pathParameters['id']!),
    ),
    GoRoute(
        path: '/copia/backup',
        builder: (_, __) => const CopiaPage(modo: 'backup')),
    GoRoute(
        path: '/copia/restore',
        builder: (_, __) => const CopiaPage(modo: 'restore')),
    GoRoute(
        path: '/configuracoes', builder: (_, __) => const ConfiguracoesPage()),
    GoRoute(path: '/feedback', builder: (_, __) => const FeedbackPage()),
    GoRoute(path: '/sobre', builder: (_, __) => const SobrePage()),
    GoRoute(
      path: '/paciente/:id/obesidade',
      builder: (_, s) => ObesidadePage(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/consentimentos',
      builder: (_, s) => ConsentimentosTratPage(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/consentimentos/assinar/:modeloId',
      builder: (_, s) => AssinarConsentTratPage(
        pacienteId: s.pathParameters['id']!,
        modeloId: s.pathParameters['modeloId']!,
      ),
    ),
    GoRoute(
      path: '/consentimento-trat/:id/pdf',
      builder: (_, s) => ConsentTratPdfPage(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/recomendacoes',
      builder: (_, s) => RecomendacoesPage(pacienteId: s.pathParameters['id']!),
    ),
    GoRoute(
        path: '/assinatura-medica',
        builder: (_, s) =>
            AssinaturaMedicaPage(medicoId: s.uri.queryParameters['medico'])),
    GoRoute(path: '/modelos', builder: (_, __) => const ModelosPage()),
    GoRoute(
      path: '/modelos/editar/:id',
      builder: (_, s) => EditarModeloPage(modeloId: s.pathParameters['id']),
    ),
    GoRoute(
      path: '/modelos/novo/:tipo',
      builder: (_, s) => EditarModeloPage(tipo: s.pathParameters['tipo']),
    ),
    GoRoute(path: '/splash', builder: (_, __) => const SplashPage()),
    GoRoute(
        path: '/perfil',
        builder: (_, s) =>
            PerfilPage(medicoId: s.uri.queryParameters['medico'])),
    GoRoute(
        path: '/perfil/novo', builder: (_, __) => const PerfilPage(novo: true)),
    GoRoute(path: '/medicos', builder: (_, __) => const MedicosPage()),
    GoRoute(
        path: '/privacidade',
        builder: (_, __) => const LegalPage(privacidade: true)),
    GoRoute(
        path: '/termos',
        builder: (_, __) => const LegalPage(privacidade: false)),
    GoRoute(
        path: '/perfil/inicio',
        builder: (_, __) => const PerfilPage(inicio: true)),
    GoRoute(path: '/', pageBuilder: (_, __) => _fade(const HomePage())),
    GoRoute(
      path: '/paciente/:id',
      builder: (_, s) => PacientePage(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/ficha',
      builder: (_, s) => FichaFormPage(
        pacienteId: s.pathParameters['id']!,
        novo: s.uri.queryParameters['novo'] == '1',
      ),
    ),
    GoRoute(
      path: '/paciente/:id/pdf',
      builder: (_, s) => FichaPdfPage(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/consent',
      builder: (_, s) => ConsentPage(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/fotos',
      builder: (_, s) => FotosPage(id: s.pathParameters['id']!),
    ),
    GoRoute(
      path: '/paciente/:id/comparar',
      builder: (_, s) => ComparadorPage(id: s.pathParameters['id']!),
    ),
  ],
);

class AuraApp extends ConsumerWidget {
  const AuraApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
        title: 'Aura',
        debugShowCheckedModeBanner: false,
        theme: temaAura(),
        darkTheme: temaAuraEscuro(),
        themeMode: ref.watch(temaModoProvider),
        locale: const Locale('pt', 'PT'),
        supportedLocales: const [Locale('pt', 'PT')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: _router,
        // bloqueia de novo depois de algum tempo fora da app
        builder: (context, child) =>
            GuardaBloqueio(child: child ?? const SizedBox.shrink()),
      );
}
