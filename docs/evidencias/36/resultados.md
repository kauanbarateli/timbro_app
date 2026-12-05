# Avaliação de transcrição · completo

Gerado por `make eval` em 2026-12-05. Apple M5, 16 GB, macOS Version 27.2.1 (Build 26B131). 3 repetição(ões) por clipe, os motores intercalados no mesmo processo; o tempo é a mediana. Corpus sintético (`Eval/`): nenhum áudio nem texto de reunião real.

WER com a normalização da avaliação (números por extenso iguais aos em dígitos, sem preenchimentos). **Termos**: palavras da lista escritas certo, com acento. **Sobra**: palavras da lista que entraram sem ter sido ditas. **Faixa** e **voz**: falas da verdade atribuídas, no documento montado pelo app, a Você ou participante certos e à pessoa certa.

## Por motor, todos os clipes

| preparo | motor | WER | WER microfone | WER reunião | termos | sobra | faixa | voz | tempo somado | RTF |
|---|---|---|---|---|---|---|---|---|---|---|
| cru | Apple (arquivo) | 22,9 % | 16,3 % | 24,9 % | 37/347 | 0 | 569/603 | 526/603 | 71,5 s | 0,0104 |
| cru | Apple (ao vivo) | 22,9 % | 16,3 % | 24,9 % | 37/347 | 0 | 569/603 | 526/603 | 74,1 s | 0,0108 |
| cru | Parakeet v3 | 12,5 % | 20,0 % | 10,2 % | 96/347 | 0 | 587/603 | 537/603 | 47,6 s | 0,0070 |
| cru | Parakeet Ultra | 11,7 % | 18,7 % | 9,6 % | 94/347 | 0 | 586/603 | 537/603 | 44,0 s | 0,0064 |
| cru | Parakeet Ultra com termos | 10,6 % | 18,3 % | 8,3 % | 166/347 | 0 | 586/603 | 537/603 | 55,8 s | 0,0082 |

## WER por conjunto

| conjunto | preparo | Apple (arquivo) | Apple (ao vivo) | Parakeet v3 | Parakeet Ultra | Parakeet Ultra com termos |
|---|---|---|---|---|---|---|
| limpo | cru | 13,7 % | 13,7 % | 0,9 % | 0,6 % | 0,6 % |
| termos | cru | 48,9 % | 48,9 % | 27,3 % | 23,5 % | 21,6 % |
| numeros | cru | 10,1 % | 10,1 % | 0,6 % | 0,6 % | 0,6 % |
| misto | cru | 58,7 % | 58,7 % | 33,3 % | 17,3 % | 17,3 % |
| degradado | cru | 22,2 % | 22,2 % | 10,3 % | 5,5 % | 5,5 % |
| sem-fones | cru | 68,4 % | 68,4 % | 73,6 % | 73,3 % | 73,3 % |
| silencio | cru | 13,4 % | 13,4 % | 5,2 % | 4,8 % | 4,0 % |
| longa | cru | 17,9 % | 17,9 % | 8,9 % | 8,6 % | 7,9 % |
| reaproveitado | cru | 26,9 % | 26,9 % | 11,5 % | 12,0 % | 8,2 % |

## Por clipe

