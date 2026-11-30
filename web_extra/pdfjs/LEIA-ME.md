# pdf.js (servido pela própria app)

Ficheiros de `pdfjs-dist@6.2.108` (licença Apache-2.0, ver `LICENSE`), a
versão que o pacote `printing` usa para mostrar PDFs na web.

Antes, eram descarregados de `unpkg.com` cada vez que se abria um PDF.
Agora ficam na própria app (ver `web_extra/aura_config.js`), para não
correr código de terceiros na página que tem os dados dos pacientes.

Integridade do pacote npm (sha256 do .tgz):
b3e68d5cda70551a90b3f771419d379e20fc788ce056fa32de73608e01df47f4

Ao atualizar o pacote `printing`, confirmar a versão de pdf.js que ele
espera (`_pdfJsVersion` em `printing_web.dart`) e substituir estes ficheiros.
