#!/usr/bin/env bash
# Prepara a pasta web/ para compilar a versão web da Aura.
# Usado pela publicação no GitHub (.github/workflows/web.yml) e pode ser
# corrido localmente, para testar exatamente o mesmo que é publicado.
set -euo pipefail

# 1. Pasta web/ (criada pelo flutter create se o projeto ainda não a tiver)
if [ ! -d web ]; then
  tmp="$(mktemp -d)"
  flutter create --platforms=web --project-name aura "$tmp/app" >/dev/null
  cp -r "$tmp/app/web" ./web
  rm -rf "$tmp"
fi

# 2. Ícones e nome da app
if [ -d web_icones ]; then
  mkdir -p web/icons
  cp web_icones/Icon-*.png web/icons/
  cp web_icones/favicon.png web/favicon.png
fi
sed -i 's/"name": "[^"]*"/"name": "Aura"/; s/"short_name": "[^"]*"/"short_name": "Aura"/; s/"background_color": "[^"]*"/"background_color": "#FFF8F1"/; s/"theme_color": "[^"]*"/"theme_color": "#FFF8F1"/' web/manifest.json
sed -i 's|<title>[^<]*</title>|<title>Aura</title>|' web/index.html

# 3. Ficheiros servidos pela própria app (pdf.js e configuração)
cp -r web_extra/. web/

# 4. Política de segurança de conteúdos (CSP): só código da própria app.
#    - 'wasm-unsafe-eval': o motor gráfico do Flutter (CanvasKit) é WebAssembly.
#    - 'unsafe-eval': o pacote "printing" usa eval() para carregar o pdf.js.
#    - fonts.gstatic.com: só para letras especiais (ex.: emojis), se precisar.
#    - connect-src blob:: a app lê as fotografias escolhidas (câmara/galeria)
#      a partir de um endereço blob: criado pelo próprio navegador.
CSP="default-src 'self'; script-src 'self' 'wasm-unsafe-eval' 'unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; font-src 'self' data: https://fonts.gstatic.com; connect-src 'self' blob: https://fonts.gstatic.com; worker-src 'self' blob:; manifest-src 'self'; object-src 'none'; base-uri 'self'; form-action 'none'"
if ! grep -q 'Content-Security-Policy' web/index.html; then
  sed -i "s|<head>|<head>\n  <meta http-equiv=\"Content-Security-Policy\" content=\"$CSP\">|" web/index.html
fi
if ! grep -q 'aura_config.js' web/index.html; then
  sed -i 's|<script src="flutter_bootstrap.js" async></script>|<script src="aura_config.js"></script>\n  <script src="flutter_bootstrap.js" async></script>|' web/index.html
fi
grep -q 'Content-Security-Policy' web/index.html
grep -q 'aura_config.js' web/index.html
echo "web/ pronta."
