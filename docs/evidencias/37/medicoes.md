# Ticket 37 · medições

Medida feita antes de fechar o **ouvido como**, com os textos que o `make eval` completo do ticket 36
salvou em 05/12 (17 clipes sintéticos, cinco motores, em `~/TimbroProvas/36/saidas/cru`, fora do
git). Nenhuma reunião real. Apple M5, 16 GB, macOS 27.2.1; é contagem sobre textos prontos, então a
carga da máquina não muda os números.

## Método

O teste opcional `TermAliasStudyTests` usa o próprio `TermAliases` do app:

```bash
TIMBRO_ALIAS_SAIDAS=~/TimbroProvas/36/saidas/cru TIMBRO_ALIAS_CORPUS=~/TimbroProvas/36 \
TIMBRO_ALIAS_TEXT=<texto sem os termos> TIMBRO_ALIAS_OUT=<md> \
swift test --package-path Packages/TimbroKit --filter TermAliasStudyTests
```

- **Grafias erradas:** nos três clipes de termos (termos-a, b e c, cada um com vozes diferentes), o
  que o motor escreveu entre as duas palavras vizinhas do termo, quando as duas saíram certas. É o
  que a pessoa copiaria para o **ouvido como**.
- **Sem circularidade:** os apelidos aprendidos em dois clipes são aplicados no terceiro (três
  voltas), e os aprendidos num são aplicados nos outros dois (três voltas). Nunca no clipe de onde
  saíram.
- **Trocas indevidas,** com os 69 apelidos de todos os motores juntos numa lista só (o pior caso):
  na documentação do projeto sem os termos (129 arquivos `.md`, 132 343 palavras, nenhuma ocorrência
  dos 15 termos), nas referências de todos os clipes (8107 palavras) e nos textos ouvidos (uma
  palavra de termo que entra sem ter sido dita).

## Hoje, com a lista (ticket 36)

| motor | termos certos | WER |
|---|---|---|
| Apple (arquivo e ao vivo) | 37/347 | 22,9 % |
| Parakeet v3 | 96/347 | 12,5 % |
| Parakeet Ultra | 94/347 | 11,7 % |
| Parakeet Ultra com termos | 166/347 | 10,6 % |

## Como cada motor erra

