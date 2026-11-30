# Aura (Flutter)

Ficha de avaliação inicial de medicina estética, consentimento de imagens com assinatura, fotografias e PDF.

## Arrancar
```
flutter pub get
flutter run
```
Não há geração de código (build_runner). Funciona em Android, iOS e web.

## Dados
Tudo fica guardado localmente e **encriptado (AES)**: registos, fotografias e assinaturas.
A chave de encriptação fica no Keychain (iOS) / Keystore (Android).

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
