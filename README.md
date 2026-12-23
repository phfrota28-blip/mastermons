# Mastermons

RPG de anime 3D no Roblox, inspirado em Pokémon: explore o mundo com câmera de cima, recrute Animons, monte um time de até 6 e lute em batalhas por turno.

Place no Roblox: `animonX` (placeId 131201626650489).

## O que está aqui

Todo o código Luau do jogo, organizado para o [Rojo](https://rojo.space):

| Pasta | Vai para no Studio |
| --- | --- |
| `src/ReplicatedStorage/Mastermons/Data` | `ReplicatedStorage.Mastermons.Data` (personagens, golpes, mundo, tipos, animações) |
| `src/ReplicatedStorage/Mastermons/Shared` | `ReplicatedStorage.Mastermons.Shared` (rede, VFX, som, cenário) |
| `src/ServerScriptService/Mastermons` | `ServerScriptService.Mastermons` (batalha, mundo, dados salvos) |
| `src/StarterPlayer/StarterPlayerScripts` | `StarterPlayer.StarterPlayerScripts` (HUD, UI de batalha, câmera, pesca) |
| `src/ServerStorage/BuildKit.luau` | `ServerStorage.BuildKit` (ajudantes usados só para construir o mapa) |

Extensões: `.server.luau` = Script, `.client.luau` = LocalScript, `.luau` = ModuleScript.

## O que NÃO está aqui

O mapa (`Workspace.World`, cerca de 15 mil peças), as arenas (`ServerStorage.ArenaTemplates`), o modelo da Aniball (`ReplicatedStorage.Mastermons.AniballTemplate`) e o terreno continuam salvos só no place do Roblox. O projeto usa `$ignoreUnknownInstances`, então sincronizar com o Rojo **não apaga** essas coisas.

## Como usar com o Rojo

1. Instale o Rojo (CLI) e o plugin do Rojo no Studio.
2. Nesta pasta: `rojo serve`
3. No Studio, abra o place `animonX` e clique em **Connect** no plugin do Rojo.

## Rework (dezembro 2026)

Inspirado em dois vídeos de referência: *Animon* (visual de anime, batalhas cinematográficas, revelação de captura) e um jogo estilo *Pokémon Brick Bronze* (fluxo clássico de batalha, correr pelo mapa).

- **Gráficos** (`Graphics.client.luau`): bloom, correção de cor, raios de sol, profundidade de campo, atmosfera e nuvens criados pelo cliente. Cada área (mesmas caixas da música em `Data.Audio`) tem sua própria cor e partículas no ar (pétalas, folhas, vaga-lumes, esporos, brasas), com transição suave. Segue o nível de efeitos das Configurações.
- **Batalha** (`BattleUI.luau` + novo `BattleFx.luau`): tela de encontro com faixa diagonal e "VS", painéis novos com retrato, barra de HP com "dano fantasma" e tremida ao levar golpe, menus em cartões (teclas 1–4, Backspace/Q volta), cortes de câmera por cima do ombro do atacante e close no desmaio/captura, banners de CRÍTICO / SUPER EFETIVO com flash, números de dano que "estouram", tela de VITÓRIA com confete e DERROTA.
- **Captura**: ao recrutar, revelação em fundo cósmico com raios de luz, retrato de corpo inteiro, estrelas de raridade e selo **NEW!** na primeira vez (o servidor agora envia `id` e `isNew`).
- **Correr**: feito pelo `QoLClient.client.luau` que já estava no place (Shift, L3 ou botão RUN). O `Sprint.client.luau` antigo foi removido para os dois não brigarem pela velocidade.

### Segunda rodada

- **Escolha do inicial** (`StarterCeremony.luau`): cerimônia no laboratório no lugar do cartão parado. As três Aniballs abrem uma a uma, os iniciais ficam enfileirados na frente da mesa, e um carrossel (◀ ▶, A/D, setas, deslizar no celular) leva a câmera de um para o outro com holofote. Painel com tipo, vantagem/desvantagem no triângulo, atributos, habilidade e golpes. Confirmação, comemoração com confete, e só então o servidor recebe a escolha.
- **Guia de missão** (`QuestGuide.client.luau`): setas brilhando no chão (com pathfinding) levando ao objetivo da missão atual, farol de luz e distância.
- **Animações mais fluidas**: as animações de golpe feitas no Blender agora usam curva suave (Catmull-Rom) e entram/saem misturando com a pose normal, em vez de mudar de pose em linha reta.
- **Evolução**: cena própria com a forma antiga piscando com a nova cada vez mais rápido, explosão de luz e revelação.
- **Subiu de nível**: cartão com retrato e o ganho de cada atributo.
- **Cura** (`HealFx.client.luau`): bandeja com o time, barras de HP enchendo uma a uma e anéis de luz verde (Casas de Cura e a Mãe).
- **Grama alta** (`GrassFx.client.luau`): folhas saltam dos pés ao andar em zona de encontro.

### Terceira rodada: escolha dos iniciais (dezembro 2026)

Assisti os dois vídeos inteiros e refiz a escolha dos iniciais juntando os dois:

- **Do Animon:** a escolha acontece num vazio cósmico (estrelas, nebulosas, pedras flutuando). Três cápsulas grandes giram no espaço; a que você olha vai para trás do pedestal, abre e o inicial sai dela, fala uma frase num balão de quadrinho e aparece num "cut-in" de anime. Embaixo fica o banner inclinado "CHOOSE <nome>" na cor do tipo, com < e > dos lados; no canto, o selo MISSION: CHOOSE A STARTER. Ao escolher, o nome entra como título gigante, um feixe de luz cai no parceiro e as outras cápsulas voam para longe.
- **Do Brick Bronze:** uma faixa no topo com os três iniciais sobre as cores dos tipos (clique para pular para um), e o Professor Kiri pergunta "So you'd like X, the Y-type Animon?" com SIM / NÃO antes de ser definitivo.
- Depois disso o jogo volta ao laboratório e o Rival Kai pega o inicial que tem vantagem sobre o seu (já existia).
- Controles: A/D, setas, LB/RB, deslizar no celular, Enter/A para escolher, Backspace/B ou LATER para sair.
- O cenário é só do jogador (criado no cliente bem acima do mapa) e é apagado no fim.

### Versão única (dezembro 2026)

Esta branch junta todas as outras branches do projeto **e** o que só existia no place do Studio (animonX), lido sem alterar o place:
- Novos no repositório: `LearnMoveUI` (escolher o golpe a esquecer), `MoveLearn`, `MoveFX`, `QoLClient` e `CityKit` (registrado no `default.project.json`).
- As edições feitas direto no Studio em scripts compartilhados (Characters, World, Moves, Net, Settings, VFX, BattleService, DataService, Main, WorldService, Client, BattleUI, HUD, UIKit, Graphics) foram juntadas com as mudanças desta branch.
- Antes de sincronizar com o Rojo, faça uma cópia do place (File > Save a Copy).