- **apple** (38 ocorrências sem vizinhas certas): Auralink ← Aink; Auralink ← avalente; Caracará ← Ká; Caracará ← cara (2×); Lumivox ← Lumvoks; Nimbário ← limário; Orbitrack ← Mitra; Orbitrack ← Orbitraque; Orbitrack ← Oritraque; Quixaba ← que Shava; Quixaba ← que chama; Rennan Queiroga ← Queiroga; Thaís Vasconcellos ← cara. Vasconcelos; Tupilar ← capilar; Ubiratã ← Má; Vexora ← professora (2×); Vexora ← vexra (2×)
- **apple-vivo** (38 ocorrências sem vizinhas certas): Auralink ← Aink; Auralink ← avalente; Caracará ← Ká; Caracará ← cara (2×); Lumivox ← Lumvoks; Nimbário ← limário; Orbitrack ← Mitra; Orbitrack ← Orbitraque; Orbitrack ← Oritraque; Quixaba ← que Shava; Quixaba ← que chama; Rennan Queiroga ← Queiroga; Thaís Vasconcellos ← cara. Vasconcelos; Tupilar ← capilar; Ubiratã ← Má; Vexora ← professora (2×); Vexora ← vexra (2×)
- **v3** (9 ocorrências sem vizinhas certas): Auralink ← Avalik; Auralink ← Valinpe; Caracará ← cara; Caracará ← cara a cara; Caracará ← kara cara; Ketlyn Abrantes ← Ketewina Brandis; Lumivox ← Univoques; Nimbário ← embargo; Nimbário ← invário; Nimbário ← ribaio; Orbitrack ← Ubitraque; Orbitrack ← arbitraque; Orbitrack ← obitraque; Orbitrack ← orbitraque; Prismaflux ← Prisma Flux; Quixaba ← Keshaba; Quixaba ← Kishaba (2×); Quixaba ← Quichaba; Quixaba ← Quishaba; Quixaba ← que chaba; Quixaba ← que chama; Rennan Queiroga ← Jinanqueiroga; Rennan Queiroga ← Rinarqueiroga; Rennan Queiroga ← Ringaqueiroga; Thaís Vasconcellos ← Thaís Vasconcelos; Thaís Vasconcellos ← cara. Patais Vasconcelos; Tupilar ← tutelar; Ubiratã ← Biatan; Ubiratã ← Birata; Ubiratã ← Miatá; Vexora ← vechora (2×); Vexora ← veixora; Vexora ← vestora; Wanderley Piantino ← VDLIPA Tio; Wanderley Piantino ← Vanderlei Piantino; Zéfiro ← Zefero; Zéfiro ← Zephilo; Zéfiro ← Zé Firo (2×)
- **ultra** (10 ocorrências sem vizinhas certas): Caracará ← cara; Caracará ← cara a cara (2×); Caracará ← caracá; Ketlyn Abrantes ← Catilina Branches; Lumivox ← Univox; Nimbário ← Libaio; Nimbário ← invário (2×); Orbitrack ← arbitraque (4×); Quixaba ← Kishaba (6×); Quixaba ← Kixaba; Rennan Queiroga ← Jinanqueiroga; Rennan Queiroga ← Ringakiroga; Rennan Queiroga ← rinar que roga; Thaís Vasconcellos ← taísva com celos; Tupilar ← tutilar; Ubiratã ← Vietar; Ubiratã ← biatã; Ubiratã ← mirata; Vexora ← Veshora; Vexora ← fechora; Vexora ← vechora (2×); Vexora ← vestora; Wanderley Piantino ← Vanderlei Pianchino; Wanderley Piantino ← Velho ativo; Zéfiro ← Zefero; Zéfiro ← Zé Filho; Zéfiro ← Zé Firo
- **ultra-termos** (10 ocorrências sem vizinhas certas): Caracará ← cara; Caracará ← cara a cara (2×); Ketlyn Abrantes ← Catilina Branches; Lumivox ← Univox; Nimbário ← Libaio; Nimbário ← invário (2×); Orbitrack ← arbitraque (4×); Quixaba ← Kishaba (6×); Quixaba ← Kixaba; Rennan Queiroga ← Jinanqueiroga; Rennan Queiroga ← Ringakiroga; Rennan Queiroga ← rinar que roga; Thaís Vasconcellos ← taísva com celos; Ubiratã ← Vietar; Ubiratã ← biatã; Ubiratã ← mirata; Vexora ← Veshora; Vexora ← fechora; Vexora ← vechora (2×); Vexora ← vestora; Wanderley Piantino ← Velho ativo; Zéfiro ← Zefero; Zéfiro ← Zé Filho

Os erros se repetem dentro de um motor (o Ultra escreve "Kishaba" seis vezes) e mudam de um motor
para outro. Vários são palavras comuns ("cara", "professora", "capilar", "embargo").

## Aprender numa voz, aplicar noutra

Antes da regra da palavra comum, com a troca de qualquer grafia:

| motor | treino → teste | termos | WER | sobra |
|---|---|---|---|---|
| Apple | 2 vozes → a 3ª | 5/73 → 8/73 | 48,9 → 48,2 % | 0 → 1 |
| Apple | 1 voz → as outras 2 | 10/146 → 14/146 | 48,9 → 48,5 % | 0 → 1 |
| Parakeet v3 | 2 vozes → a 3ª | 13/73 → 20/73 | 27,3 → 25,6 % | 0 → 2 |
| Parakeet v3 | 1 voz → as outras 2 | 26/146 → 33/146 | 27,3 → 26,5 % | 0 → 2 |
| Parakeet Ultra | 2 vozes → a 3ª | 11/73 → 28/73 | 23,5 → 18,4 % | 0 → 0 |
| Parakeet Ultra | 1 voz → as outras 2 | 22/146 → 52/146 | 23,5 → 19,3 % | 0 → 2 |
| Ultra com termos | 2 vozes → a 3ª | 18/73 → 35/73 | 21,6 → 16,5 % | 0 → 0 |
| Ultra com termos | 1 voz → as outras 2 | 36/146 → 66/146 | 21,6 → 17,4 % | 0 → 2 |

Com a regra (a que ficou):