| conjunto | clipe | s | preparo | motor | WER | microfone | reunião | termos | sobra | faixa | voz | tempo | WER nas repetições | carga |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| limpo | limpo | 144 | cru | Apple (arquivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 5,1 s | 13,7 % a 13,7 % | 10,9 |
| limpo | limpo | 144 | cru | Apple (ao vivo) | 13,7 % | 3,5 % | 17,3 % | — | 0 | 26/29 | 26/29 | 4,3 s | 13,7 % a 13,7 % | 12,3 |
| limpo | limpo | 144 | cru | Parakeet v3 | 0,9 % | 0,0 % | 1,2 % | — | 0 | 28/29 | 26/29 | 1,6 s | 0,9 % a 0,9 % | 12,8 |
| limpo | limpo | 144 | cru | Parakeet Ultra | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 1,5 s | 0,6 % a 0,6 % | 12,8 |
| limpo | limpo | 144 | cru | Parakeet Ultra com termos | 0,6 % | 0,0 % | 0,8 % | — | 0 | 27/29 | 25/29 | 1,7 s | 0,6 % a 0,6 % | 14,8 |
| termos | termos-a | 71 | cru | Apple (arquivo) | 35,9 % | 20,0 % | 42,7 % | 3/28 | 0 | 14/14 | 14/14 | 2,8 s | 35,9 % a 35,9 % | 17,4 |
| termos | termos-a | 71 | cru | Apple (ao vivo) | 35,9 % | 20,0 % | 42,7 % | 3/28 | 0 | 14/14 | 14/14 | 2,0 s | 35,9 % a 35,9 % | 17,4 |
| termos | termos-a | 71 | cru | Parakeet v3 | 18,6 % | 14,0 % | 20,5 % | 8/28 | 0 | 14/14 | 14/14 | 1,2 s | 18,6 % a 18,6 % | 17,4 |
| termos | termos-a | 71 | cru | Parakeet Ultra | 18,6 % | 8,0 % | 23,1 % | 7/28 | 0 | 14/14 | 14/14 | 1,4 s | 18,6 % a 18,6 % | 17,0 |
| termos | termos-a | 71 | cru | Parakeet Ultra com termos | 16,2 % | 8,0 % | 19,7 % | 10/28 | 0 | 14/14 | 14/14 | 2,5 s | 16,2 % a 16,2 % | 17,0 |
| termos | termos-b | 60 | cru | Apple (arquivo) | 51,5 % | 42,1 % | 55,2 % | 2/22 | 0 | 13/14 | 9/14 | 2,0 s | 51,5 % a 51,5 % | 16,8 |
| termos | termos-b | 60 | cru | Apple (ao vivo) | 51,5 % | 42,1 % | 55,2 % | 2/22 | 0 | 13/14 | 9/14 | 2,2 s | 51,5 % a 51,5 % | 16,8 |
| termos | termos-b | 60 | cru | Parakeet v3 | 35,1 % | 60,5 % | 25,0 % | 3/22 | 0 | 14/14 | 10/14 | 1,3 s | 35,1 % a 35,1 % | 16,4 |
| termos | termos-b | 60 | cru | Parakeet Ultra | 25,4 % | 31,6 % | 22,9 % | 2/22 | 0 | 14/14 | 10/14 | 1,0 s | 25,4 % a 25,4 % | 16,2 |
| termos | termos-b | 60 | cru | Parakeet Ultra com termos | 25,4 % | 31,6 % | 22,9 % | 2/22 | 0 | 14/14 | 10/14 | 1,3 s | 25,4 % a 25,4 % | 16,2 |
| termos | termos-c | 55 | cru | Apple (arquivo) | 63,7 % | 43,2 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 1,2 s | 63,7 % a 63,7 % | 14,6 |
| termos | termos-c | 55 | cru | Apple (ao vivo) | 63,7 % | 43,2 % | 75,0 % | 0/23 | 0 | 11/13 | 8/13 | 1,3 s | 63,7 % a 63,7 % | 15,5 |
| termos | termos-c | 55 | cru | Parakeet v3 | 30,6 % | 47,7 % | 21,2 % | 2/23 | 0 | 13/13 | 9/13 | 0,9 s | 30,6 % a 30,6 % | 15,5 |
| termos | termos-c | 55 | cru | Parakeet Ultra | 28,2 % | 40,9 % | 21,2 % | 2/23 | 0 | 13/13 | 9/13 | 0,8 s | 28,2 % a 28,2 % | 15,5 |
| termos | termos-c | 55 | cru | Parakeet Ultra com termos | 25,0 % | 40,9 % | 16,2 % | 6/23 | 0 | 13/13 | 9/13 | 1,2 s | 25,0 % a 25,0 % | 15,5 |
| numeros | numeros | 86 | cru | Apple (arquivo) | 10,1 % | 2,0 % | 13,6 % | — | 0 | 16/16 | 16/16 | 1,6 s | 10,1 % a 10,1 % | 13,6 |
| numeros | numeros | 86 | cru | Apple (ao vivo) | 10,1 % | 2,0 % | 13,6 % | — | 0 | 16/16 | 16/16 | 1,7 s | 10,1 % a 10,1 % | 12,9 |
| numeros | numeros | 86 | cru | Parakeet v3 | 0,6 % | 0,0 % | 0,9 % | — | 0 | 16/16 | 16/16 | 0,8 s | 0,6 % a 0,6 % | 12,9 |
| numeros | numeros | 86 | cru | Parakeet Ultra | 0,6 % | 0,0 % | 0,9 % | — | 0 | 15/16 | 15/16 | 0,8 s | 0,6 % a 0,6 % | 12,9 |
| numeros | numeros | 86 | cru | Parakeet Ultra com termos | 0,6 % | 0,0 % | 0,9 % | — | 0 | 15/16 | 15/16 | 1,3 s | 0,6 % a 0,6 % | 12,9 |
| misto | misto | 64 | cru | Apple (arquivo) | 58,7 % | 20,0 % | 78,0 % | — | 0 | 11/14 | 11/14 | 1,3 s | 58,7 % a 58,7 % | 9,9 |
| misto | misto | 64 | cru | Apple (ao vivo) | 58,7 % | 20,0 % | 78,0 % | — | 0 | 11/14 | 11/14 | 1,6 s | 58,7 % a 58,7 % | 10,3 |
| misto | misto | 64 | cru | Parakeet v3 | 33,3 % | 14,0 % | 43,0 % | — | 0 | 11/14 | 11/14 | 1,1 s | 33,3 % a 33,3 % | 10,3 |
| misto | misto | 64 | cru | Parakeet Ultra | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 1,2 s | 17,3 % a 17,3 % | 10,3 |
| misto | misto | 64 | cru | Parakeet Ultra com termos | 17,3 % | 8,0 % | 22,0 % | — | 0 | 12/14 | 11/14 | 1,7 s | 17,3 % a 17,3 % | 10,7 |
| degradado | degradado | 144 | cru | Apple (arquivo) | 22,2 % | 5,8 % | 28,0 % | — | 0 | 27/29 | 27/29 | 3,5 s | 22,2 % a 22,2 % | 8,7 |
| degradado | degradado | 144 | cru | Apple (ao vivo) | 22,2 % | 5,8 % | 28,0 % | — | 0 | 27/29 | 27/29 | 3,0 s | 22,2 % a 22,2 % | 8,4 |
| degradado | degradado | 144 | cru | Parakeet v3 | 10,3 % | 2,3 % | 13,2 % | — | 0 | 28/29 | 26/29 | 7,5 s | 10,3 % a 10,3 % | 8,4 |
| degradado | degradado | 144 | cru | Parakeet Ultra | 5,5 % | 1,2 % | 7,0 % | — | 0 | 28/29 | 26/29 | 5,2 s | 5,5 % a 5,5 % | 8,3 |
| degradado | degradado | 144 | cru | Parakeet Ultra com termos | 5,5 % | 1,2 % | 7,0 % | — | 0 | 28/29 | 26/29 | 6,1 s | 5,5 % a 5,5 % | 7,8 |
| sem-fones | sem-fones | 144 | cru | Apple (arquivo) | 68,4 % | 212,8 % | 17,3 % | — | 0 | 22/29 | 22/29 | 3,2 s | 68,4 % a 68,4 % | 6,5 |
| sem-fones | sem-fones | 144 | cru | Apple (ao vivo) | 68,4 % | 212,8 % | 17,3 % | — | 0 | 22/29 | 22/29 | 3,1 s | 68,4 % a 68,4 % | 6,5 |
| sem-fones | sem-fones | 144 | cru | Parakeet v3 | 73,6 % | 277,9 % | 1,2 % | — | 0 | 24/29 | 22/29 | 1,4 s | 73,6 % a 73,6 % | 6,0 |
| sem-fones | sem-fones | 144 | cru | Parakeet Ultra | 73,3 % | 277,9 % | 0,8 % | — | 0 | 23/29 | 22/29 | 1,5 s | 73,3 % a 73,3 % | 6,0 |
| sem-fones | sem-fones | 144 | cru | Parakeet Ultra com termos | 73,3 % | 277,9 % | 0,8 % | — | 0 | 23/29 | 22/29 | 2,2 s | 73,3 % a 73,3 % | 5,4 |
| silencio | silencio | 249 | cru | Apple (arquivo) | 13,2 % | 5,6 % | 13,5 % | 1/19 | 0 | 43/43 | 43/43 | 6,1 s | 13,2 % a 13,2 % | 11,8 |
| silencio | silencio | 249 | cru | Apple (ao vivo) | 13,2 % | 5,6 % | 13,5 % | 1/19 | 0 | 43/43 | 43/43 | 6,3 s | 13,2 % a 13,2 % | 11,9 |
| silencio | silencio | 249 | cru | Parakeet v3 | 5,5 % | 5,6 % | 5,5 % | 4/19 | 0 | 43/43 | 43/43 | 2,7 s | 5,5 % a 5,5 % | 12,3 |
| silencio | silencio | 249 | cru | Parakeet Ultra | 5,5 % | 5,6 % | 5,5 % | 6/19 | 0 | 43/43 | 43/43 | 2,8 s | 5,5 % a 5,5 % | 12,7 |
| silencio | silencio | 249 | cru | Parakeet Ultra com termos | 4,5 % | 5,6 % | 4,4 % | 11/19 | 0 | 43/43 | 43/43 | 3,7 s | 4,5 % a 4,5 % | 12,7 |
| silencio | silencio-curto | 64 | cru | Apple (arquivo) | 14,2 % | 7,7 % | 14,8 % | 0/2 | 0 | 11/11 | 11/11 | 1,7 s | 14,2 % a 14,2 % | 13,1 |
| silencio | silencio-curto | 64 | cru | Apple (ao vivo) | 14,2 % | 7,7 % | 14,8 % | 0/2 | 0 | 11/11 | 11/11 | 1,9 s | 14,2 % a 14,2 % | 12,9 |
| silencio | silencio-curto | 64 | cru | Parakeet v3 | 4,1 % | 7,7 % | 3,7 % | 1/2 | 0 | 11/11 | 11/11 | 1,2 s | 4,1 % a 4,1 % | 12,9 |
| silencio | silencio-curto | 64 | cru | Parakeet Ultra | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 1,1 s | 2,0 % a 2,0 % | 12,9 |
| silencio | silencio-curto | 64 | cru | Parakeet Ultra com termos | 2,0 % | 7,7 % | 1,5 % | 1/2 | 0 | 11/11 | 11/11 | 1,9 s | 2,0 % a 2,0 % | 12,7 |
| longa | longa | 1842 | cru | Apple (arquivo) | 17,8 % | 3,4 % | 23,0 % | 15/146 | 0 | 345/355 | 318/355 | 32,2 s | 17,8 % a 17,8 % | 10,8 |
| longa | longa | 1842 | cru | Apple (ao vivo) | 17,8 % | 3,4 % | 23,0 % | 15/146 | 0 | 345/355 | 318/355 | 35,3 s | 17,8 % a 17,8 % | 11,2 |
| longa | longa | 1842 | cru | Parakeet v3 | 9,0 % | 5,5 % | 10,2 % | 29/146 | 0 | 352/355 | 326/355 | 22,1 s | 9,0 % a 9,0 % | 7,9 |
| longa | longa | 1842 | cru | Parakeet Ultra | 8,7 % | 5,6 % | 9,8 % | 33/146 | 0 | 353/355 | 327/355 | 21,1 s | 8,7 % a 8,7 % | 7,6 |
| longa | longa | 1842 | cru | Parakeet Ultra com termos | 7,9 % | 5,0 % | 8,9 % | 65/146 | 0 | 353/355 | 327/355 | 23,7 s | 7,9 % a 7,9 % | 8,4 |
| longa | longa-curta | 124 | cru | Apple (arquivo) | 19,0 % | 5,4 % | 20,9 % | 0/7 | 0 | 24/24 | 16/24 | 2,6 s | 19,0 % a 19,0 % | 11,8 |
| longa | longa-curta | 124 | cru | Apple (ao vivo) | 19,0 % | 5,4 % | 20,9 % | 0/7 | 0 | 24/24 | 16/24 | 3,3 s | 19,0 % a 19,0 % | 11,8 |
| longa | longa-curta | 124 | cru | Parakeet v3 | 7,2 % | 2,7 % | 7,9 % | 1/7 | 0 | 24/24 | 16/24 | 1,6 s | 7,2 % a 7,2 % | 11,6 |
| longa | longa-curta | 124 | cru | Parakeet Ultra | 7,9 % | 2,7 % | 8,7 % | 1/7 | 0 | 24/24 | 16/24 | 1,5 s | 7,9 % a 7,9 % | 11,6 |
| longa | longa-curta | 124 | cru | Parakeet Ultra com termos | 7,9 % | 2,7 % | 8,7 % | 1/7 | 0 | 24/24 | 16/24 | 2,0 s | 7,9 % a 7,9 % | 11,6 |
| reaproveitado | a2 | 79 | cru | Apple (arquivo) | 12,7 % | 7,8 % | 17,5 % | 7/16 | 0 | 6/12 | 5/12 | 1,9 s | 12,7 % a 12,7 % | 8,5 |
| reaproveitado | a2 | 79 | cru | Apple (ao vivo) | 12,7 % | 7,8 % | 17,5 % | 7/16 | 0 | 6/12 | 5/12 | 1,9 s | 12,7 % a 12,7 % | 8,5 |
| reaproveitado | a2 | 79 | cru | Parakeet v3 | 5,1 % | 4,8 % | 5,4 % | 11/16 | 0 | 9/12 | 7/12 | 1,0 s | 5,1 % a 5,1 % | 8,5 |
| reaproveitado | a2 | 79 | cru | Parakeet Ultra | 4,8 % | 2,4 % | 7,2 % | 11/16 | 0 | 9/12 | 8/12 | 0,9 s | 4,8 % a 4,8 % | 8,5 |
| reaproveitado | a2 | 79 | cru | Parakeet Ultra com termos | 4,5 % | 1,8 % | 7,2 % | 13/16 | 0 | 9/12 | 8/12 | 1,6 s | 4,5 % a 4,5 % | 8,1 |
| reaproveitado | t31-a | 75 | cru | Apple (arquivo) | 29,7 % | 0,0 % | 29,7 % | 4/21 | 0 | — | — | 1,6 s | 29,7 % a 29,7 % | 6,9 |
| reaproveitado | t31-a | 75 | cru | Apple (ao vivo) | 29,7 % | 0,0 % | 29,7 % | 4/21 | 0 | — | — | 1,5 s | 29,7 % a 29,7 % | 6,9 |
| reaproveitado | t31-a | 75 | cru | Parakeet v3 | 10,9 % | 0,0 % | 10,9 % | 11/21 | 0 | — | — | 0,8 s | 10,9 % a 10,9 % | 6,9 |
| reaproveitado | t31-a | 75 | cru | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 10/21 | 0 | — | — | 0,8 s | 12,7 % a 12,7 % | 6,9 |
| reaproveitado | t31-a | 75 | cru | Parakeet Ultra com termos | 9,1 % | 0,0 % | 9,1 % | 16/21 | 0 | — | — | 1,2 s | 9,1 % a 9,1 % | 7,2 |
| reaproveitado | t31-a-ruido | 75 | cru | Apple (arquivo) | 30,9 % | 0,0 % | 30,9 % | 3/21 | 0 | — | — | 1,6 s | 30,9 % a 30,9 % | 5,8 |
| reaproveitado | t31-a-ruido | 75 | cru | Apple (ao vivo) | 30,9 % | 0,0 % | 30,9 % | 3/21 | 0 | — | — | 1,5 s | 30,9 % a 30,9 % | 6,1 |
| reaproveitado | t31-a-ruido | 75 | cru | Parakeet v3 | 12,1 % | 0,0 % | 12,1 % | 11/21 | 0 | — | — | 0,9 s | 12,1 % a 12,1 % | 6,1 |
| reaproveitado | t31-a-ruido | 75 | cru | Parakeet Ultra | 12,7 % | 0,0 % | 12,7 % | 9/21 | 0 | — | — | 0,8 s | 12,7 % a 12,7 % | 6,1 |
| reaproveitado | t31-a-ruido | 75 | cru | Parakeet Ultra com termos | 6,7 % | 0,0 % | 6,7 % | 15/21 | 0 | — | — | 1,3 s | 6,7 % a 6,7 % | 5,8 |
| reaproveitado | t31-b | 72 | cru | Apple (arquivo) | 38,8 % | 0,0 % | 38,8 % | 1/21 | 0 | — | — | 1,4 s | 38,8 % a 38,8 % | 5,9 |
| reaproveitado | t31-b | 72 | cru | Apple (ao vivo) | 38,8 % | 0,0 % | 38,8 % | 1/21 | 0 | — | — | 1,5 s | 38,8 % a 38,8 % | 5,9 |
| reaproveitado | t31-b | 72 | cru | Parakeet v3 | 17,6 % | 0,0 % | 17,6 % | 9/21 | 0 | — | — | 0,8 s | 17,6 % a 17,6 % | 5,9 |
| reaproveitado | t31-b | 72 | cru | Parakeet Ultra | 19,4 % | 0,0 % | 19,4 % | 7/21 | 0 | — | — | 0,9 s | 19,4 % a 19,4 % | 5,9 |
| reaproveitado | t31-b | 72 | cru | Parakeet Ultra com termos | 13,3 % | 0,0 % | 13,3 % | 13/21 | 0 | — | — | 1,2 s | 13,3 % a 13,3 % | 5,9 |
| reaproveitado | t31-b-ruido | 72 | cru | Apple (arquivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 1,5 s | 37,0 % a 37,0 % | 5,6 |
| reaproveitado | t31-b-ruido | 72 | cru | Apple (ao vivo) | 37,0 % | 0,0 % | 37,0 % | 1/21 | 0 | — | — | 1,5 s | 37,0 % a 37,0 % | 5,3 |
| reaproveitado | t31-b-ruido | 72 | cru | Parakeet v3 | 18,2 % | 0,0 % | 18,2 % | 6/21 | 0 | — | — | 0,8 s | 18,2 % a 18,2 % | 5,3 |
| reaproveitado | t31-b-ruido | 72 | cru | Parakeet Ultra | 17,6 % | 0,0 % | 17,6 % | 5/21 | 0 | — | — | 0,9 s | 17,6 % a 17,6 % | 5,3 |
| reaproveitado | t31-b-ruido | 72 | cru | Parakeet Ultra com termos | 10,9 % | 0,0 % | 10,9 % | 13/21 | 0 | — | — | 1,3 s | 10,9 % a 10,9 % | 5,3 |

## Separação de vozes (FluidAudio, a faixa da reunião, uma vez por clipe)

| clipe | segundos |
|---|---|
| a2 (cru) | 2,4 |
| degradado (cru) | 1,7 |
| limpo (cru) | 1,4 |
| longa (cru) | 21,1 |
| longa-curta (cru) | 2,3 |
| misto (cru) | 1,0 |
| numeros (cru) | 1,0 |
| sem-fones (cru) | 1,6 |
| silencio (cru) | 4,4 |
| silencio-curto (cru) | 1,9 |
| t31-a (cru) | 1,3 |
| t31-a-ruido (cru) | 2,5 |
| t31-b (cru) | 1,3 |
| t31-b-ruido (cru) | 1,7 |
| termos-a (cru) | 1,2 |
| termos-b (cru) | 1,2 |
| termos-c (cru) | 1,2 |
