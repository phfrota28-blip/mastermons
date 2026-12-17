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
