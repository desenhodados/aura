import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/models.dart';
import '../data/repositorio.dart';
import 'bloqueio/bloqueio.dart';

final repoProvider = Provider<Repositorio>(
  (ref) => throw UnimplementedError('repoProvider não inicializado'),
);

final pesquisaProvider = StateProvider<String>((ref) => '');

final pacientesProvider = StreamProvider<List<Paciente>>(
    (ref) => ref.watch(repoProvider).pacientes(ref.watch(pesquisaProvider)));

final pacienteProvider = StreamProvider.family<Paciente?, String>(
    (ref, id) => ref.watch(repoProvider).paciente(id));

final fichaProvider = StreamProvider.family<Ficha?, String>(
    (ref, id) => ref.watch(repoProvider).ficha(id));

final fichasPreenchidasProvider = StreamProvider<Set<String>>(
    (ref) => ref.watch(repoProvider).fichasPreenchidas());

final consentimentoProvider = StreamProvider.family<Consentimento?, String>(
    (ref, id) => ref.watch(repoProvider).consentimento(id));

extension ConsentimentoX on Consentimento {
  /// Só permite fotografar com consentimento de registo clínico e não revogado.
  bool get valido => revogadoEm == null && registoClinico;
}

final fotosProvider = StreamProvider.family<List<Foto>, String>(
    (ref, id) => ref.watch(repoProvider).fotos(id));

final ultimaCopiaProvider =
    StreamProvider<DateTime?>((ref) => ref.watch(repoProvider).ultimaCopia());

final consultasObesidadeProvider =
    StreamProvider.family<List<ConsultaObesidade>, String>(
        (ref, id) => ref.watch(repoProvider).consultasObesidade(id));

/// tipo: 'consentimento' ou 'recomendacao'
final modelosProvider = StreamProvider.family<List<Modelo>, String>(
    (ref, tipo) => ref.watch(repoProvider).modelos(tipo));

final consentimentosTratProvider =
    StreamProvider.family<List<ConsentimentoTratamento>, String>(
        (ref, id) => ref.watch(repoProvider).consentimentosTrat(id));

/// Chave da imagem da assinatura da médica (ou null se ainda não existe).
final assinaturaMedicaProvider = StreamProvider<String?>(
    (ref) => ref.watch(repoProvider).assinaturaMedica());

/// Assinatura de um médico concreto (por id).
final assinaturaDeProvider = StreamProvider.family<String?, String>(
    (ref, id) => ref.watch(repoProvider).assinaturaMedica(id));

/// Todos os médicos registados na app.
final medicosProvider = StreamProvider<List<PerfilMedico>>(
    (ref) => ref.watch(repoProvider).medicosStream());

/// Modo claro/escuro (guardado no aparelho).
final temaModoProvider = StateProvider<ThemeMode>((ref) =>
    ref.read(repoProvider).temaGuardado == 'escuro'
        ? ThemeMode.dark
        : ThemeMode.light);

final tratamentosRealizadosProvider =
    StreamProvider.family<List<TratamentoRealizado>, String>(
        (ref, id) => ref.watch(repoProvider).tratamentosRealizados(id));

/// Todos os pacientes (sem filtro de pesquisa), para os aniversários.
final todosPacientesProvider = StreamProvider<List<Paciente>>(
    (ref) => ref.watch(repoProvider).pacientes(''));

/// Dados do médico/a (null até serem preenchidos no primeiro arranque).
final perfilMedicoProvider = StreamProvider<PerfilMedico?>(
    (ref) => ref.watch(repoProvider).perfilMedicoStream());

/// Estado do bloqueio da app (impressão digital / Face ID / padrão / PIN).
typedef EstadoBloqueio = ({bool disponivel, bool ativo, bool protegeChave});

final estadoBloqueioProvider = FutureProvider<EstadoBloqueio>((ref) async {
  final ativo = await Bloqueio.ativo();
  return (
    disponivel: ativo || await Bloqueio.disponivel(),
    ativo: ativo,
    protegeChave: ativo && await Bloqueio.protegeChave(),
  );
});

/// Documentos em papel digitalizados de um paciente (mais recentes primeiro).
final documentosPapelProvider =
    StreamProvider.family<List<DocumentoPapel>, String>(
        (ref, id) => ref.watch(repoProvider).documentosPapel(id));
