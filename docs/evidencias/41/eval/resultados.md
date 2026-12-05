# Avaliação de transcrição · completo

Gerado por `make eval` em 2026-12-05. Apple M5, 16 GB, macOS Version 27.2.1 (Build 26B131). 1 repetição(ões) por clipe, os motores intercalados no mesmo processo; o tempo é a mediana. Corpus sintético (`Eval/`): nenhum áudio nem texto de reunião real.

WER com a normalização da avaliação (números por extenso iguais aos em dígitos, sem preenchimentos). **Termos**: palavras da lista escritas certo, com acento. **Sobra**: palavras da lista que entraram sem ter sido ditas. **Faixa** e **voz**: falas da verdade atribuídas, no documento montado pelo app, a Você ou participante certos e à pessoa certa.

## Por motor, todos os clipes

| preparo | motor | WER | WER microfone | WER reunião | termos | sobra | faixa | voz | tempo somado | RTF |
|---|---|---|---|---|---|---|---|---|---|---|
| cru | Apple (arquivo) | 22,9 % | 16,3 % | 24,9 % | 37/347 | 0 | 575/603 | 531/603 | 50,3 s | 0,0073 |
| cru | Parakeet Ultra | 11,7 % | 18,7 % | 9,6 % | 94/347 | 0 | 590/603 | 541/603 | 24,7 s | 0,0036 |
| filtro | Apple (arquivo) | 21,8 % | 15,6 % | 23,7 % | 37/347 | 0 | 578/603 | 531/603 | 52,3 s | 0,0076 |
| filtro | Parakeet Ultra | 11,6 % | 18,8 % | 9,4 % | 90/347 | 0 | 591/603 | 541/603 | 25,1 s | 0,0037 |
| corte | Apple (arquivo) | 21,3 % | 15,1 % | 23,2 % | 37/347 | 0 | 474/603 | 436/603 | 35,9 s | 0,0052 |
| corte | Parakeet Ultra | 10,8 % | 17,7 % | 8,7 % | 100/347 | 0 | 598/603 | 548/603 | 19,6 s | 0,0029 |
| regra-especificacao | Apple (arquivo) | 23,5 % | 19,0 % | 24,9 % | 32/347 | 0 | 574/603 | 530/603 | 49,1 s | 0,0072 |
| regra-especificacao | Parakeet Ultra | 10,9 % | 15,5 % | 9,6 % | 88/347 | 0 | 591/603 | 541/603 | 24,5 s | 0,0036 |
| regra | Apple (arquivo) | 21,4 % | 9,8 % | 24,9 % | 35/347 | 0 | 575/603 | 531/603 | 50,0 s | 0,0073 |
| regra | Parakeet Ultra | 9,6 % | 9,7 % | 9,6 % | 90/347 | 0 | 590/603 | 541/603 | 24,6 s | 0,0036 |
| eco | Apple (arquivo) | 20,7 % | 6,9 % | 24,9 % | 36/347 | 0 | 574/603 | 531/603 | 148,4 s | 0,0217 |
| eco | Parakeet Ultra | 8,9 % | 6,9 % | 9,6 % | 89/347 | 0 | 591/603 | 541/603 | 119,2 s | 0,0174 |
| eco+regra | Apple (arquivo) | 21,2 % | 9,1 % | 24,9 % | 35/347 | 0 | 574/603 | 531/603 | 148,2 s | 0,0217 |
| eco+regra | Parakeet Ultra | 9,5 % | 9,4 % | 9,6 % | 88/347 | 0 | 591/603 | 541/603 | 120,1 s | 0,0176 |

## WER por conjunto

| conjunto | preparo | Apple (arquivo) | Parakeet Ultra |
|---|---|---|---|
| limpo | cru | 13,7 % | 0,6 % |
| limpo | filtro | 11,9 % | 0,6 % |
| limpo | corte | 10,0 % | 1,2 % |
| limpo | regra-especificacao | 13,7 % | 0,6 % |
| limpo | regra | 13,7 % | 0,6 % |
| limpo | eco | 13,7 % | 0,6 % |
| limpo | eco+regra | 13,7 % | 0,6 % |
| termos | cru | 48,9 % | 23,5 % |
| termos | filtro | 45,2 % | 24,0 % |
| termos | corte | 42,8 % | 21,4 % |
| termos | regra-especificacao | 48,9 % | 23,5 % |
| termos | regra | 48,9 % | 23,5 % |
| termos | eco | 47,5 % | 23,5 % |
| termos | eco+regra | 47,5 % | 23,5 % |
| numeros | cru | 10,1 % | 0,6 % |
| numeros | filtro | 11,3 % | 1,3 % |
| numeros | corte | 7,5 % | 1,3 % |
| numeros | regra-especificacao | 10,1 % | 0,6 % |
| numeros | regra | 10,1 % | 0,6 % |
| numeros | eco | 10,1 % | 0,6 % |
| numeros | eco+regra | 10,1 % | 0,6 % |
| misto | cru | 58,7 % | 17,3 % |
| misto | filtro | 58,0 % | 17,3 % |
| misto | corte | 51,3 % | 18,7 % |
| misto | regra-especificacao | 58,7 % | 17,3 % |
| misto | regra | 58,7 % | 17,3 % |
| misto | eco | 58,0 % | 17,3 % |
| misto | eco+regra | 58,0 % | 17,3 % |
| degradado | cru | 22,2 % | 5,5 % |
| degradado | filtro | 25,2 % | 6,1 % |
| degradado | corte | 22,8 % | 6,1 % |
| degradado | regra-especificacao | 22,2 % | 5,5 % |
| degradado | regra | 22,2 % | 5,5 % |
| degradado | eco | 23,7 % | 6,7 % |
| degradado | eco+regra | 23,7 % | 6,7 % |
| sem-fones | cru | 68,4 % | 73,3 % |
| sem-fones | filtro | 62,9 % | 73,6 % |
| sem-fones | corte | 65,0 % | 73,6 % |
| sem-fones | regra-especificacao | 37,7 % | 9,7 % |
| sem-fones | regra | 18,2 % | 5,5 % |
| sem-fones | eco | 13,7 % | 0,6 % |
| sem-fones | eco+regra | 13,7 % | 0,6 % |
| silencio | cru | 13,4 % | 4,8 % |
| silencio | filtro | 12,0 % | 5,1 % |
| silencio | corte | 14,0 % | 4,2 % |
| silencio | regra-especificacao | 13,4 % | 4,8 % |
| silencio | regra | 13,4 % | 4,8 % |
| silencio | eco | 13,4 % | 4,8 % |
| silencio | eco+regra | 13,4 % | 4,8 % |
| longa | cru | 17,9 % | 8,6 % |
| longa | filtro | 17,2 % | 8,5 % |
| longa | corte | 16,5 % | 7,3 % |
| longa | regra-especificacao | 17,9 % | 8,6 % |
| longa | regra | 17,9 % | 8,6 % |
| longa | eco | 17,9 % | 8,7 % |
| longa | eco+regra | 17,9 % | 8,7 % |
| reaproveitado | cru | 26,9 % | 12,0 % |
| reaproveitado | filtro | 25,3 % | 11,5 % |
| reaproveitado | corte | 26,4 % | 11,5 % |
| reaproveitado | regra-especificacao | 42,3 % | 26,9 % |
| reaproveitado | regra | 31,5 % | 17,5 % |
| reaproveitado | eco | 27,7 % | 12,9 % |
| reaproveitado | eco+regra | 32,0 % | 17,7 % |

