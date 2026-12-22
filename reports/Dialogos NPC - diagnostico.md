# Diálogos com NPCs — diagnóstico de profundidade e plano

Resultado de seis subagentes (auditoria do sistema, pesquisa de época, mecânicas de outros jogos, medição do grafo, leitura de conversas reais e arcos profundos). Base: branch `feature/npcs`.

## 1. Números do sistema atual

- **Profundidade máxima:** 5 trocas com aldeão e 4 com guarda desconhecido. Toda conversa é `Chat → tópico → pergunta → resposta → volta ao Chat`. Não existe caminho mais fundo que isso.
- **Conversa média:** chega sempre ao limite de 10 trocas, mas repete o mesmo menu 3,5 a 6,5 vezes e repete falas idênticas 1,2 a 3,8 vezes (em 60% a 99% das conversas).
- **Conteúdo:** 55 opções e 239 respostas. Só 53 respostas variam por situação (profissão 23, personalidade 21 — quase todas em provocações —, estação 7, clima 6, horário 2) e só 9 lembram do passado do jogador.
- **Falas distintas por NPC:** de 42 (desconhecido) a 62 (confidente) para aldeões, e de 30 a 45 para guardas. Clima, estação e horário somam só 3 a 5 falas.
- **Até o assunto pessoal:** no mínimo 3 trocas. Com um guarda desconhecido é impossível. "AskWork" tem uma única fala fixa por profissão.
- **Amizade:** conversar dá no máximo +5 por conversa e trava em 30. "Amigo" (40) só se alcança com favor; "Confidente" (70) exige 6 conversas e 2 favores. Um golpe tira 60.
- **Opções escondidas:** "PraiseWatch" some para 52% a 60% dos desconhecidos (limite de 4), "Apologize" do início nunca aparece e "AskTrade" é inalcançável.
- **Memória:** só dura enquanto o NPC vive no servidor. Nome, profissão e família são sorteados a cada spawn, e nada fica salvo no perfil.

## 2. Piores quebras de imersão (leitura de conversas reais)

1. Ninguém trata o samurai como samurai: nenhum "sir"; usam o nome do Roblox ("Kenta_RBX? Odd name."), "Traveler", e zombam das "fancy swords".
2. "Tell me more" e "Leave it to me" são respostas genéricas e ignoram o assunto (boato de bandido responde sobre imposto; esposa doente responde sobre bandidos).
3. Fatos pessoais são sorteados de novo a cada pergunta: a esposa está grávida e, na pergunta seguinte, tosse à noite. `{Someone}` e `{Woman}` mudam de nome a cada fala.
4. Não há memória entre visitas: o NPC pergunta de novo o que você faz ali, repete a frase do trabalho e nunca agradece favores.
5. A personalidade (Timid, Proud, Gossip...) só aparece em provocação e ameaça.
6. A recompensa pela cabeça do jogador é tratada de forma inconsistente: "Greet" encerra em 2 falas e "Introduce" ignora.
7. Expressões fora de época: "Speak of the devil" (Lines.luau:1501), "you're alright, you know that?", "Heavy as sin", "Raised by wolves", "officer", "cell", "crybaby", "Pull up a crate", "Boo!".
8. Clima e horário ignorados: "Good day" à meia-noite, nada sobre a chuva enquanto chove.
9. "Something else" e "Back" gastam turnos do limite de 10.

**Onde o jogador mais quer liberdade:** perguntar onde, quem e quando depois de um boato; oferecer ajuda real depois de ouvir uma preocupação; negar, subornar ou pedir silêncio quando procurado; afirmar quem é (samurai, rōnin); retomar um assunto da visita anterior.

## 3. Guia de época (resumo)

