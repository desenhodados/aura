import '../data/models.dart';

/// Marcadores do médico/a que podem ser usados nos modelos de documentos.
/// À esquerda o marcador, à direita o que aparece (exemplo para uma médica).
const marcadoresMedico = <(String, String)>[
  ('{nome_medico}', 'Clara Jorge'),
  ('{a_dra}', 'a Dra. / o Dr.'),
  ('{A_dra}', 'A Dra. / O Dr.'),
  ('{a_medica}', 'a médica / o médico'),
  ('{A_medica}', 'A médica / O médico'),
  ('{da_medica}', 'da médica / do médico'),
  ('{pela_medica}', 'pela médica / pelo médico'),
  ('{ela}', 'ela / ele'),
  ('{cedula}', 'nº da cédula profissional'),
  ('{clinica}', 'nome da clínica'),
  ('{telefone_medico}', 'telefone'),
  ('{email_medico}', 'e-mail'),
];

const _vazio = '________________';

/// Troca os marcadores do médico/a pelos dados guardados.
/// Sem dados (não devia acontecer: são pedidos no arranque), deixa linhas
/// em branco para preencher à mão.
String substituirMarcadoresMedico(String texto, PerfilMedico? m) {
  if (!texto.contains('{')) return texto;
  final f = m?.feminino ?? true;
  final valores = <String, String>{
    '{nome_medico}': m?.nome ?? _vazio,
    '{a_dra}': m == null ? 'o(a) Dr.(a)' : (f ? 'a Dra.' : 'o Dr.'),
    '{A_dra}': m == null ? 'O(A) Dr.(a)' : (f ? 'A Dra.' : 'O Dr.'),
    '{a_medica}': f ? 'a médica' : 'o médico',
    '{A_medica}': f ? 'A médica' : 'O médico',
    '{da_medica}': f ? 'da médica' : 'do médico',
    '{pela_medica}': f ? 'pela médica' : 'pelo médico',
    '{ela}': f ? 'ela' : 'ele',
    '{cedula}': m?.cedula ?? _vazio,
    '{clinica}': (m?.clinica ?? '').trim(),
    '{telefone_medico}': (m?.telefone ?? '').trim(),
    '{email_medico}': (m?.email ?? '').trim(),
  };
  var t = texto;
  valores.forEach((k, v) => t = t.replaceAll(k, v));
  return t;
}

// Letras (com acentos) para não apanhar partes de palavras.
const _letra = r'A-Za-zÀ-ÿ';

/// Converte os textos antigos, escritos para a Dra. Clara Jorge, em texto
/// com marcadores. Só troca as frases conhecidas; o resto fica igual.
/// Pode ser corrida várias vezes (não volta a mexer no que já converteu).
String marcarMedicoAntigo(String texto) {
  var t = texto;
  t = t.replaceAll(
      RegExp(r'a Médica Clara Jorge, com cédula profissional nº\.? ?57166 ?,'),
      '{a_dra} {nome_medico}, com cédula profissional nº {cedula},');
  t = t.replaceAll('A Dra. Clara Jorge', '{A_dra} {nome_medico}');
  t = t.replaceAll('a Dra. Clara Jorge', '{a_dra} {nome_medico}');
  t = t.replaceAll('Conheço pessoalmente a Dra. e',
      'Conheço pessoalmente {a_dra} {nome_medico} e');
  t = t.replaceAll(
      'com a Dra. e a conversa', 'com {a_dra} {nome_medico} e a conversa');
  t = t.replaceAll('conversa com ela', 'conversa com {ela}');
  t = t.replaceAll('A Dra. explicou-me', '{A_dra} {nome_medico} explicou-me');
  t = t.replaceAll('Clara Jorge', '{nome_medico}');
  t = t.replaceAll('57166', '{cedula}');
  RegExp palavra(String p) => RegExp('(?<![$_letra])$p(?![$_letra])');
  t = t.replaceAll(palavra('da médica'), '{da_medica}');
  t = t.replaceAll(palavra('pela médica'), '{pela_medica}');
  t = t.replaceAll(palavra('A médica'), '{A_medica}');
  t = t.replaceAll(palavra('a médica'), '{a_medica}');
  return t;
}
