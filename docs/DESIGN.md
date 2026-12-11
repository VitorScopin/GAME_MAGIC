# Magia Sandbox: documento de design

## Visão
Um jogo de magia em 3D em que o jogador tem liberdade total. Não existe "jeito certo":
qualquer objeto pode ser empurrado, queimado, congelado ou arremessado, e as magias se
combinam como ingredientes. A diversão vem de experimentar e ver o mundo reagir.

## Três pilares
1. **Física em tudo.** Todo objeto solto é um corpo físico com material
   (madeira, pedra, metal, gelo). O material decide como ele reage à magia.
2. **Magia combinável.** Três elementos básicos (Fogo, Gelo, Vento). Misturar dois cria
   uma magia nova. Hoje são 9 magias; novos elementos multiplicam as combinações.
3. **Mundo aberto.** Mapa de 256 m com colinas, lago, florestas e ruínas, cercado por
   montanhas. Explorar revela lugares e objetos para brincar.

## Regras sistêmicas (o que reage a quê)
| Material | Fogo | Gelo | Vento |
|---|---|---|---|
| Madeira | Queima, espalha fogo e vira cinzas | Congela; se estiver queimando, apaga | Voa longe |
| Pedra | Nada | Congela | Pesada, mexe pouco |
| Metal | Esquenta e brilha | Congela | Muito pesado |
| Gelo | Derrete | Nada | Escorrega |
| Árvore | Queima e cai como tronco | Congela as folhas | Nada |

Água apaga fogo. Objetos congelados ficam parados no ar até descongelar (fogo descongela).

## Protótipo atual (v0.1)
- Mago em 1ª/3ª pessoa, corrida, pulo, natação simples.
- 9 magias, mana, telecinese (pegar, carregar e arremessar).
- Área de testes no centro: pirâmide de caixas, torre de pedra, dominós, barris,
  cabana de madeira, bolas e bloco de gelo.
- 7 ruínas, ~200 árvores e objetos espalhados.
- Tudo gerado por código, sem arquivos de arte, para iterar rápido.

## Personagem (v0.2)
- Mago com manto, barba, chapéu pontudo, capa e cajado. O orbe do cajado muda de cor
  conforme a mistura de elementos, então dá para ver a magia escolhida sem olhar a tela.
- Animações por código: respirar parado, andar, correr, pulo (subindo e caindo),
  aterrissagem pesada, golpe do cajado ao lançar, braço estendido na telecinese,
  capa e ponta do chapéu balançando.
- Controle: câmera orbital livre em 3ª pessoa (o mago vira para onde anda e para a mira
  quando lança), pulo duplo mágico, esquiva, pulo mais alto segurando espaço,
  "coyote time" e buffer de pulo para o controle ficar justo.

## Próximos passos sugeridos
1. Novos elementos: Terra (criar rochas/rampas), Raio (eletricidade conduzida pelo metal),
   Água (molhar, apagar, conduzir raio).
2. Combinações de 3 elementos.
3. Criaturas simples (que fogem, atacam ou podem ser levitadas).
4. Vida do jogador, quedas e dano por fogo.
5. Modelos 3D, sons e música.
6. Salvar o mundo, construir com objetos (colar peças com magia).
7. Exportar para Windows (executável .exe).