## Por clipe

| conjunto | clipe | s | preparo | motor | WER | microfone | reunião | termos | sobra | faixa | voz | tempo | WER nas repetições | carga |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| limpo | limpo | 144 | cru | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 2,2 s | — | 3,1 |
| limpo | limpo | 144 | cru | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 1,0 s | — | 3,1 |
| limpo | limpo | 144 | filtro | Apple (arquivo) | 11,9 % | 3,5 % | 14,8 % | — | 0 | 26/29 | 26/29 | 2,2 s | — | 3,1 |
| limpo | limpo | 144 | filtro | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 1,0 s | — | 3,1 |
| limpo | limpo | 144 | corte | Apple (arquivo) | 10,0 % | 2,3 % | 12,8 % | — | 0 | 24/29 | 22/29 | 1,6 s | — | 3,4 |
| limpo | limpo | 144 | corte | Parakeet Ultra | 1,2 % | 1,2 % | 1,2 % | — | 0 | 29/29 | 27/29 | 0,9 s | — | 3,4 |
| limpo | limpo | 144 | regra-especificacao | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 2,1 s | — | 3,4 |
| limpo | limpo | 144 | regra-especificacao | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 1,0 s | — | 3,8 |
| limpo | limpo | 144 | regra | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 2,1 s | — | 3,8 |
| limpo | limpo | 144 | regra | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 1,0 s | — | 3,7 |
| limpo | limpo | 144 | eco | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 6,1 s | — | 3,8 |
| limpo | limpo | 144 | eco | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 5,0 s | — | 3,8 |
| limpo | limpo | 144 | eco+regra | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 6,2 s | — | 3,7 |
| limpo | limpo | 144 | eco+regra | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 5,0 s | — | 3,6 |
| termos | termos-a | 71 | cru | Apple (arquivo) | 35,9 % | 20,0 % | 42,7 % | 3/28 | 0 | 14/14 | 14/14 | 1,1 s | — | 3,6 |
| termos | termos-a | 71 | cru | Parakeet Ultra | 18,6 % | 8,0 % | 23,1 % | 7/28 | 0 | 14/14 | 14/14 | 0,6 s | — | 3,6 |
| termos | termos-a | 71 | filtro | Apple (arquivo) | 36,5 % | 20,0 % | 43,6 % | 2/28 | 0 | 14/14 | 14/14 | 1,2 s | — | 3,5 |
| termos | termos-a | 71 | filtro | Parakeet Ultra | 17,4 % | 8,0 % | 21,4 % | 8/28 | 0 | 14/14 | 14/14 | 0,6 s | — | 3,5 |
| termos | termos-a | 71 | corte | Apple (arquivo) | 32,9 % | 14,0 % | 41,0 % | 3/28 | 0 | 10/14 | 10/14 | 0,9 s | — | 3,5 |
| termos | termos-a | 71 | corte | Parakeet Ultra | 18,0 % | 10,0 % | 21,4 % | 9/28 | 0 | 14/14 | 14/14 | 0,6 s | — | 3,5 |
| termos | termos-a | 71 | regra-especificacao | Apple (arquivo) | 35,9 % | 20,0 % | 42,7 % | 3/28 | 0 | 14/14 | 14/14 | 1,2 s | — | 3,5 |
| termos | termos-a | 71 | regra-especificacao | Parakeet Ultra | 18,6 % | 8,0 % | 23,1 % | 7/28 | 0 | 14/14 | 14/14 | 0,6 s | — | 3,5 |
| termos | termos-a | 71 | regra | Apple (arquivo) | 35,9 % | 20,0 % | 42,7 % | 3/28 | 0 | 14/14 | 14/14 | 1,2 s | — | 3,5 |
| termos | termos-a | 71 | regra | Parakeet Ultra | 18,6 % | 8,0 % | 23,1 % | 7/28 | 0 | 14/14 | 14/14 | 0,6 s | — | 3,5 |
| termos | termos-a | 71 | eco | Apple (arquivo) | 34,7 % | 16,0 % | 42,7 % | 4/28 | 0 | 14/14 | 14/14 | 3,2 s | — | 3,8 |
| termos | termos-a | 71 | eco | Parakeet Ultra | 18,6 % | 8,0 % | 23,1 % | 7/28 | 0 | 14/14 | 14/14 | 2,6 s | — | 3,8 |
| termos | termos-a | 71 | eco+regra | Apple (arquivo) | 34,7 % | 16,0 % | 42,7 % | 4/28 | 0 | 14/14 | 14/14 | 3,1 s | — | 3,6 |
| termos | termos-a | 71 | eco+regra | Parakeet Ultra | 18,6 % | 8,0 % | 23,1 % | 7/28 | 0 | 14/14 | 14/14 | 2,6 s | — | 3,6 |
| termos | termos-b | 60 | cru | Apple (arquivo) | 51,5 % | 42,1 % | 55,2 % | 2/22 | 0 | 13/14 | 9/14 | 1,0 s | — | 3,6 |
| termos | termos-b | 60 | cru | Parakeet Ultra | 25,4 % | 31,6 % | 22,9 % | 2/22 | 0 | 14/14 | 10/14 | 0,6 s | — | 3,6 |
| termos | termos-b | 60 | filtro | Apple (arquivo) | 42,5 % | 31,6 % | 46,9 % | 3/22 | 0 | 13/14 | 9/14 | 1,0 s | — | 3,6 |
| termos | termos-b | 60 | filtro | Parakeet Ultra | 25,4 % | 26,3 % | 25,0 % | 1/22 | 0 | 14/14 | 10/14 | 0,6 s | — | 3,5 |
| termos | termos-b | 60 | corte | Apple (arquivo) | 39,6 % | 23,7 % | 45,8 % | 3/22 | 0 | 12/14 | 8/14 | 0,7 s | — | 3,5 |
| termos | termos-b | 60 | corte | Parakeet Ultra | 22,4 % | 18,4 % | 24,0 % | 4/22 | 0 | 14/14 | 10/14 | 0,6 s | — | 3,5 |
| termos | termos-b | 60 | regra-especificacao | Apple (arquivo) | 51,5 % | 42,1 % | 55,2 % | 2/22 | 0 | 13/14 | 9/14 | 0,9 s | — | 3,5 |
| termos | termos-b | 60 | regra-especificacao | Parakeet Ultra | 25,4 % | 31,6 % | 22,9 % | 2/22 | 0 | 14/14 | 10/14 | 0,6 s | — | 3,5 |
| termos | termos-b | 60 | regra | Apple (arquivo) | 51,5 % | 42,1 % | 55,2 % | 2/22 | 0 | 13/14 | 9/14 | 1,0 s | — | 3,4 |
| termos | termos-b | 60 | regra | Parakeet Ultra | 25,4 % | 31,6 % | 22,9 % | 2/22 | 0 | 14/14 | 10/14 | 0,6 s | — | 3,4 |
| termos | termos-b | 60 | eco | Apple (arquivo) | 51,5 % | 42,1 % | 55,2 % | 2/22 | 0 | 13/14 | 9/14 | 2,6 s | — | 3,4 |
| termos | termos-b | 60 | eco | Parakeet Ultra | 24,6 % | 28,9 % | 22,9 % | 2/22 | 0 | 14/14 | 10/14 | 2,2 s | — | 3,4 |
| termos | termos-b | 60 | eco+regra | Apple (arquivo) | 51,5 % | 42,1 % | 55,2 % | 2/22 | 0 | 13/14 | 9/14 | 2,6 s | — | 3,3 |
| termos | termos-b | 60 | eco+regra | Parakeet Ultra | 24,6 % | 28,9 % | 22,9 % | 2/22 | 0 | 14/14 | 10/14 | 2,2 s | — | 3,3 |
| termos | termos-c | 55 | cru | Apple (arquivo) | 63,7 % | 43,2 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 0,9 s | — | 3,3 |
| termos | termos-c | 55 | cru | Parakeet Ultra | 28,2 % | 40,9 % | 21,2 % | 2/23 | 0 | 13/13 | 9/13 | 0,6 s | — | 3,3 |
| termos | termos-c | 55 | filtro | Apple (arquivo) | 59,7 % | 31,8 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 0,9 s | — | 3,3 |
| termos | termos-c | 55 | filtro | Parakeet Ultra | 31,5 % | 50,0 % | 21,2 % | 1/23 | 0 | 13/13 | 9/13 | 0,6 s | — | 3,3 |
| termos | termos-c | 55 | corte | Apple (arquivo) | 59,7 % | 29,5 % | 76,2 % | 0/23 | 0 | 8/13 | 7/13 | 0,7 s | — | 3,3 |
| termos | termos-c | 55 | corte | Parakeet Ultra | 25,0 % | 27,3 % | 23,8 % | 1/23 | 0 | 13/13 | 9/13 | 0,5 s | — | 3,3 |
| termos | termos-c | 55 | regra-especificacao | Apple (arquivo) | 63,7 % | 43,2 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 0,9 s | — | 3,2 |
| termos | termos-c | 55 | regra-especificacao | Parakeet Ultra | 28,2 % | 40,9 % | 21,2 % | 2/23 | 0 | 13/13 | 9/13 | 0,6 s | — | 3,3 |
| termos | termos-c | 55 | regra | Apple (arquivo) | 63,7 % | 43,2 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 0,9 s | — | 3,2 |
| termos | termos-c | 55 | regra | Parakeet Ultra | 28,2 % | 40,9 % | 21,2 % | 2/23 | 0 | 13/13 | 9/13 | 0,6 s | — | 3,2 |
| termos | termos-c | 55 | eco | Apple (arquivo) | 60,5 % | 34,1 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 2,4 s | — | 3,2 |
| termos | termos-c | 55 | eco | Parakeet Ultra | 29,0 % | 43,2 % | 21,2 % | 1/23 | 0 | 13/13 | 9/13 | 2,1 s | — | 3,2 |
| termos | termos-c | 55 | eco+regra | Apple (arquivo) | 60,5 % | 34,1 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 2,5 s | — | 3,2 |
| termos | termos-c | 55 | eco+regra | Parakeet Ultra | 29,0 % | 43,2 % | 21,2 % | 1/23 | 0 | 13/13 | 9/13 | 2,1 s | — | 3,2 |
| numeros | numeros | 86 | cru | Apple (arquivo) | 10,1 % | 2,0 % | 13,6 % | — | 0 | 16/16 | 16/16 | 1,3 s | — | 3,1 |
| numeros | numeros | 86 | cru | Parakeet Ultra | 0,6 % | 0,0 % | 0,9 % | — | 0 | 15/16 | 15/16 | 0,7 s | — | 3,1 |
| numeros | numeros | 86 | filtro | Apple (arquivo) | 11,3 % | 2,0 % | 15,5 % | — | 0 | 16/16 | 16/16 | 1,3 s | — | 3,1 |
| numeros | numeros | 86 | filtro | Parakeet Ultra | 1,3 % | 0,0 % | 1,8 % | — | 0 | 15/16 | 15/16 | 0,7 s | — | 3,1 |
| numeros | numeros | 86 | corte | Apple (arquivo) | 7,5 % | 2,0 % | 10,0 % | — | 0 | 12/16 | 12/16 | 1,0 s | — | 3,1 |
| numeros | numeros | 86 | corte | Parakeet Ultra | 1,3 % | 0,0 % | 1,8 % | — | 0 | 16/16 | 16/16 | 0,7 s | — | 3,1 |
| numeros | numeros | 86 | regra-especificacao | Apple (arquivo) | 10,1 % | 2,0 % | 13,6 % | — | 0 | 16/16 | 16/16 | 1,3 s | — | 3,1 |
| numeros | numeros | 86 | regra-especificacao | Parakeet Ultra | 0,6 % | 0,0 % | 0,9 % | — | 0 | 15/16 | 15/16 | 0,7 s | — | 3,1 |
| numeros | numeros | 86 | regra | Apple (arquivo) | 10,1 % | 2,0 % | 13,6 % | — | 0 | 16/16 | 16/16 | 1,3 s | — | 3,1 |
| numeros | numeros | 86 | regra | Parakeet Ultra | 0,6 % | 0,0 % | 0,9 % | — | 0 | 15/16 | 15/16 | 0,7 s | — | 3,1 |
| numeros | numeros | 86 | eco | Apple (arquivo) | 10,1 % | 2,0 % | 13,6 % | — | 0 | 16/16 | 16/16 | 3,7 s | — | 3,2 |
| numeros | numeros | 86 | eco | Parakeet Ultra | 0,6 % | 0,0 % | 0,9 % | — | 0 | 15/16 | 15/16 | 3,1 s | — | 3,2 |
| numeros | numeros | 86 | eco+regra | Apple (arquivo) | 10,1 % | 2,0 % | 13,6 % | — | 0 | 16/16 | 16/16 | 3,7 s | — | 3,1 |
| numeros | numeros | 86 | eco+regra | Parakeet Ultra | 0,6 % | 0,0 % | 0,9 % | — | 0 | 15/16 | 15/16 | 3,1 s | — | 3,1 |
| misto | misto | 64 | cru | Apple (arquivo) | 58,7 % | 20,0 % | 78,0 % | — | 0 | 11/14 | 11/14 | 1,0 s | — | 3,1 |
| misto | misto | 64 | cru | Parakeet Ultra | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 0,8 s | — | 3,1 |
| misto | misto | 64 | filtro | Apple (arquivo) | 58,0 % | 22,0 % | 76,0 % | — | 0 | 12/14 | 11/14 | 1,1 s | — | 3,4 |
| misto | misto | 64 | filtro | Parakeet Ultra | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 0,7 s | — | 3,4 |
| misto | misto | 64 | corte | Apple (arquivo) | 51,3 % | 20,0 % | 67,0 % | — | 0 | 10/14 | 10/14 | 0,8 s | — | 3,4 |
| misto | misto | 64 | corte | Parakeet Ultra | 18,7 % | 8,0 % | 24,0 % | — | 0 | 14/14 | 13/14 | 0,6 s | — | 3,4 |
| misto | misto | 64 | regra-especificacao | Apple (arquivo) | 58,7 % | 20,0 % | 78,0 % | — | 0 | 11/14 | 11/14 | 1,0 s | — | 3,3 |
| misto | misto | 64 | regra-especificacao | Parakeet Ultra | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 0,8 s | — | 3,4 |
| misto | misto | 64 | regra | Apple (arquivo) | 58,7 % | 20,0 % | 78,0 % | — | 0 | 11/14 | 11/14 | 1,0 s | — | 3,3 |
| misto | misto | 64 | regra | Parakeet Ultra | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 0,8 s | — | 3,3 |
| misto | misto | 64 | eco | Apple (arquivo) | 58,0 % | 18,0 % | 78,0 % | — | 0 | 11/14 | 11/14 | 2,8 s | — | 3,2 |
| misto | misto | 64 | eco | Parakeet Ultra | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 2,5 s | — | 3,2 |
| misto | misto | 64 | eco+regra | Apple (arquivo) | 58,0 % | 18,0 % | 78,0 % | — | 0 | 11/14 | 11/14 | 2,8 s | — | 3,2 |
| misto | misto | 64 | eco+regra | Parakeet Ultra | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 2,5 s | — | 3,2 |
| degradado | degradado | 144 | cru | Apple (arquivo) | 22,2 % | 5,8 % | 28,0 % | — | 0 | 27/29 | 27/29 | 2,2 s | — | 3,2 |
| degradado | degradado | 144 | cru | Parakeet Ultra | 5,5 % | 1,2 % | 7,0 % | — | 0 | 28/29 | 26/29 | 4,1 s | — | 3,2 |
| degradado | degradado | 144 | filtro | Apple (arquivo) | 25,2 % | 7,0 % | 31,7 % | — | 0 | 27/29 | 27/29 | 2,1 s | — | 3,1 |
| degradado | degradado | 144 | filtro | Parakeet Ultra | 6,1 % | 1,2 % | 7,8 % | — | 0 | 28/29 | 26/29 | 4,2 s | — | 3,2 |
| degradado | degradado | 144 | corte | Apple (arquivo) | 22,8 % | 3,5 % | 29,6 % | — | 0 | 21/29 | 20/29 | 1,6 s | — | 3,0 |
| degradado | degradado | 144 | corte | Parakeet Ultra | 6,1 % | 1,2 % | 7,8 % | — | 0 | 29/29 | 27/29 | 1,2 s | — | 3,0 |
| degradado | degradado | 144 | regra-especificacao | Apple (arquivo) | 22,2 % | 5,8 % | 28,0 % | — | 0 | 27/29 | 27/29 | 2,1 s | — | 3,4 |
| degradado | degradado | 144 | regra-especificacao | Parakeet Ultra | 5,5 % | 1,2 % | 7,0 % | — | 0 | 28/29 | 26/29 | 4,1 s | — | 3,4 |
| degradado | degradado | 144 | regra | Apple (arquivo) | 22,2 % | 5,8 % | 28,0 % | — | 0 | 27/29 | 27/29 | 2,1 s | — | 3,3 |
| degradado | degradado | 144 | regra | Parakeet Ultra | 5,5 % | 1,2 % | 7,0 % | — | 0 | 28/29 | 26/29 | 4,1 s | — | 3,3 |
| degradado | degradado | 144 | eco | Apple (arquivo) | 23,7 % | 11,6 % | 28,0 % | — | 0 | 26/29 | 26/29 | 6,2 s | — | 3,1 |
| degradado | degradado | 144 | eco | Parakeet Ultra | 6,7 % | 5,8 % | 7,0 % | — | 0 | 28/29 | 26/29 | 6,0 s | — | 3,2 |
| degradado | degradado | 144 | eco+regra | Apple (arquivo) | 23,7 % | 11,6 % | 28,0 % | — | 0 | 26/29 | 26/29 | 6,1 s | — | 3,1 |
| degradado | degradado | 144 | eco+regra | Parakeet Ultra | 6,7 % | 5,8 % | 7,0 % | — | 0 | 28/29 | 26/29 | 6,0 s | — | 3,1 |
| sem-fones | sem-fones | 144 | cru | Apple (arquivo) | 68,4 % | 212,8 % | 17,3 % | — | 0 | 27/29 | 26/29 | 2,3 s | — | 4,0 |
| sem-fones | sem-fones | 144 | cru | Parakeet Ultra | 73,3 % | 277,9 % | 0,8 % | — | 0 | 26/29 | 25/29 | 0,9 s | — | 4,0 |
| sem-fones | sem-fones | 144 | filtro | Apple (arquivo) | 62,9 % | 198,8 % | 14,8 % | — | 0 | 27/29 | 26/29 | 2,3 s | — | 4,1 |
| sem-fones | sem-fones | 144 | filtro | Parakeet Ultra | 73,6 % | 279,1 % | 0,8 % | — | 0 | 26/29 | 25/29 | 1,0 s | — | 4,1 |
| sem-fones | sem-fones | 144 | corte | Apple (arquivo) | 65,0 % | 212,8 % | 12,8 % | — | 0 | 29/29 | 27/29 | 2,3 s | — | 4,1 |
| sem-fones | sem-fones | 144 | corte | Parakeet Ultra | 73,6 % | 277,9 % | 1,2 % | — | 0 | 29/29 | 27/29 | 1,1 s | — | 4,1 |
| sem-fones | sem-fones | 144 | regra-especificacao | Apple (arquivo) | 37,7 % | 95,3 % | 17,3 % | — | 0 | 22/29 | 21/29 | 2,2 s | — | 4,0 |
| sem-fones | sem-fones | 144 | regra-especificacao | Parakeet Ultra | 9,7 % | 34,9 % | 0,8 % | — | 0 | 25/29 | 24/29 | 0,9 s | — | 4,1 |
| sem-fones | sem-fones | 144 | regra | Apple (arquivo) | 18,2 % | 20,9 % | 17,3 % | — | 0 | 27/29 | 26/29 | 2,3 s | — | 4,0 |
| sem-fones | sem-fones | 144 | regra | Parakeet Ultra | 5,5 % | 18,6 % | 0,8 % | — | 0 | 26/29 | 25/29 | 0,9 s | — | 4,0 |
| sem-fones | sem-fones | 144 | eco | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 6,2 s | — | 3,7 |
| sem-fones | sem-fones | 144 | eco | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 4,9 s | — | 3,7 |
| sem-fones | sem-fones | 144 | eco+regra | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 6,1 s | — | 3,8 |
| sem-fones | sem-fones | 144 | eco+regra | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 5,0 s | — | 3,7 |
| silencio | silencio | 249 | cru | Apple (arquivo) | 13,2 % | 5,6 % | 13,5 % | 1/19 | 0 | 43/43 | 43/43 | 3,6 s | — | 3,8 |
| silencio | silencio | 249 | cru | Parakeet Ultra | 5,5 % | 5,6 % | 5,5 % | 6/19 | 0 | 43/43 | 43/43 | 1,6 s | — | 3,6 |
| silencio | silencio | 249 | filtro | Apple (arquivo) | 12,3 % | 5,6 % | 12,6 % | 1/19 | 0 | 43/43 | 43/43 | 3,6 s | — | 3,6 |
| silencio | silencio | 249 | filtro | Parakeet Ultra | 5,8 % | 5,6 % | 5,8 % | 6/19 | 0 | 43/43 | 43/43 | 1,5 s | — | 3,6 |
| silencio | silencio | 249 | corte | Apple (arquivo) | 14,6 % | 5,6 % | 14,9 % | 1/19 | 0 | 43/43 | 43/43 | 2,4 s | — | 3,6 |
| silencio | silencio | 249 | corte | Parakeet Ultra | 4,8 % | 5,6 % | 4,8 % | 7/19 | 0 | 43/43 | 43/43 | 1,2 s | — | 3,6 |
| silencio | silencio | 249 | regra-especificacao | Apple (arquivo) | 13,2 % | 5,6 % | 13,5 % | 1/19 | 0 | 43/43 | 43/43 | 3,5 s | — | 3,9 |
| silencio | silencio | 249 | regra-especificacao | Parakeet Ultra | 5,5 % | 5,6 % | 5,5 % | 6/19 | 0 | 43/43 | 43/43 | 1,6 s | — | 3,9 |
| silencio | silencio | 249 | regra | Apple (arquivo) | 13,2 % | 5,6 % | 13,5 % | 1/19 | 0 | 43/43 | 43/43 | 3,6 s | — | 3,7 |
| silencio | silencio | 249 | regra | Parakeet Ultra | 5,5 % | 5,6 % | 5,5 % | 6/19 | 0 | 43/43 | 43/43 | 1,6 s | — | 3,6 |
| silencio | silencio | 249 | eco | Apple (arquivo) | 13,2 % | 5,6 % | 13,5 % | 1/19 | 0 | 43/43 | 43/43 | 14,8 s | — | 3,7 |
| silencio | silencio | 249 | eco | Parakeet Ultra | 5,5 % | 5,6 % | 5,5 % | 6/19 | 0 | 43/43 | 43/43 | 11,0 s | — | 4,8 |
| silencio | silencio | 249 | eco+regra | Apple (arquivo) | 13,2 % | 5,6 % | 13,5 % | 1/19 | 0 | 43/43 | 43/43 | 14,9 s | — | 6,8 |
| silencio | silencio | 249 | eco+regra | Parakeet Ultra | 5,5 % | 5,6 % | 5,5 % | 6/19 | 0 | 43/43 | 43/43 | 12,1 s | — | 6,9 |
| silencio | silencio-curto | 64 | cru | Apple (arquivo) | 14,2 % | 7,7 % | 14,8 % | 0/2 | 0 | 11/11 | 11/11 | 1,1 s | — | 6,7 |
| silencio | silencio-curto | 64 | cru | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 0,6 s | — | 6,7 |
| silencio | silencio-curto | 64 | filtro | Apple (arquivo) | 10,8 % | 7,7 % | 11,1 % | 0/2 | 0 | 11/11 | 11/11 | 1,1 s | — | 6,7 |
| silencio | silencio-curto | 64 | filtro | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 0,6 s | — | 6,7 |
| silencio | silencio-curto | 64 | corte | Apple (arquivo) | 11,5 % | 7,7 % | 11,9 % | 0/2 | 0 | 11/11 | 11/11 | 0,7 s | — | 6,5 |
| silencio | silencio-curto | 64 | corte | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 0,5 s | — | 6,7 |
| silencio | silencio-curto | 64 | regra-especificacao | Apple (arquivo) | 14,2 % | 7,7 % | 14,8 % | 0/2 | 0 | 11/11 | 11/11 | 1,1 s | — | 6,5 |
| silencio | silencio-curto | 64 | regra-especificacao | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 0,6 s | — | 6,5 |
| silencio | silencio-curto | 64 | regra | Apple (arquivo) | 14,2 % | 7,7 % | 14,8 % | 0/2 | 0 | 11/11 | 11/11 | 1,1 s | — | 6,5 |
| silencio | silencio-curto | 64 | regra | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 0,6 s | — | 6,5 |
| silencio | silencio-curto | 64 | eco | Apple (arquivo) | 14,2 % | 7,7 % | 14,8 % | 0/2 | 0 | 11/11 | 11/11 | 3,0 s | — | 6,5 |
| silencio | silencio-curto | 64 | eco | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 2,5 s | — | 6,5 |
| silencio | silencio-curto | 64 | eco+regra | Apple (arquivo) | 14,2 % | 7,7 % | 14,8 % | 0/2 | 0 | 11/11 | 11/11 | 2,9 s | — | 6,3 |
| silencio | silencio-curto | 64 | eco+regra | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 2,4 s | — | 6,3 |
| longa | longa | 1842 | cru | Apple (arquivo) | 17,8 % | 3,4 % | 23,0 % | 15/146 | 0 | 345/355 | 318/355 | 25,7 s | — | 6,2 |
| longa | longa | 1842 | cru | Parakeet Ultra | 8,7 % | 5,6 % | 9,8 % | 33/146 | 0 | 353/355 | 327/355 | 9,3 s | — | 5,3 |
| longa | longa | 1842 | filtro | Apple (arquivo) | 17,2 % | 3,9 % | 22,0 % | 14/146 | 0 | 346/355 | 318/355 | 27,5 s | — | 4,8 |
| longa | longa | 1842 | filtro | Parakeet Ultra | 8,6 % | 5,5 % | 9,7 % | 30/146 | 0 | 353/355 | 327/355 | 9,6 s | — | 4,4 |
| longa | longa | 1842 | corte | Apple (arquivo) | 16,5 % | 3,3 % | 21,2 % | 12/146 | 0 | 268/355 | 247/355 | 17,2 s | — | 4,5 |
| longa | longa | 1842 | corte | Parakeet Ultra | 7,2 % | 4,7 % | 8,2 % | 36/146 | 0 | 353/355 | 327/355 | 8,1 s | — | 4,0 |
| longa | longa | 1842 | regra-especificacao | Apple (arquivo) | 17,8 % | 3,4 % | 23,0 % | 15/146 | 0 | 345/355 | 318/355 | 24,9 s | — | 4,3 |
| longa | longa | 1842 | regra-especificacao | Parakeet Ultra | 8,7 % | 5,6 % | 9,8 % | 33/146 | 0 | 353/355 | 327/355 | 9,3 s | — | 4,2 |
| longa | longa | 1842 | regra | Apple (arquivo) | 17,8 % | 3,4 % | 23,0 % | 15/146 | 0 | 345/355 | 318/355 | 25,6 s | — | 3,7 |
| longa | longa | 1842 | regra | Parakeet Ultra | 8,7 % | 5,6 % | 9,8 % | 33/146 | 0 | 353/355 | 327/355 | 9,3 s | — | 3,3 |
| longa | longa | 1842 | eco | Apple (arquivo) | 17,8 % | 3,3 % | 23,0 % | 15/146 | 0 | 345/355 | 318/355 | 75,9 s | — | 3,3 |
| longa | longa | 1842 | eco | Parakeet Ultra | 8,8 % | 6,0 % | 9,8 % | 33/146 | 0 | 353/355 | 327/355 | 59,5 s | — | 3,7 |
| longa | longa | 1842 | eco+regra | Apple (arquivo) | 17,8 % | 3,3 % | 23,0 % | 15/146 | 0 | 345/355 | 318/355 | 75,8 s | — | 3,5 |
| longa | longa | 1842 | eco+regra | Parakeet Ultra | 8,8 % | 6,0 % | 9,8 % | 33/146 | 0 | 353/355 | 327/355 | 59,5 s | — | 3,3 |
| longa | longa-curta | 124 | cru | Apple (arquivo) | 19,0 % | 5,4 % | 20,9 % | 0/7 | 0 | 24/24 | 16/24 | 1,9 s | — | 3,3 |
| longa | longa-curta | 124 | cru | Parakeet Ultra | 7,9 % | 2,7 % | 8,7 % | 1/7 | 0 | 24/24 | 16/24 | 0,8 s | — | 3,3 |
| longa | longa-curta | 124 | filtro | Apple (arquivo) | 16,9 % | 5,4 % | 18,6 % | 0/7 | 0 | 24/24 | 16/24 | 2,0 s | — | 3,3 |
| longa | longa-curta | 124 | filtro | Parakeet Ultra | 6,6 % | 2,7 % | 7,1 % | 1/7 | 0 | 24/24 | 16/24 | 0,8 s | — | 3,3 |
| longa | longa-curta | 124 | corte | Apple (arquivo) | 15,9 % | 5,4 % | 17,4 % | 0/7 | 0 | 21/24 | 14/24 | 1,4 s | — | 3,3 |
| longa | longa-curta | 124 | corte | Parakeet Ultra | 7,6 % | 0,0 % | 8,7 % | 0/7 | 0 | 24/24 | 16/24 | 0,8 s | — | 3,3 |
| longa | longa-curta | 124 | regra-especificacao | Apple (arquivo) | 19,0 % | 5,4 % | 20,9 % | 0/7 | 0 | 24/24 | 16/24 | 1,9 s | — | 3,2 |
| longa | longa-curta | 124 | regra-especificacao | Parakeet Ultra | 7,9 % | 2,7 % | 8,7 % | 1/7 | 0 | 24/24 | 16/24 | 0,8 s | — | 3,2 |
| longa | longa-curta | 124 | regra | Apple (arquivo) | 19,0 % | 5,4 % | 20,9 % | 0/7 | 0 | 24/24 | 16/24 | 1,9 s | — | 3,1 |
| longa | longa-curta | 124 | regra | Parakeet Ultra | 7,9 % | 2,7 % | 8,7 % | 1/7 | 0 | 24/24 | 16/24 | 0,8 s | — | 3,2 |
| longa | longa-curta | 124 | eco | Apple (arquivo) | 19,0 % | 5,4 % | 20,9 % | 0/7 | 0 | 24/24 | 16/24 | 5,3 s | — | 3,1 |
| longa | longa-curta | 124 | eco | Parakeet Ultra | 7,9 % | 2,7 % | 8,7 % | 1/7 | 0 | 24/24 | 16/24 | 4,2 s | — | 3,1 |
| longa | longa-curta | 124 | eco+regra | Apple (arquivo) | 19,0 % | 5,4 % | 20,9 % | 0/7 | 0 | 24/24 | 16/24 | 5,3 s | — | 3,2 |
| longa | longa-curta | 124 | eco+regra | Parakeet Ultra | 7,9 % | 2,7 % | 8,7 % | 1/7 | 0 | 24/24 | 16/24 | 4,2 s | — | 3,2 |
| reaproveitado | a2 | 79 | cru | Apple (arquivo) | 12,7 % | 7,8 % | 17,5 % | 7/16 | 0 | 7/12 | 6/12 | 1,3 s | — | 3,5 |
| reaproveitado | a2 | 79 | cru | Parakeet Ultra | 4,8 % | 2,4 % | 7,2 % | 11/16 | 0 | 10/12 | 9/12 | 0,7 s | — | 3,5 |
| reaproveitado | a2 | 79 | filtro | Apple (arquivo) | 13,6 % | 9,0 % | 18,1 % | 6/16 | 0 | 8/12 | 6/12 | 1,3 s | — | 3,5 |
| reaproveitado | a2 | 79 | filtro | Parakeet Ultra | 3,9 % | 2,4 % | 5,4 % | 13/16 | 0 | 11/12 | 9/12 | 0,7 s | — | 3,5 |
| reaproveitado | a2 | 79 | corte | Apple (arquivo) | 13,0 % | 7,2 % | 18,7 % | 6/16 | 0 | 5/12 | 5/12 | 1,5 s | — | 3,5 |
| reaproveitado | a2 | 79 | corte | Parakeet Ultra | 5,1 % | 3,0 % | 7,2 % | 11/16 | 0 | 9/12 | 8/12 | 0,8 s | — | 3,5 |
| reaproveitado | a2 | 79 | regra-especificacao | Apple (arquivo) | 58,7 % | 100,0 % | 17,5 % | 2/16 | 0 | 11/12 | 10/12 | 1,3 s | — | 3,5 |
| reaproveitado | a2 | 79 | regra-especificacao | Parakeet Ultra | 49,4 % | 91,6 % | 7,2 % | 5/16 | 0 | 12/12 | 10/12 | 0,7 s | — | 3,5 |
| reaproveitado | a2 | 79 | regra | Apple (arquivo) | 26,2 % | 34,9 % | 17,5 % | 5/16 | 0 | 7/12 | 6/12 | 1,3 s | — | 3,5 |
| reaproveitado | a2 | 79 | regra | Parakeet Ultra | 21,4 % | 35,5 % | 7,2 % | 7/16 | 0 | 10/12 | 9/12 | 0,7 s | — | 3,5 |
| reaproveitado | a2 | 79 | eco | Apple (arquivo) | 15,1 % | 12,7 % | 17,5 % | 5/16 | 0 | 8/12 | 7/12 | 3,5 s | — | 3,4 |
| reaproveitado | a2 | 79 | eco | Parakeet Ultra | 7,5 % | 7,8 % | 7,2 % | 7/16 | 0 | 10/12 | 9/12 | 2,9 s | — | 3,4 |
| reaproveitado | a2 | 79 | eco+regra | Apple (arquivo) | 27,7 % | 38,0 % | 17,5 % | 4/16 | 0 | 8/12 | 7/12 | 3,5 s | — | 3,3 |
| reaproveitado | a2 | 79 | eco+regra | Parakeet Ultra | 22,0 % | 36,7 % | 7,2 % | 6/16 | 0 | 10/12 | 9/12 | 2,9 s | — | 3,3 |
| reaproveitado | t31-a | 75 | cru | Apple (arquivo) | 29,7 % | 0,0 % | 29,7 % | 4/21 | 0 | — | — | 1,2 s | — | 3,6 |
| reaproveitado | t31-a | 75 | cru | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 10/21 | 0 | — | — | 0,6 s | — | 3,3 |
| reaproveitado | t31-a | 75 | filtro | Apple (arquivo) | 26,7 % | 0,0 % | 26,7 % | 3/21 | 0 | — | — | 1,2 s | — | 3,6 |
| reaproveitado | t31-a | 75 | filtro | Parakeet Ultra | 13,9 % | 0,0 % | 13,9 % | 8/21 | 0 | — | — | 0,6 s | — | 3,6 |
| reaproveitado | t31-a | 75 | corte | Apple (arquivo) | 27,3 % | 0,0 % | 27,3 % | 3/21 | 0 | — | — | 0,8 s | — | 3,6 |
| reaproveitado | t31-a | 75 | corte | Parakeet Ultra | 9,1 % | 0,0 % | 9,1 % | 10/21 | 0 | — | — | 0,4 s | — | 3,6 |
| reaproveitado | t31-a | 75 | regra-especificacao | Apple (arquivo) | 29,7 % | 0,0 % | 29,7 % | 4/21 | 0 | — | — | 1,2 s | — | 3,5 |
| reaproveitado | t31-a | 75 | regra-especificacao | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 10/21 | 0 | — | — | 0,6 s | — | 3,5 |
| reaproveitado | t31-a | 75 | regra | Apple (arquivo) | 29,7 % | 0,0 % | 29,7 % | 4/21 | 0 | — | — | 1,2 s | — | 3,5 |
| reaproveitado | t31-a | 75 | regra | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 10/21 | 0 | — | — | 0,6 s | — | 3,5 |
| reaproveitado | t31-a | 75 | eco | Apple (arquivo) | 29,7 % | 0,0 % | 29,7 % | 4/21 | 0 | — | — | 3,3 s | — | 3,5 |
| reaproveitado | t31-a | 75 | eco | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 10/21 | 0 | — | — | 2,7 s | — | 3,5 |
| reaproveitado | t31-a | 75 | eco+regra | Apple (arquivo) | 29,7 % | 0,0 % | 29,7 % | 4/21 | 0 | — | — | 3,3 s | — | 3,4 |
| reaproveitado | t31-a | 75 | eco+regra | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 10/21 | 0 | — | — | 2,7 s | — | 3,4 |
| reaproveitado | t31-a-ruido | 75 | cru | Apple (arquivo) | 30,9 % | 0,0 % | 30,9 % | 3/21 | 0 | — | — | 1,2 s | — | 3,4 |
| reaproveitado | t31-a-ruido | 75 | cru | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 9/21 | 0 | — | — | 0,6 s | — | 3,5 |
| reaproveitado | t31-a-ruido | 75 | filtro | Apple (arquivo) | 27,3 % | 0,0 % | 27,3 % | 4/21 | 0 | — | — | 1,2 s | — | 3,5 |
| reaproveitado | t31-a-ruido | 75 | filtro | Parakeet Ultra | 11,5 % | 0,0 % | 11,5 % | 10/21 | 0 | — | — | 0,6 s | — | 3,5 |
| reaproveitado | t31-a-ruido | 75 | corte | Apple (arquivo) | 27,9 % | 0,0 % | 27,9 % | 6/21 | 0 | — | — | 0,8 s | — | 3,4 |
| reaproveitado | t31-a-ruido | 75 | corte | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 9/21 | 0 | — | — | 0,5 s | — | 3,4 |
| reaproveitado | t31-a-ruido | 75 | regra-especificacao | Apple (arquivo) | 30,9 % | 0,0 % | 30,9 % | 3/21 | 0 | — | — | 1,2 s | — | 3,4 |
| reaproveitado | t31-a-ruido | 75 | regra-especificacao | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 9/21 | 0 | — | — | 0,6 s | — | 3,4 |
| reaproveitado | t31-a-ruido | 75 | regra | Apple (arquivo) | 30,9 % | 0,0 % | 30,9 % | 3/21 | 0 | — | — | 1,2 s | — | 3,4 |
| reaproveitado | t31-a-ruido | 75 | regra | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 9/21 | 0 | — | — | 0,6 s | — | 3,3 |
| reaproveitado | t31-a-ruido | 75 | eco | Apple (arquivo) | 30,9 % | 0,0 % | 30,9 % | 3/21 | 0 | — | — | 3,3 s | — | 3,3 |
| reaproveitado | t31-a-ruido | 75 | eco | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 9/21 | 0 | — | — | 2,7 s | — | 3,3 |
| reaproveitado | t31-a-ruido | 75 | eco+regra | Apple (arquivo) | 30,9 % | 0,0 % | 30,9 % | 3/21 | 0 | — | — | 3,2 s | — | 3,1 |
| reaproveitado | t31-a-ruido | 75 | eco+regra | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 9/21 | 0 | — | — | 2,7 s | — | 3,1 |
| reaproveitado | t31-b | 72 | cru | Apple (arquivo) | 38,8 % | 0,0 % | 38,8 % | 1/21 | 0 | — | — | 1,1 s | — | 2,9 |
| reaproveitado | t31-b | 72 | cru | Parakeet Ultra | 19,4 % | 0,0 % | 19,4 % | 7/21 | 0 | — | — | 0,6 s | — | 2,9 |
| reaproveitado | t31-b | 72 | filtro | Apple (arquivo) | 35,2 % | 0,0 % | 35,2 % | 3/21 | 0 | — | — | 1,2 s | — | 2,9 |
| reaproveitado | t31-b | 72 | filtro | Parakeet Ultra | 18,2 % | 0,0 % | 18,2 % | 7/21 | 0 | — | — | 0,6 s | — | 2,9 |
| reaproveitado | t31-b | 72 | corte | Apple (arquivo) | 40,6 % | 0,0 % | 40,6 % | 2/21 | 0 | — | — | 0,8 s | — | 2,9 |
| reaproveitado | t31-b | 72 | corte | Parakeet Ultra | 19,4 % | 0,0 % | 19,4 % | 7/21 | 0 | — | — | 0,4 s | — | 2,9 |
| reaproveitado | t31-b | 72 | regra-especificacao | Apple (arquivo) | 38,8 % | 0,0 % | 38,8 % | 1/21 | 0 | — | — | 1,2 s | — | 2,9 |
| reaproveitado | t31-b | 72 | regra-especificacao | Parakeet Ultra | 19,4 % | 0,0 % | 19,4 % | 7/21 | 0 | — | — | 0,6 s | — | 2,9 |
| reaproveitado | t31-b | 72 | regra | Apple (arquivo) | 38,8 % | 0,0 % | 38,8 % | 1/21 | 0 | — | — | 1,1 s | — | 2,9 |
| reaproveitado | t31-b | 72 | regra | Parakeet Ultra | 19,4 % | 0,0 % | 19,4 % | 7/21 | 0 | — | — | 0,6 s | — | 2,9 |
| reaproveitado | t31-b | 72 | eco | Apple (arquivo) | 38,8 % | 0,0 % | 38,8 % | 1/21 | 0 | — | — | 3,1 s | — | 2,8 |
| reaproveitado | t31-b | 72 | eco | Parakeet Ultra | 19,4 % | 0,0 % | 19,4 % | 7/21 | 0 | — | — | 2,6 s | — | 2,8 |
| reaproveitado | t31-b | 72 | eco+regra | Apple (arquivo) | 38,8 % | 0,0 % | 38,8 % | 1/21 | 0 | — | — | 3,1 s | — | 2,7 |
| reaproveitado | t31-b | 72 | eco+regra | Parakeet Ultra | 19,4 % | 0,0 % | 19,4 % | 7/21 | 0 | — | — | 2,6 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | cru | Apple (arquivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 1,1 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | cru | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 5/21 | 0 | — | — | 0,6 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | filtro | Apple (arquivo) | 35,8 % | 0,0 % | 35,8 % | 1/21 | 0 | — | — | 1,1 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | filtro | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 4/21 | 0 | — | — | 0,6 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | corte | Apple (arquivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 0,7 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | corte | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 5/21 | 0 | — | — | 0,4 s | — | 2,8 |
| reaproveitado | t31-b-ruido | 72 | regra-especificacao | Apple (arquivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 1,1 s | — | 2,8 |
| reaproveitado | t31-b-ruido | 72 | regra-especificacao | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 5/21 | 0 | — | — | 0,6 s | — | 2,8 |
| reaproveitado | t31-b-ruido | 72 | regra | Apple (arquivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 1,1 s | — | 2,8 |
| reaproveitado | t31-b-ruido | 72 | regra | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 5/21 | 0 | — | — | 0,6 s | — | 2,8 |
| reaproveitado | t31-b-ruido | 72 | eco | Apple (arquivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 3,1 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | eco | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 5/21 | 0 | — | — | 2,6 s | — | 2,7 |
| reaproveitado | t31-b-ruido | 72 | eco+regra | Apple (arquivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 3,1 s | — | 2,6 |
| reaproveitado | t31-b-ruido | 72 | eco+regra | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 5/21 | 0 | — | — | 2,6 s | — | 2,6 |

## Separação de vozes (FluidAudio, a faixa da reunião, uma vez por clipe)

| clipe | segundos |
|---|---|
| a2 (corte) | 0,6 |
| a2 (cru) | 0,6 |
| a2 (eco) | 0,6 |
| a2 (eco+regra) | 0,6 |
| a2 (filtro) | 0,6 |
| a2 (regra) | 0,6 |
| a2 (regra-especificacao) | 0,6 |
| degradado (corte) | 0,8 |
| degradado (cru) | 0,8 |
| degradado (eco) | 0,8 |
| degradado (eco+regra) | 0,8 |
| degradado (filtro) | 0,8 |
| degradado (regra) | 0,8 |
| degradado (regra-especificacao) | 0,8 |
| limpo (corte) | 0,8 |
| limpo (cru) | 0,8 |
| limpo (eco) | 0,8 |
| limpo (eco+regra) | 0,8 |
| limpo (filtro) | 0,8 |
| limpo (regra) | 0,8 |
| limpo (regra-especificacao) | 0,8 |
| longa (corte) | 6,9 |
| longa (cru) | 7,1 |
| longa (eco) | 6,6 |
| longa (eco+regra) | 6,6 |
| longa (filtro) | 7,2 |
| longa (regra) | 6,6 |
| longa (regra-especificacao) | 6,8 |
| longa-curta (corte) | 0,7 |
| longa-curta (cru) | 0,7 |
| longa-curta (eco) | 0,7 |
| longa-curta (eco+regra) | 0,7 |
| longa-curta (filtro) | 0,7 |
| longa-curta (regra) | 0,7 |
| longa-curta (regra-especificacao) | 0,7 |
| misto (corte) | 0,5 |
| misto (cru) | 0,5 |
| misto (eco) | 0,5 |
| misto (eco+regra) | 0,5 |
| misto (filtro) | 0,5 |
| misto (regra) | 0,5 |
| misto (regra-especificacao) | 0,5 |
| numeros (corte) | 0,6 |
| numeros (cru) | 0,6 |
| numeros (eco) | 0,6 |
| numeros (eco+regra) | 0,6 |
| numeros (filtro) | 0,6 |
| numeros (regra) | 0,6 |
| numeros (regra-especificacao) | 0,6 |
| sem-fones (corte) | 0,8 |
| sem-fones (cru) | 0,8 |
| sem-fones (eco) | 0,8 |
| sem-fones (eco+regra) | 0,8 |
| sem-fones (filtro) | 0,8 |
| sem-fones (regra) | 0,8 |
| sem-fones (regra-especificacao) | 0,8 |
| silencio (corte) | 1,3 |
| silencio (cru) | 1,3 |
| silencio (eco) | 2,2 |
| silencio (eco+regra) | 1,5 |
| silencio (filtro) | 1,3 |
| silencio (regra) | 1,3 |
| silencio (regra-especificacao) | 1,3 |
| silencio-curto (corte) | 0,6 |
| silencio-curto (cru) | 0,6 |
| silencio-curto (eco) | 0,6 |
| silencio-curto (eco+regra) | 0,6 |
| silencio-curto (filtro) | 0,6 |
| silencio-curto (regra) | 0,6 |
| silencio-curto (regra-especificacao) | 0,6 |
| t31-a (corte) | 0,6 |
| t31-a (cru) | 0,6 |
| t31-a (eco) | 0,6 |
| t31-a (eco+regra) | 0,6 |
| t31-a (filtro) | 0,6 |
| t31-a (regra) | 0,6 |
| t31-a (regra-especificacao) | 0,6 |
| t31-a-ruido (corte) | 0,7 |
| t31-a-ruido (cru) | 0,6 |
| t31-a-ruido (eco) | 0,6 |
| t31-a-ruido (eco+regra) | 0,6 |
| t31-a-ruido (filtro) | 0,6 |
| t31-a-ruido (regra) | 0,6 |
| t31-a-ruido (regra-especificacao) | 0,7 |
| t31-b (corte) | 0,6 |
| t31-b (cru) | 0,6 |
| t31-b (eco) | 0,6 |
| t31-b (eco+regra) | 0,6 |
| t31-b (filtro) | 0,6 |
| t31-b (regra) | 0,6 |
| t31-b (regra-especificacao) | 0,6 |
| t31-b-ruido (corte) | 0,6 |
| t31-b-ruido (cru) | 0,6 |
| t31-b-ruido (eco) | 0,6 |
| t31-b-ruido (eco+regra) | 0,6 |
| t31-b-ruido (filtro) | 0,6 |
| t31-b-ruido (regra) | 0,6 |
| t31-b-ruido (regra-especificacao) | 0,6 |
| termos-a (corte) | 0,5 |
| termos-a (cru) | 0,6 |
| termos-a (eco) | 0,5 |
| termos-a (eco+regra) | 0,5 |
| termos-a (filtro) | 0,6 |
| termos-a (regra) | 0,6 |
| termos-a (regra-especificacao) | 0,5 |
| termos-b (corte) | 0,5 |
| termos-b (cru) | 0,5 |
| termos-b (eco) | 0,5 |
| termos-b (eco+regra) | 0,5 |
| termos-b (filtro) | 0,5 |
| termos-b (regra) | 0,5 |
| termos-b (regra-especificacao) | 0,5 |
| termos-c (corte) | 0,4 |
| termos-c (cru) | 0,5 |
| termos-c (eco) | 0,4 |
| termos-c (eco+regra) | 0,4 |
| termos-c (filtro) | 0,4 |
| termos-c (regra) | 0,4 |
| termos-c (regra-especificacao) | 0,4 |