- **Tratamento:** o camponês diz "sir", "honored sir" ou "master samurai" (o nervoso exagera com "my lord"). Ao rōnin, mais seco: "you there, swordsman". O samurai fala com o povo sem cerimônia: "You, fisherman." O comerciante bajula. Humildade ("a mere farmer like me") uma vez por fala. Proibido: "-sama", "nani", "baka", "thee/thou", gíria moderna.
- **Medo e lei:** kirisute-gomen (o samurai podia matar na hora quem o insultasse, mas respondia ao magistrado). O guarda diz "Come quietly", chama reforço e tenta prender vivo.
- **Desculpas em níveis:** reverência e "Forgive me", reverência profunda com presente, dogeza para falta grave. Recusar uma desculpa exigida era gatilho clássico de violência.
- **Vila:** headman (shōya/nanushi), grupos de cinco famílias que respondem juntos por imposto e crime, nengu de 40% a 50% da colheita pago pela vila inteira.
- **Estações:** plantio e sanaburi na primavera; capina, mushi-okuri e Bon no verão; o "210º dia" dos tufões; colheita e fiscal do imposto no outono; lenha, dívida e doença no inverno.
- **Folclore:** raposas de Inari, kappa na curva do rio (pepinos), tanuki, Sai-no-kami na divisa.
- **Rōnin:** temidos (bandidos), alvo de pena e desprezo, às vezes contratados como protetores.
- **Provérbios:** "The post that sticks out gets hammered down", "Fall seven times, rise eight", "Even monkeys fall from trees", "Gold coins to a cat", "The samurai hasn't eaten, yet he picks his teeth".

## 4. Padrão de conversa profunda

1. **Abertura com lembrança:** a primeira fala lê a marca mais recente (promessa, dívida, insulto, favor).
2. **Conversa leve:** estação, clima, horário e uma fala do ofício.
3. **Fio pessoal por confiança:** desconhecido só reclama; conhecido conta o problema; amigo fala da família e do que está em jogo; confidente revela um segredo que pode ser traído.
4. **Pergunta do NPC:** obriga o jogador a se posicionar (identidade, promessa, preço, crença). A resposta fica guardada.
5. **Consequência:** pelo menos 3 desfechos, afetando favor, vila, guardas, boatos ou o que outros NPCs ouviram.
6. **Lembrança na próxima visita:** promessas vencem se forem ignoradas; cumpridas, dão mais confiança que qualquer conversa; traições se espalham pelos fofoqueiros.
7. **Sempre uma saída:** e o jeito de sair também é lembrado.

**Verbos mínimos do jogador:** perguntar, duvidar, consolar, dar, prometer, barganhar, declarar quem é, confidenciar ou se gabar, provocar, guardar ou trair um segredo.

**Arcos-modelo escritos pelos subagentes:** o fazendeiro e o imposto, o pescador e o kappa (rōnin raptaram o sobrinho), o guarda interrogando o rōnin (a identidade declarada é cobrada num crime futuro) e a dona da casa de chá que troca boatos ao vivo por saquê.

## 5. Pacote planejado

**Sistema de diálogo**

1. Fatos fixos por NPC (família, preocupação, segredo, opinião) e registro do que já foi contado.
2. Quatro botões fixos: Falar, Gesto, Pressionar, Sair, com páginas.
3. Gestos: reverência, reverência profunda, dogeza, moedas, saquê, mão no cabo.
4. Saudação que lembra os feitos do jogador.
5. Perguntas do NPC com respostas guardadas e mentiras descobertas.
6. Boatos vivos (crimes, duelos, recompensas, clima, estação, festivais).
7. Reescrita das falas no tom da época, sem repetição, com forma de tratamento correta e sem expressões modernas.
8. Reputação por vila (honra e infâmia) salva no perfil.

**Motor:** marcas de memória com prazo, por jogador e por vila; respostas que somem depois de ditas; "Tell me more" que continua o assunto.

**Favores:** trazer item (peixe, lenha, frutas, arroz), comida cozida, caçar a raposa, expulsar o rōnin, achar o objeto perdido, entrega urgente a cavalo.

**Fora do pacote:** mineração (não há pedra nem minério no mapa aberto; só no Realm).
