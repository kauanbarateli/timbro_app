// Os seletores do Meet. É o ÚNICO arquivo que sabe como o DOM do Google Meet é por dentro: o adaptador
// (meet-adapter.ts) só lê o que está aqui.
//
// PROVISÓRIO. Estes seletores são palpites defensivos, escritos na Prova B (B1) contra um Meet simulado
// (test/meet-dom.ts). O Meet ofusca as classes, então só uma call de verdade diz o que é estável. Quando as
// amostras de DOM dos cenários B2 a B9 chegarem, a sessão da prova ajusta ESTE arquivo (e as fixtures de teste
// que o espelham) e mais nada. Enquanto isso, quando um seletor falha o adaptador segue com os outros sinais, e
// o popup mostra "Sem sinal de nomes" (especificação, 8.6).

export const SELECTORS = {
  /** Bloco de um participante na grade ou no destaque. A ordem é a de preferência. */
  tile: ["[data-participant-id]", "[data-requested-participant-id]", "[data-initial-participant-id]"],
  /** Atributos do bloco que identificam o participante (usados só para distinguir blocos). */
  tileIdAttributes: ["data-participant-id", "data-requested-participant-id", "data-initial-participant-id"],
  /** Elemento dentro do bloco que traz o nome, por atributo ou por texto. */
  tileName: ["[data-self-name]", "[data-participant-name]"],
  /** Região das legendas. O rótulo muda com o idioma, então casa por trechos. */
  captionRegion: [
    '[role="region"][aria-label*="egenda" i]',
    '[role="region"][aria-label*="aption" i]',
    '[role="region"][aria-label*="ubtítulo" i]',
    '[jsname="dsyhDe"]',
  ],
  /** Lista de pessoas do painel lateral. */
  peopleList: ['[role="list"][aria-label*="articipa" i]', '[role="list"][aria-label*="eople" i]', '[role="list"][aria-label*="essoas" i]'],
  peopleItem: '[role="listitem"]',
  /** Atributos cuja mudança pode mudar o que o adaptador lê (indicador de fala, nome, identificador do bloco). */
  mutationAttributes: ["class", "aria-label", "data-participant-id"],
  /** Como o Meet chama a própria pessoa, para não tratar o rótulo como nome. */
  selfLabels: ["você", "you", "tú", "vous"],
  /** Anotações que o Meet acrescenta ao nome: "(Você)", "(apresentando)", "(anfitrião)". */
  nameSuffix: /\s*\((você|you|tú|vous|apresentando|presenting|anfitri[ãa]o|host)\)\s*$/iu,
} as const;

export const TILE_SELECTOR = SELECTORS.tile.join(",");
