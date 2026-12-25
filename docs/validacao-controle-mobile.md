# Controle f?sico no celular e no tablet

## Comportamento implementado

- A interface usa `PreferredInput` para apresentar toque, teclado e mouse ou gamepad. A capacidade de toque e o dispositivo que iniciou uma a??o s?o tratados separadamente. O editor de controles preserva as posi??es salvas quando interrompe um arraste incompleto.
- Soltar confirma Equip. Trocar de modo, perder o foco, abrir uma interface incompat?vel ou remover o personagem cancela a a??o. Defesa, corrida, mira, montaria e Shift Lock usam a entrada que iniciou o gesto para decidir o que limpar.
- Na barra r?pida, solte R1/RB para selecionar. Itens e habilidades imediatas mant?m o comportamento anterior. Para Thunder Wrath, segure o bot?o de ataque configurado, mire pelo centro da c?mera e solte para confirmar. Voltar cancela. O limite de cinco segundos usa a mesma confirma??o que a soltura. O servidor conserva a carga m?nima de 0,5 segundo e identifica a carga antes de confirmar ou cancelar.
- Entre toque e gamepad, o editor do Mental Realm mant?m a ferramenta, o alvo, a pr?via e as confirma??es que aguardam resposta. A c?mera livre limpa os eixos do controle desconectado. O gizmo responde ao dedo que iniciou o arraste. View/Create abre ou fecha o editor por press?o longa. Y/Tri?ngulo abre a navega??o do cat?logo.

## Verifica??o executada

| Ambiente | Entrada | Resultado |
| --- | --- | --- |
| Luau CLI no Windows | Sinais simulados de toque, teclado e gamepad | A revis?o original enviou um pedido de equipar ao interromper Equip. A vers?o corrigida enviou zero pedidos nesse cen?rio. A su?te final passou 10 verifica??es de toque e defesa, 13 de carga no servidor, 122 de bloqueio, 96 de introdu??o, 13 de pausa da introdu??o e 16 de golpes da introdu??o. |
| Studio no Windows, testes isolados | Sinais simulados e inst?ncias Roblox | Passaram 63 verifica??es de c?mera, 13 de invent?rio e 3 verifica??es adicionais de cancelamento de arraste. Passaram tamb?m 4 verifica??es da confirma??o e do cancelamento da habilidade no cliente. |
| Studio no Windows, Mental Realm | Sinais simulados e servi?os de teste | Passaram 31 verifica??es de ciclo das ferramentas, 7 de gestos e eixos, 49 de transforma??o, 22 de exclus?o e 39 de integra??o do hist?rico. |
| Studio Device Simulator, lugar de refer?ncia | iPhone 17 Pro e iPad Pro M5 de 13 pol. com toque emulado | Ambos reportaram `TouchEnabled` e prefer?ncia por toque. O projeto usa orienta??o `LandscapeSensor`. |
| Studio Controller Emulator, lugar de refer?ncia | Generic Gamepad | Registrou prefer?ncia por gamepad e eventos de `Gamepad1`. Remover o emulador retirou o controle da lista, e o toque voltou a ser detectado no simulador. |

O Selene passou em todos os scripts alterados e o Rojo 7.7.1 gerou o lugar a partir de `default.project.json`. O caso de Equip foi reproduzido com sinais simulados. A instrumenta??o do Play foi tempor?ria.

## Valida??o pendente

- Repetir com gamepads Bluetooth e USB em Android e iOS, incluindo entrada com pareamento pr?vio, desconex?o durante a a??o, reconex?o com desvio do anal?gico, menu do Roblox, perda de foco, mudan?a de orienta??o e respawn. Confirmar teclado e mouse, PC com gamepad e console, al?m dos glifos Xbox, PlayStation, Auto e remapeados.
- Concluir a introdu??o e a primeira miss?o s? com gamepad. Repetir com derrota e respawn, conferindo a transi??o para `Loot`, as respostas de di?logo, a mira com arco e rifle e o giro da c?mera durante Thunder Wrath.
- Concluir `ShrineOffering` em uma sess?o com a vers?o corrigida. Verificar constru??o e armazenamento, desconex?o durante transfer?ncia, contagem dos itens nos dois invent?rios, exclus?o e restaura??o do ba?, convites de dois jogadores e o bloqueio de edi??o para visitantes.