| motor | treino → teste | termos | WER | sobra |
|---|---|---|---|---|
| Apple | 2 vozes → a 3ª | 5/73 → 5/73 | 48,9 → 48,9 % | 0 → 0 |
| Apple | 1 voz → as outras 2 | 10/146 → 10/146 | 48,9 → 48,9 % | 0 → 0 |
| Parakeet v3 | 2 vozes → a 3ª | 13/73 → 18/73 | 27,3 → 26,1 % | 0 → 0 |
| Parakeet v3 | 1 voz → as outras 2 | 26/146 → 31/146 | 27,3 → 26,7 % | 0 → 0 |
| Parakeet Ultra | 2 vozes → a 3ª | 11/73 → 28/73 | 23,5 → 18,4 % | 0 → 0 |
| Parakeet Ultra | 1 voz → as outras 2 | 22/146 → 50/146 | 23,5 → 19,5 % | 0 → 0 |
| Ultra com termos | 2 vozes → a 3ª | 18/73 → 35/73 | 21,6 → 16,5 % | 0 → 0 |
| Ultra com termos | 1 voz → as outras 2 | 36/146 → 64/146 | 21,6 → 17,6 % | 0 → 0 |

## Trocas indevidas (pior caso, 69 apelidos)

| onde | sem a regra | com a regra |
|---|---|---|
| documentação sem os termos (132 343 palavras) | **1** ("cara" → "Caracará") | **0** |
| referências de todos os clipes (8107 palavras) | 0 | **0** |
| palavra de termo que entrou sem ter sido dita, nos textos ouvidos | 1 | **0** (em 299 trocas) |

A regra recusa sete das 69 grafias: Mitra, Má, capilar, cara, embargo, professora e tutelar.

## Decisão

- **O ouvido como fica sempre ligado**, sem interruptor: quem não escreve grafias não muda nada.
- **Regra a mais, por causa da medida:** uma grafia de uma palavra só que o corretor do Mac conhece
  em pt-BR, em minúsculas, não troca nada, e o campo avisa. Com ela, zero troca indevida nas três
  provas. O custo é pequeno no Ultra (50 em vez de 52 termos certos aprendendo numa voz) e total na
  Apple, cujos erros repetidos entre vozes eram justamente palavras comuns.
- **Ganho:** aprendendo em duas vozes e aplicando na terceira, o Ultra passa de 11/73 para 28/73
  termos certos (WER 23,5 % → 18,4 %) e o Ultra com a lista, de 18/73 para 35/73 (21,6 % → 16,5 %). O
  v3 ganha menos (13 → 18).

## Risco que fica

- Uma **expressão** de várias palavras troca sempre, mesmo que seja do dia a dia ("que chama",
  "cara a cara", "Zé Filho", "Or Link"). Nenhuma apareceu nos textos sem termos, mas "que chama" pode
  aparecer numa reunião ("o que chama atenção"). É a pessoa quem escreve a grafia, e a revisão mostra
  cada troca. Recusar expressões feitas de palavras comuns tiraria o próprio exemplo, "Or Link".
- Um sobrenome sozinho como grafia ("Queiroga") vira o nome inteiro sempre que for dito.
- O estudo aprende e aplica em vozes do `say`; a variedade de erros de vozes de verdade é maior.

## Os apelidos do pior caso

```text
Auralink (ouvido como Aink, Avalik, Valinpe, avalente)
Caracará (ouvido como Ká, cara, cara a cara, caracá, kara cara)
Ketlyn Abrantes (ouvido como Catilina Branches, Ketewina Brandis)
Lumivox (ouvido como Lumvoks, Univoques, Univox)
Nimbário (ouvido como Libaio, embargo, invário, limário, ribaio)
Orbitrack (ouvido como Mitra, Orbitraque, Oritraque, Ubitraque, arbitraque, obitraque)
Prismaflux (ouvido como Prisma Flux)
Quixaba (ouvido como Keshaba, Kishaba, Kixaba, Quichaba, Quishaba, que Shava, que chaba, que chama)
Rennan Queiroga (ouvido como Jinanqueiroga, Queiroga, Rinarqueiroga, Ringakiroga, Ringaqueiroga, rinar que roga)
Thaís Vasconcellos (ouvido como Thaís Vasconcelos, cara. Patais Vasconcelos, cara. Vasconcelos, taísva com celos)
Tupilar (ouvido como capilar, tutelar, tutilar)
Ubiratã (ouvido como Biatan, Birata, Miatá, Má, Vietar, biatã, mirata)
Vexora (ouvido como Veshora, fechora, professora, vechora, veixora, vestora, vexra)
Wanderley Piantino (ouvido como VDLIPA Tio, Vanderlei Pianchino, Vanderlei Piantino, Velho ativo)
Zéfiro (ouvido como Zefero, Zephilo, Zé Filho, Zé Firo)
```
