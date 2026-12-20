# OS irmão treinam — versão iPhone (Swift / SwiftUI)

Este é o seu app Android reescrito para iPhone. A lógica de contagem (flexão e agachamento), o jogo
contra bot, a campanha, a loja, o ranking, os amigos, os desafios online e a personalização foram
portados do código Java. O app usa o **mesmo Firebase** do Android, então jogadores de Android e de
iPhone aparecem no mesmo ranking e podem se desafiar.

## IMPORTANTE: iPhone não usa .apk

`.apk` é só do Android. No iPhone o arquivo equivalente é o **`.ipa`**, e a Apple só deixa instalar
um app que esteja **assinado**. Existem 3 caminhos:

| Caminho | Precisa de | Custo | Para quê |
|---|---|---|---|
| **A. Xcode direto no seu iPhone** | Um Mac + cabo | Grátis (o app expira em 7 dias) | Testar |
| **B. TestFlight / App Store** | Um Mac + conta Apple Developer | US$ 99 por ano | Distribuir para outras pessoas |
| **C. .ipa sem assinatura pelo GitHub** | Só o GitHub (sem Mac) + AltStore ou Sideloadly | Grátis (expira em 7 dias) | Testar sem Mac |

## Passo 1 — Firebase (já está pronto)

O app já vem com as chaves do `google-services.json` do Android (projeto `toscanetos-puch-up`), então
iPhone e Android usam o **mesmo Firestore** sem você baixar nada. Se um dia quiser usar o
`GoogleService-Info.plist` oficial do iOS, coloque-o em `PushUpFightiOS/` que ele passa a ser usado.

No console do Firebase > Firestore > Regras, confira que as regras deixam o app ler e escrever
(são as mesmas do Android).

## Caminho A — Xcode (Mac)

```bash
brew install xcodegen
cd PushUpFight_iOS
xcodegen generate        # cria o PushUpFight.xcodeproj
open PushUpFight.xcodeproj
```

No Xcode: clique no projeto > **Signing & Capabilities** > escolha seu **Team** (seu Apple ID) >
conecte o iPhone > **Run** (▶). No iPhone: Ajustes > Geral > VPN e Gerenciamento > confie no seu perfil.

## Caminho B — TestFlight / App Store

Igual ao A, mas com conta Apple Developer paga: Product > Archive > Distribute App > App Store Connect.

## Caminho C — Sem Mac, pelo GitHub (o "build do APK" do iPhone)

1. Suba esta pasta num repositório **privado** do GitHub.
2. Em Settings > Secrets and variables > Actions, crie o segredo **`GOOGLE_SERVICE_INFO_PLIST`**
   com o texto inteiro do arquivo `GoogleService-Info.plist`.
3. Aba **Actions > Build iOS > Run workflow**. Ele compila o app e gera o **`PushUpFight-unsigned.ipa`**
   (baixe em "Artifacts").
4. Instale esse .ipa no iPhone com **AltStore** ou **Sideloadly** (eles assinam com seu Apple ID grátis).

Esse workflow também serve para **conferir se o código compila**: o passo "Compilar" mostra qualquer erro.

## O que mudou do Android para o iPhone

| Android | iPhone |
|---|---|
| Java + XML | Swift + SwiftUI |
| CameraX + ML Kit Pose | AVFoundation + Vision (`VNDetectHumanBodyPoseRequest`) |
| SharedPreferences | UserDefaults |
| Firebase Firestore | Firebase Firestore (mesmo banco) |
| TextToSpeech | AVSpeechSynthesizer |
| Foto da galeria | PhotosPicker |

Os arquivos `PushUpAnalyzer`, `SquatAnalyzer` e `RepDetector` são cópia fiel da lógica Java, linha por linha.

## Avisos honestos (leia antes de testar)

- **Eu não consegui compilar nem rodar este código** (aqui não tem Mac nem Xcode). Ele foi escrito com cuidado,
  mas pode aparecer algum erro de compilação pequeno na primeira vez. Rode o workflow do GitHub ou abra no Xcode
  e me mande as mensagens de erro que eu corrijo.
- **A contagem pode se comportar diferente.** O Vision não entrega a profundidade (eixo Z) que o ML Kit entregava;
  o app usa só os sinais 2D (o Z era um dos 5 sinais do detector "joelho no chão"). Os limites foram calibrados no
  Android, então teste com o corpo todo na câmera e me diga se contar flexão/agachamento ficou mais fácil ou mais difícil.
- **Simplificações visuais:** o mapa da campanha virou uma lista por região; o fundo animado e algumas animações
  da tela inicial não foram portados. Todas as funções estão lá, só o visual dessas telas é mais simples.
- A campanha e a votação seguem as mesmas regras do Android (prêmios, estrelas, nocaute, 3 minutos para aceitar desafio).
- O nome interno do pacote mudou para `com.osirmaotreina.pushupfight` (a Apple não aceita `_` no ID do pacote).
- Dados salvos no Android (moedas, pontos, estrelas) **não passam** sozinhos para o iPhone: cada aparelho guarda os seus.
  O ranking e os amigos vêm do Firebase e aparecem nos dois.
