# Prompt de implementação — controle físico no celular e no tablet

Corrija os problemas de uso de gamepad Bluetooth ou USB em aparelhos com tela sensível ao toque no Samurai Rampage. O jogador deve conseguir entrar com o controle conectado, concluir a introdução e a primeira missão, lutar, administrar o inventário e voltar ao toque se o controle desconectar. Preserve o jogo por toque, teclado e mouse, PC com controle e console.

Leia `Agents.md` e confirme os trechos abaixo na versão atual. A análise é estática, feita na revisão `682c85a`. Os números de linha servem para localização. Reproduza os efeitos em execução antes de classificá-los como observados. Implemente as correções em etapas pequenas e teste cada etapa. Evite reescrever o sistema de controles.

## 1. Prepare a reprodução

- Os caminhos de Controllers abaixo partem de `src/StarterPlayer/StarterPlayerScripts/Controllers/`. Os de `Actions/` e `InputController.luau` partem de `src/StarterPlayer/StarterCharacterScripts/`.
- Registre em desenvolvimento a sequência de eventos por ação, incluindo dispositivo, botão, estado, personagem, interface aberta e motivo do cancelamento. Para habilidades, conte as solicitações enviadas e os golpes efetivamente executados. Remova o diagnóstico temporário ao terminar.
- Compare três condições no mesmo celular. Inicie com o gamepad pareado, conecte durante uma ação por toque e desconecte durante uma ação do controle. Repita com o menu do Roblox, perda de foco e respawn. Registre quando `PreferredInput` realmente mudar. Um toque isolado na interface pode ocorrer enquanto o gamepad continua preferencial, como explica o [guia de entrada do Roblox](https://create.roblox.com/docs/input).

## 2. Prioridade alta — impedir ações involuntárias e estados presos

### 2.1. Diferencie soltar de cancelar

Em `DeviceController.luau:53–78,140–147,173–190,266–346`, esconder, remover ou limpar botões pressionados chama o callback com `End`. Em `Actions/EquipWeapon.luau:27–125`, esse estado pode sacar ou guardar a katana. Para reproduzir, mantenha Equip pressionado no toque e faça a entrada preferencial mudar para gamepad antes de soltar. Repita com a espada já na mão.

- Reserve `End` para uma liberação intencional. Use `Cancel` nas interrupções, inclusive ao entrar no editor de botões, ocultar um controle pelo tutorial ou remover o personagem. Antes de mudar o contrato compartilhado, revise os consumidores de `BindAction`, inclusive corrida, defesa, montaria e pesca.
- Guarde a origem de cada ação mantida. Retire o registro antes de disparar seu callback. Ignore liberações tardias e garanta que cancelar o toque não solte uma defesa já assumida pelo gamepad. Se um botão for registrado novamente, garanta que a próxima pressão use o callback atual. Hoje `BindAction` atualiza a tabela e pode retornar mantendo a função anterior na conexão do botão.
- Em `EquipWeapon`, a limpeza de `Equipping` e `EquipHold` precisa funcionar mesmo quando uma restrição impede iniciar a ação. Preserve o fluxo explícito de `CallUnequipWeaponClient`.
- Compare `DeviceController:BindAction` com `InputController.Caller:18–40` e `ConsoleControlsController:78–112`. Os botões de toque chamam callbacks diretamente. Impeça que um toque de interface inicie combate por trás da roda, inventário ou diálogo. Preserve as exceções necessárias, incluindo fechar a roda e praticar a ação autorizada no tutorial.

**Aceite** — Interromper Equip envia zero pedidos de equipar ou desequipar. Soltar normalmente executa uma única vez. Defender, trocar de dispositivo e soltar não deixa bloqueio ativo nem interrompe uma nova defesa.

### 2.2. Recupere câmera, movimento e mira

- Em `ConsoleControlsController.luau:101–136,271–299`, desconectar chama `ReleaseInputs`, mas a limpeza explícita de `ShiftLocked` e da fonte `"Console"` ocorre na remoção do personagem. Ative Shift Lock, segure para trocar o ombro e desconecte antes e depois de 0,4 s. Invalide o temporizador e remova apenas a trava que pertencia ao controle perdido. Preserve a fonte `"Bow"`, o lock-on intencional e os demais donos da câmera. Confira `CameraController.luau:256–269,670–712` e `docs/camera-controls.md`. Teste o zoom por pinça e a reconexão com leve desvio do analógico.
- Em `Actions/Run.luau:24–39,78–83`, a corrida deduz a origem por `IsMobile()` e pelo botão fixo L3, e ignora `Cancel`. Use a origem registrada no início, respeite remapeamentos e preserve o comportamento de alternar corrida por toque e gamepad. Ao perder o controle que iniciou a corrida, interrompa o gasto de stamina indevido. Teste L3 e um botão remapeado.
- Em `BowController.luau:246–268,655–695,720–750,840`, o retorno antecipado fora do toque pode preservar `MobileFocusRequested`. Ative Focus por toque e conecte o controle. Limpe o foco de toque e a mira que perdeu sua origem. Garanta que a interrupção não dispare flecha ou tiro. Verifique arco e rifle separadamente.
- Em `Actions/LockOn.luau:99–107,316–325`, a leitura inicial usa `Gamepad1`, mas os eventos seguintes aceitam qualquer controle. Use a mesma origem para ambos. A desconexão de um segundo controle não deve soltar ações do primeiro.

**Aceite** — Ao voltar ao toque, o jogador recupera movimento, salto, câmera e os botões válidos para o equipamento atual sem reiniciar o personagem. Nenhum disparo, troca de ombro ou troca de alvo resulta da desconexão.

### 2.3. Permita mirar habilidades carregáveis

`UI/HotbarController.luau:549–559` envia `Begin` e `End` consecutivos para toda habilidade rápida selecionada pelo controle. Nas linhas 638–740, a mira depende de `Mouse.Hit` e `Mouse.UnitRay`. Confira a definição de `ThunderWrath` em `src/ReplicatedStorage/Index/Items/Skill/Artifact/Legendary/ThunderHeart/` e o respectivo módulo em `src/ServerStorage/Services/SkillService/Artifact/Legendary/ThunderHeart/`. O jogador perde a janela de ajuste da mira. O servidor pode aguardar a carga mínima de 0,5 s e ainda executar o golpe.

- Preserve a seleção instantânea de itens e habilidades simples. Para habilidades com `FireOnRelease`, permita controlar a duração. Como proposta, soltar R1/RB seleciona a habilidade, segurar o botão de ataque configurado inicia a carga, soltar confirma e Voltar cancela. Indique os comandos na UI existente e impeça que o mesmo gesto também ataque com a espada. Se já existir uma convenção equivalente no projeto, use-a e explique a escolha.
- Durante a mira com controle, use o centro da câmera ou a retícula ativa e recalcule o alvo na confirmação. Preserve filtros de camada, alcance, validação e autoridade do servidor. Teste após mover o cursor no inventário e com a câmera girada durante a carga.
- Unifique liberação e limite de tempo para enviar no máximo uma confirmação por carga. O trecho `Acc >= MaxHoldDuration` pode repetir o envio quando `LockOnRelease` está ativo. Invalide tarefas antigas, restaure movimento, orientação e animações. Verifique também a interrupção de uma habilidade por toque quando a hotbar é ocultada ou o inventário abre.
- **Cuidado com o servidor.** Em `ThunderWrath.Caller`, qualquer estado diferente de `Begin` entra no caminho de liberação. Não encaminhe `Cancel` diretamente a esse ramo. Trate o cancelamento da carga correta de forma explícita e idempotente, considerando `SkillService/init.luau:53–72,150–188`. Preserve cooldown, custos, uso por NPCs e demais habilidades. Não cancele habilidades alheias à ação interrompida.

**Aceite** — Teste liberação curta, carga superior a 0,5 s, limite de 5 s, cancelamento, morte e desconexão. Cada confirmação válida produz um golpe no ponto escolhido e cada cancelamento anterior à confirmação produz zero golpes.

## 3. Prioridade média — interface e progressão

1. **Modo de entrada.** `DeviceController.luau:165–171,318–346` agrupa gamepad e teclado em `Desktop`. `InputGlyphController.luau:36–62` já distingue três modos. Reutilize uma resolução comum para apresentação, mantendo compatibilidade com os consumidores de `DeviceChanged`. Separe capacidade de toque, preferência atual e origem de uma ação. Preserve o layout salvo. Em `UI/MobileControlsController.luau:60–70,230–267`, defina o que ocorre se o botão for removido durante o arraste. Cancele a edição incompleta sem sobrescrever posições confirmadas.
2. **Roda e barra rápida.** Confira `UI/ActionWheelController.luau:334–405,490–512` e `UI/ConsoleHotbarController.luau:242–254,294–306`. A roda guarda a origem da abertura. Se aberta por toque, o analógico não foi vinculado. Se aberta pelo controle, as fatias ignoram toque. Ao trocar efetivamente de modo durante a seleção, feche sem confirmar ou transfira o controle explicitamente. Limpe seleção, atributos e vínculos temporários. Preserve a confirmação normal por L1/R1 e o submenu de emotes. Teste o menu do Roblox com a roda aberta.
3. **Inventário e diálogo.** Verifique `UI/InventoryGamepadController.luau:35–60,74–118,201–232`, `UI/InventoryDragController.luau:322–349` e `UI/DialogController.luau:629–676`. Teste toque curto, pressão de 0,5 s, arraste por R2, rotação e desconexão. Cancele apenas o gesto interrompido, sem mover, descartar ou duplicar itens. O diálogo usa `Activated` nas respostas e o atalho explícito de pular texto usa o mouse. Verifique no Studio se foco, navegação, paginação e respostas funcionam só pelo gamepad. Se necessário, selecione a primeira resposta válida quando estiver pronta e restaure o foco ao sair. O gesto de pular texto não deve escolher uma resposta.
4. **Indicações e interação.** `UI/PromptController.luau:41–53` remove o prefixo de `GamepadKeyCode.Name`, ignorando a família PlayStation. `KeybindController.luau:129–151` atualiza `Combat`, enquanto `UI/GameplayHintsController.luau:30–36` lê `Ranged`. Reutilize `InputGlyphController`, o atlas e os atalhos efetivos de ataque, defesa e arma à distância. Confira o texto fixo de rotação em `UI/InventoryDragController.luau:82`. Teste Xbox, PlayStation, Auto e remapeamento com o prompt visível. Compare os prompts considerados por `ConsoleControlsController:216–223` com os filtros de camada e visibilidade de `UI/PromptController:158–174`. Um prompt invisível não deve bloquear chute ou escalada.

## 4. Mental Realm — entrada, construção e armazenamento

Teste a jornada completa de `ShrineOffering` com controle físico e com troca para toque no meio da construção. Preserve as restrições de proprietário, estado do personagem e disponibilidade do Realm em `UI/RealmEditorController.luau:32–95`. Confira os fluxos a seguir antes de alterar a interface.

### 4.1. Prioridade alta — preservar a edição e o resultado de pedidos enviados

Em `UI/RealmReticleController.luau:98–109,504–506`, toda mudança de `PreferredInput` chama `Close()`. Isso pode cancelar uma colocação, sair da exclusão ou descartar a seleção. Em `RealmTransformController.luau:430–432`, a transformação também é cancelada diretamente. Toque e gamepad já compartilham `UsesReticle()` em `RealmPointerController.luau:17–38`.

- Selecione um objeto, mova, gire ou redimensione sem aplicar e desconecte o controle. Faça também o caminho inverso durante a prévia de um baú. Preserve a ferramenta, o alvo ainda válido, a transformação e a prévia em transições entre toque e gamepad. Encerre apenas o gesto interrompido. Atualize botões, foco e dicas. Não confirme nem exclua ao trocar de dispositivo. Mantenha o cancelamento explícito, a saída real do editor e a limpeza de alvos removidos.
- Repita a troca **após** confirmar e antes da resposta do servidor. `RealmPlacementController.luau:71–95,327–365`, `RealmTransformController.luau:62–103,318–349,418–432` e `RealmDeletionController.luau:49–80,155–163` limpam ou consultam `Pending`. Se o cliente esquecer um pedido, poderá ignorar o resultado de uma alteração já processada. Preserve o identificador e a espera durante a troca, impeça reenvio e trate sucesso, recusa e tempo esgotado. Uma resposta antiga não deve alterar uma nova sessão.
- Valide colocação, cópia, movimento, transformação, exclusão e histórico. Cada confirmação gera no máximo um pedido e um efeito no servidor. Confira custo, quantidade de objetos, visibilidade do original e desfazer/refazer. Preserve as validações do `RealmBuildingService`.

### 4.2. Prioridade alta — câmera livre e multitoque

- `RealmFreecamController.luau:74–83,189–225,301–338` guarda os dois analógicos e os gatilhos em `InputChanged`. O tratamento explícito de `InputEnded` limpa toques. Falta uma limpeza específica dos eixos na desconexão. Desconecte segurando cada analógico e L2/R2. Zere só os eixos da origem perdida, trate o fim dos gatilhos e impeça a reutilização de valores antigos ao fechar o catálogo ou voltar do foco de texto. Verifique se a câmera fica parada sem nova entrada. Preserve a zona morta e os gestos de toque válidos.
- Em `UI/RealmGizmoController.luau:294–312,400–421`, qualquer toque pode atualizar ou encerrar o arraste. Segure uma alça com um dedo, mova e solte outro. Associe o arraste ao `InputObject` inicial. Impeça que o segundo toque substitua o primeiro ou que a câmera interprete o mesmo gesto. Ao cancelar, limpe o arraste sem aplicar a transformação.
- Em `RealmGamepadController.luau:234–260`, segurar View/Create por 0,4 s alterna o editor. O temporizador decide entre abrir e fechar pelo estado no fim da espera. Teste abrir o menu Roblox, focar a busca, sair pelo toque e desconectar durante essa espera. Invalide a intenção antiga se mudar a sessão, o foco, a origem ou o estado de abertura. Preserve a pressão curta e a alternativa da barra superior. Ao sair, restaure câmera, personagem, HUD e controles conforme o estado anterior.

### 4.3. Prioridade média — catálogo, comandos e tutorial

- **Cursor e seleção.** Compare `RealmGamepadController.luau:38–54,187–231,283–303` com `RealmPointerController.luau:30–47`. O catálogo pode desativar um cursor que já estava ativo, e uma seleção de UI remanescente bloqueia a mira central. Registre quem abriu o cursor. Ao fechar, restaure somente o estado que pertence ao editor. Teste Y, B, seleção com A, busca de texto, escolha de objeto, retorno à retícula e uso do analógico. Navegar pela UI não deve mover, colocar ou apagar objetos no mundo.
- **Grade e histórico.** `UI/RealmBuildMenuController.luau:65–83,399–405` esconde `Tools` no toque, incluindo os botões de histórico e o painel de `UI/RealmSnapPanelController.luau:61–99`. `RealmBuildSettingsController.luau:65–83` usa G e T. Verifique o acesso à grade e ao passo de rotação pelo cursor do controle e após desconexão. Garanta alternativas acessíveis por toque sem perder a prévia. Preserve os diferentes usos do direcional para histórico e transformação. Não anuncie comandos indisponíveis nas dicas de `UI/RealmHintsController.luau`.
- **Missão do baú.** Em `Quests/ShrineOffering.luau:76–104,137–177`, a dica de meditar já varia por entrada. As dicas de abrir e sair do editor apontam para a barra superior. Mostre também o comando de segurar View/Create e o acesso ao catálogo por Y com os glifos da família ativa. Verifique o botão de avançar de `UI/MenuTutorialController.luau` e mantenha a tradução das dicas. Preserve o cancelamento intencional da prévia quando a missão avança para `OpenChest`.

**Teste de ponta a ponta** — Medite pelo menu radial, avance as instruções, entre no Mental Realm e abra o editor. Acesse Utility → Storage → Simple Chest. Posicione o baú gratuito, saia do editor e abra o baú correto. Mova um item entre mochila e baú, gire, cancele um arraste e desconecte durante uma transferência. Verifique a contagem dos dois lados em `UI/RealmStorageController.luau:118–164,339–390` e `UI/InventoryDragController.luau:374–533`. Feche, medite e volte ao mundo. Confira o progresso em `src/ServerStorage/Index/Quests/ShrineOffering.luau:171–210`, inclusive ao excluir e restaurar o baú antes de abri-lo. Em uma sessão de teste com dois jogadores, verifique aceitar e recusar convites e confirme que um visitante não consegue editar o Realm do anfitrião.

Amplie `tests/RealmToolLifecycle.spec.luau` e confira `tests/RealmTransform.spec.luau`, `tests/RealmDeletion.spec.luau` e `tests/RealmHistoryIntegration.spec.luau`. Cubra troca de dispositivo com prévia ativa, resultado atrasado, gatilho desconectado e segundo dedo durante o arraste.

## 5. Valide antes de encerrar

Na primeira missão, confira as instruções de inventário em `Quests/FirstMission.luau:94–139` e as atualizações da lição em `IntroCombatTutorialController.luau:59–65,216–231`. No servidor, use `src/ServerStorage/Index/Quests/FirstMission.luau:504–517,996–1034` como referência para derrota e respawn. A correção dos controles deve manter essas regras de progressão.

| Cenário | Resultado esperado |
| --- | --- |
| Introdução e primeira missão usando apenas gamepad | Completar as lições, falar com Kawashiri, obter e equipar a katana, falar com Kihei, lutar, vasculhar as caixas e retornar a Kawashiri. Repetir perdendo a luta. Preservar a passagem para `Loot` e o progresso após respawn. |
| Toque → controle → toque durante tutorial, combate e menus | A dica corresponde à ação permitida, sem ações duplicadas, botões ausentes, menu preso ou confirmação acidental. |
| Desconectar segurando defesa, Equip, mira, galope, R1 ou L1 | A ação interrompida é limpa uma vez. A liberação tardia não afeta a próxima ação. |
| Repetir dez trocas e três respawns | Uma resposta por pressão, sem callbacks de personagens antigos. Layout preservado após girar a tela e voltar ao jogo. |
| Android e iOS disponíveis, PC com teclado e mouse, PC ou console com gamepad | Registrar plataforma, modelo do controle, modo de entrada, resultado e testes pendentes. Separar aparelho real de emulação. |

Siga a arquitetura Knit e a tipagem do projeto. Mantenha a lógica de entrada no cliente e validações de gameplay no servidor. Para conferir ou ajustar instâncias de UI, use o MCP do Studio e os templates existentes. Prefira eventos, evite novos loops de espera e preserve as configurações salvas.

Adicione testes de regressão para transições, cancelamentos e contagem de confirmações. Use como referência `tests/BlockLifecycle.spec.luau`, `tests/CameraControls.spec.luau` e `tests/InventoryMergeDrag.spec.luau`. Execute os testes aplicáveis, Selene em todos os scripts alterados e `rojo build default.project.json -o <arquivo-temporario.rbxl>`. Entregue causas, arquivos alterados, decisões sobre comandos, resultados e pendências. Não declare um teste físico como aprovado sem executá-lo.
