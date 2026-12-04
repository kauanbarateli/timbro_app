| Separação de vozes, faixa de 625 s | Debug: mediana (mín. a máx.) | Release: mediana (mín. a máx.) | Debug ÷ Release | Pares com o Release mais rápido |
|---|---:|---:|---:|---:|
| total | 10,5 s (10,3 a 21,3) | 3,9 s (3,3 a 7,9) | 3,0× | 6 de 6 |
| carga dos modelos | 0,19 s (0,16 a 0,47) | 0,20 s (0,14 a 0,38) | 1,2× | 5 de 6 |
| carga do áudio | 0,01 s (0,01 a 0,03) | 0,01 s (0,01 a 0,03) | 1,2× | 4 de 6 |
| segmentação ¹ | 4,0 s (3,7 a 6,3) | 3,5 s (2,9 a 7,0) | 1,2× | 5 de 6 |
| embeddings ¹ | 10,0 s (9,8 a 20,3) | 3,6 s (3,1 a 7,3) | 3,0× | 6 de 6 |
| segmentação e embeddings juntos (relógio) | 10,1 s (9,8 a 20,3) | 3,6 s (3,1 a 7,3) | 3,0× | 6 de 6 |
| agrupamento (AHC e VBx) | 0,06 s (0,06 a 0,12) | 0,03 s (0,03 a 0,05) | 2,4× | 6 de 6 |
| reconstrução | 0,21 s (0,18 a 0,41) | 0,03 s (0,03 a 0,17) | 6,6× | 6 de 6 |

| Separação de vozes, faixa de 1 h | Debug: mediana (mín. a máx.) | Release: mediana (mín. a máx.) | Debug ÷ Release | Pares com o Release mais rápido |
|---|---:|---:|---:|---:|
| total | 63,4 s (59,7 a 117,4) | 22,1 s (18,7 a 55,0) | 3,3× | 6 de 6 |
| carga dos modelos | 0,12 s (0,11 a 0,26) | 0,14 s (0,11 a 0,49) | 1,0× | 3 de 6 |
| carga do áudio | 0,05 s (0,05 a 0,12) | 0,07 s (0,06 a 0,17) | 0,8× | 1 de 6 |
| segmentação ¹ | 23,2 s (22,5 a 37,7) | 20,7 s (17,4 a 52,3) | 1,3× | 5 de 6 |
| embeddings ¹ | 60,3 s (56,4 a 110,8) | 20,9 s (17,6 a 52,5) | 3,4× | 6 de 6 |
| segmentação e embeddings juntos (relógio) | 60,3 s (56,4 a 110,8) | 20,9 s (17,6 a 52,5) | 3,4× | 6 de 6 |
| agrupamento (AHC e VBx) | 1,9 s (1,9 a 3,9) | 0,91 s (0,78 a 1,4) | 2,2× | 6 de 6 |
| reconstrução | 1,2 s (1,1 a 2,3) | 0,14 s (0,12 a 0,31) | 8,5× | 6 de 6 |

¹ Os dois andam ao mesmo tempo no FluidAudio, e os embeddings consomem o que a segmentação entrega: o tempo deles inclui essa espera.

| Parakeet por arquivo | Debug: mediana (mín. a máx.) | Release: mediana (mín. a máx.) | Debug ÷ Release | Pares com o Release mais rápido |
|---|---:|---:|---:|---:|
| 625 s, total | 3,4 s (3,2 a 4,5) | 2,6 s (2,2 a 4,5) | 1,4× | 5 de 6 |
| 625 s, carga dos modelos | 0,12 s (0,08 a 0,24) | 0,14 s (0,09 a 0,30) | 1,0× | 2 de 6 |
| 625 s, decodificação | 3,3 s (3,1 a 4,3) | 2,4 s (2,1 a 4,2) | 1,5× | 5 de 6 |
| 625 s, montagem dos trechos | 0,01 s (0,00 a 0,01) | 0,00 s (0,00 a 0,01) | 1,7× | 6 de 6 |
| 1 h, total | 19,4 s (17,5 a 27,1) | 15,0 s (13,3 a 24,7) | 1,3× | 5 de 6 |
| 1 h, carga dos modelos | 0,10 s (0,08 a 0,14) | 0,12 s (0,11 a 0,22) | 0,7× | 1 de 6 |
| 1 h, decodificação | 19,3 s (17,4 a 26,9) | 14,8 s (13,2 a 24,5) | 1,3× | 5 de 6 |
| 1 h, montagem dos trechos | 0,01 s (0,01 a 0,02) | 0,01 s (0,01 a 0,01) | 2,1× | 6 de 6 |

WER do Parakeet (%): 1 h debug 5.399; 1 h release 5.399; 625 s debug 5.621; 625 s release 5.621

| Espera depois de parar (30 min, duas faixas) | Debug: mediana (mín. a máx.) | Release: mediana (mín. a máx.) | Debug ÷ Release | Pares com o Release mais rápido |
|---|---:|---:|---:|---:|
| ao vivo (padrão), do parar ao documento | 52,1 s (35,8 a 63,9) | 17,5 s (8,7 a 18,8) | 3,0× | 3 de 3 |
| ao vivo (padrão), só a separação de vozes | 51,9 s (35,6 a 63,4) | 17,3 s (8,6 a 18,6) | 3,0× | 3 de 3 |
| só ao parar, do parar ao documento | 77,5 s (60,6 a 95,0) | 47,9 s (39,9 a 55,5) | 1,4× | 3 de 3 |
| só ao parar, só a separação de vozes | 39,1 s (31,7 a 48,5) | 12,7 s (8,7 a 15,6) | 2,5× | 3 de 3 |
| só ao parar, só a transcrição | 38,4 s (28,8 a 46,4) | 35,2 s (31,1 a 39,9) | 1,0× | 1 de 3 |

