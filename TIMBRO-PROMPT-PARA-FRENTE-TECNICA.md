# Prompt para a frente técnica do Timbro

Você é responsável por transformar o planejamento do Timbro em uma especificação técnica e em um backlog que outra frente consiga executar. Comece pelo diagnóstico e pelas decisões que precisam ser fechadas para a primeira prova técnica. O resultado desta etapa é um plano verificável, com entregas, dependências e critérios de aceite.

## 1. Fontes e decisões já tomadas

Leia integralmente o [planejamento de execução](TIMBRO-PLANEJAMENTO-DE-EXECUCAO.md), a [documentação visual e o catálogo de quadros](Timbro%20-%20Documenta%C3%A7%C3%A3o%20visual/DOCUMENTACAO.md) e a [pesquisa de referências](pesquisa-app-transcricao-reunioes-mac.md). Na máquina original, ficam em `/Users/kauanbarateli/Desktop/Aplicativos/Timbro/`. Se estiver em outro ambiente, use os arquivos anexados à frente. Consulte as 11 pranchas exportadas e, quando houver acesso, os links dos quadros originais.

- O Timbro é um app para macOS com ícone flutuante, captura de microfone e áudio remoto e exportação local em Markdown.
- A primeira integração é **Meet no Firefox**. Chrome e Chromium vêm em seguida. A extensão observa sinais da aba vinculada para ajudar a sugerir nomes. O app mantém gravação, transcrição e revisão de falantes.
- O piloto precisa funcionar no Meet e demonstrar gravação e revisão manual no WhatsApp. Identificação incerta usa rótulos provisórios como **Participante 1**.
- **Local** é o modo padrão. **Harness** e **API** entram como integrações configuráveis. Preserve a identidade monocromática, os cinco estilos de ícone, as quatro abas de configuração e os estados do protótipo.
- SwiftUI/AppKit, ScreenCaptureKit ou Core Audio taps, Native Messaging e os motores locais são propostas técnicas do plano. Trate a viabilidade no Mac e nos navegadores como algo a demonstrar.

## 2. Skills a utilizar

Biblioteca em `/Users/kauanbarateli/Documents/Projeto | Cérebro/Skills/`. Invoque as skills registradas pelo nome. Para skills disponíveis só na biblioteca, leia o `SKILL.md` no caminho indicado.

| Ordem | Skill e caminho relativo à biblioteca | Aplicação |
|---|---|---|
| 1 | `produto-e-planejamento/grill-with-docs/SKILL.md` | Questionar decisões com impacto em produto ou arquitetura. A skill chama `grilling` e `domain-modeling`. Se o ambiente não resolver esses atalhos, leia `produto-e-planejamento/grilling/SKILL.md` e `arquitetura-e-dados/domain-modeling/SKILL.md` diretamente. `grill-me` é opção para uma entrevista pontual quando basta registrar a resposta no chat. |
| 2 | `arquitetura-e-dados/codebase-design/SKILL.md` | Delimitar interfaces entre captura, sessão, transcrição, sinais do Meet, revisão e exportação. Descrever responsabilidades, estados, falhas e pontos que o teste consegue observar. |
| 3 | `produto-e-planejamento/to-spec/SKILL.md` | Consolidar os requisitos e decisões fechadas em uma especificação local com histórias de uso, contratos, escopo e validação. |
| 4 | `produto-e-planejamento/to-tickets/SKILL.md` | Propor entregas verticais, demonstráveis e com dependências explícitas. Apresentar a prévia e manter o backlog local nesta etapa. |
| 5 | `qualidade-e-depuracao/tdd/SKILL.md` e `mobile/write-swift/SKILL.md` | Usar TDD para planejar os testes de comportamento da sessão e das integrações. Usar `write-swift` quando a prova técnica ou a implementação nativa começar, com a versão do toolchain verificada. |
| 6 | `impeccable`, `design-taste-frontend`, `emil-design-eng` e `animation-performance` | Consultar as pastas `design-e-frontend` e `animacao-e-interacao`. Usar como critérios de hierarquia, acabamento, foco, transições e custo da reação à amplitude. Adaptar diretrizes web aos componentes nativos. Quando for implementar quadros do Figma em SwiftUI, consultar `figma:figma-swiftui` e carregar `figma:figma-design-to-code` antes de qualquer chamada a `get_design_context`. |

