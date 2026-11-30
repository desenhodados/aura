// Configuração carregada antes da app (não pode ser um script "inline"
// por causa da política de segurança de conteúdos).
// O pacote "printing" passa a buscar o pdf.js à própria app, e não a unpkg.com.
window.dartPdfJsBaseUrl = new URL('pdfjs/', document.baseURI).href;
