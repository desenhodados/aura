# Aura (Flutter)

Ficha de avaliação inicial de medicina estética, consentimento de imagens com assinatura, fotografias e PDF.

## Arrancar
```
flutter pub get
flutter run
```
Não há geração de código (build_runner). Funciona em Android, iOS e web.

## Publicação (versão web)
A cada alteração no `main`, o GitHub compila e publica a app (`.github/workflows/web.yml`), usando `tool/preparar_web.sh` para preparar a pasta `web/`:
- versões fixas: Flutter 3.50.1, `pubspec.lock` (com `--enforce-lockfile`) e ações do GitHub pelo código exato;
- tudo servido pela própria app: motor gráfico (`--no-web-resources-cdn`) e pdf.js (`web_extra/pdfjs/`);
- política de segurança de conteúdos (CSP) no `index.html`.

Para testar localmente o mesmo que é publicado:
```
./tool/preparar_web.sh
flutter pub get --enforce-lockfile
flutter build web --release --no-web-resources-cdn
```

### Endereço
A app está em **https://desenhodados.github.io/aura/** e fica nesse endereço.

Nota de segurança: em `desenhodados.github.io`, todos os sites publicados pela mesma conta GitHub partilham a mesma "origem" no navegador e podem ler o armazenamento uns dos outros. Por isso:
- **ligar o bloqueio** (Configurações › Segurança): nos aparelhos com suporte PRF (iOS 18+, Android com Chrome), a chave dos dados deixa de estar no navegador, e o que outro site conseguisse ler fica cifrado e inútil;
- **não publicar** outros sites no GitHub Pages desta conta, a não ser que sejam de confiança.

(Se um dia se quiser um domínio próprio: basta um ficheiro `CNAME` na raiz do repositório com o endereço, configurado também em *Settings › Pages*; antes, fazer uma cópia de segurança em cada aparelho e restaurá-la no novo endereço, porque os dados do navegador não mudam de endereço.)

## Dados
Tudo fica guardado localmente e **encriptado (AES)**: registos, fotografias e assinaturas.
A chave de encriptação fica no Keychain (iOS) / Keystore (Android).

## Bloqueio da app (Face ID, impressão digital, padrão ou PIN)
Em **Configurações > Segurança > Bloquear a app**. A app pede a autenticação do aparelho ao abrir e depois de 5 minutos fora dela; em segundo plano o conteúdo fica escondido.
- **Web**: usa uma chave de acesso (passkey) do aparelho. Com suporte PRF (iOS 18+, Android com Chrome, ...), a chave dos dados fica cifrada por ela e deixa de estar no navegador. Se a chave de acesso "Aura" for apagada das definições do aparelho, os dados só se recuperam com uma cópia de segurança.
- **Android/iOS** (`local_auth`): a chave dos dados já está no Keystore/Keychain.
  - Android: `MainActivity` tem de estender `FlutterFragmentActivity` e o `AndroidManifest.xml` precisa de `<uses-permission android:name="android.permission.USE_BIOMETRIC"/>`.
  - iOS: em `ios/Runner/Info.plist`:
```xml
<key>NSFaceIDUsageDescription</key>
<string>A Aura usa o Face ID para proteger os dados dos pacientes.</string>
```

## Animações, vibração e Lotties
- **Animações** (`lib/core/animacoes.dart`): transições entre ecrãs (no iPhone mantém o deslizar do iOS), cartões e listas a aparecer em cascata, passos da ficha e das boas-vindas a deslizar, avisos a abrir/fechar suavemente. Respeitam a opção "Reduzir movimento" do aparelho.
- **Lotties** (`assets/lottie/`, feitos para a Aura): `carregar.json` (no lugar da roda de carregamento) e `sucesso.json` (ecrãs de sucesso: consentimento guardado/assinado, cópia criada/restaurada, configuração concluída, médico adicionado, assinatura guardada, ficha concluída).
- **Vibração** (`lib/core/haptica/`): toque leve em seleções e mudanças de ecrã, mais firme ao guardar, dupla no sucesso e forte nos erros. Android (app ou Chrome) e iOS instalado: vibração do sistema; web no iPhone: só iOS 18+ (através do interruptor do Safari). Pode ser desligada em Configurações › Aparência › Vibração.

## Permissões (câmara e fotos)
**iOS** - em `ios/Runner/Info.plist`:
```xml
<key>NSCameraUsageDescription</key>
<string>A Aura usa a câmara para fotografar o paciente (com consentimento).</string>
<key>NSPhotoLibraryUsageDescription</key>
<string>A Aura pode importar fotografias da galeria para a ficha do paciente.</string>
```
**Android** - o `image_picker` não exige configuração extra.

## Dados do médico/a
No primeiro arranque a app pede os dados de quem a usa: nome, Médica/Médico, nº da cédula profissional, clínica, telefone e e-mail (os três últimos opcionais). Podem ser alterados em **Configurações > Médicos**.

### Vários médicos
A mesma app pode ser usada por vários médicos (Configurações > Médicos, ou "Médicos" no menu lateral):
- **Adicionar médico**: dados e assinatura, nos mesmos dois passos do primeiro arranque.
- **Médico ativo**: o que aparece nos documentos novos (recomendações, PDFs, consentimento de imagens).
- Em cada **consentimento informado** escolhe-se o médico/a responsável; o texto, a assinatura e a legenda acompanham.
- **Remover médico**: apaga os dados e a assinatura dele; os documentos já assinados não mudam. Se for o último, a app volta a pedir os dados de um médico.
Estes dados aparecem nos consentimentos, nas recomendações, nas mensagens e no cabeçalho dos PDFs. Nos modelos usam-se marcadores (ex.: `{a_dra} {nome_medico}`, `{cedula}`, `{da_medica}`, `{ela}`); a lista completa está no editor de modelos. Os documentos já assinados guardam o texto tal como foi assinado e não mudam.

## Consentimento de imagens
O texto está em `lib/features/consent/consent_texto.dart`; o responsável pelo tratamento vem dos dados do médico/a. Se mudares o texto, sobe `versaoConsentimento`. O texto deve ser revisto por um jurista/encarregado de proteção de dados.

## Documentos
- **Modelos** (ícone de documentos no topo da lista): consentimentos informados e recomendações pós-tratamento. Podem ser editados, apagados e criados novos. Usa {nome}, {primeiro_nome} e {data} nos textos.
- **Assinatura da médica**: guardada uma vez (menu dos consentimentos) e usada em todos os consentimentos novos.
- Recomendações: WhatsApp e e-mail abrem com a mensagem pronta; para enviar PDF como anexo usa "Gerar PDF" e "Partilhar".