## 3. Como conduzir a investigação

1. Verifique se já existe repositório, projeto Xcode ou especificação em andamento. Cruze código, documentação visual e plano antes de perguntar sobre algo que já esteja registrado. Identifique o Mac e as versões de macOS, Xcode e navegadores disponíveis para teste. Baseie fatos técnicos na documentação primária da Apple, Mozilla, Chrome e Google Meet referenciada no plano.
2. Especifique a **prova de captura**. Em um Meet no Firefox, gravar microfone e áudio remoto em faixas distintas, com início, pausa e retomada alinhados. Testar uma segunda aba tocando áudio, chamada minimizada e troca de dispositivo. Registrar o que é isolado por app ou por aba em cada opção. Definir o comportamento do piloto se o isolamento por aba não estiver disponível.
3. Especifique a **prova de identificação**. Vincular a aba do Meet por ação da pessoa. Medir quais sinais visuais do orador e das legendas estão acessíveis, enviar apenas nome exibido, origem e tempo aproximado ao Mac e verificar o alinhamento com a faixa remota. Cobrir recarga, desconexão, pausa, outra aba, nomes iguais, tela compartilhada e duas pessoas falando. Propor como medir precisão e cobertura separadamente. Manter a revisão manual como caminho funcional quando o sinal for insuficiente.
4. Documente o ciclo da sessão, o contrato versionado da ponte, a revisão de nomes e o formato do Markdown. Especifique recuperação após interrupção, exportação em pasta indisponível, salvamento inicial com rótulos provisórios e revisão do arquivo. Indique o que fica no Mac e o que pode ser enviado a um provedor quando a pessoa escolhe API ou Harness. Inclua tratamento de credenciais, permissões e áudio temporário.
5. Mapeie cada fluxo aos quadros disponíveis. Identifique os estados novos para **Vincular esta aba**, conexão com o app e revisão de falantes. Defina como validar foco, teclado, VoiceOver, Reduzir Movimento e amplitude real nos ícones Orbe e Timbro.
6. Conduza as lacunas com `grill-with-docs`. Escreva as perguntas numeradas **no próprio chat**, com uma recomendação por pergunta. Comece pelas decisões que mudam o piloto, como comportamento sem isolamento de aba, versão mínima do macOS, retenção do áudio e o que conta como identificação confiável. Confirme o contrato do Harness na fase correspondente. Registre os termos ambíguos em glossário quando necessário e escreva ADRs para decisões relevantes com alternativas reais.

## 4. Entregáveis da frente

- **Diagnóstico inicial.** Fontes lidas, estado do repositório, decisões já tomadas, hipóteses que exigem teste e perguntas em aberto.
- **Especificação técnica.** Requisitos observáveis, interfaces, estados, formatos, relação com os quadros e critérios de aceite. Defina os testes pelo comportamento visível e pelos contratos entre app e extensão.
- **Roteiro de provas.** Para captura e identificação, indique ambiente, dados de teste, passos, métricas, resultado mínimo e decisão após cada resultado. Marque o que depende de uma call real ou de acesso ao Mac.
- **Backlog e cronograma.** Para cada entrega, informe o que será demonstrável, dependências, estimativa, papel responsável e evidência de conclusão. Comece pelo fluxo local que produz um Markdown. Em seguida, inclua diarização e revisão, extensão Firefox, Chrome e Chromium, acabamento visual, integrações e distribuição. Mostre o caminho crítico e o que pode ser feito em paralelo. Use as estimativas do plano como ponto de partida e indique o que pode mudá-las.
- **Handoff de execução.** Inclua o recorte do piloto, versões e referências para reproduzir os testes, condições para iniciar a implementação e riscos ainda sem confirmação.

Na primeira resposta, apresente o diagnóstico que já conseguiu verificar, proponha as duas provas técnicas e traga apenas as perguntas que precisam de decisão agora. Prossiga com as seções independentes enquanto aguarda as respostas. A etapa atual termina com a especificação, o roteiro, o backlog e o cronograma em arquivos locais. Implementação, publicação de tickets e distribuição ficam para solicitação própria.
