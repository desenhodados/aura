/// Falha ao autenticar ou ao ativar o bloqueio, com uma mensagem simples.
class BloqueioErro implements Exception {
  const BloqueioErro(this.mensagem);
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Minutos fora da app ao fim dos quais volta a pedir a autenticação.
const minutosAteBloquear = 5;
