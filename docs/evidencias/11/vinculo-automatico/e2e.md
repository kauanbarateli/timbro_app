# E2E do vínculo automático

Gerado por `node Extension/scripts/e2e/run-auto-link.mjs`: 18 de 18 verificações.

O Timbro de verdade (build Debug, `--fake-session`, socket próprio), o `timbro-bridge` instalado e a extensão aberta pelo `make ext-run`, sem janela, num perfil temporário. `meet.google.com` é atendido por uma página de teste local atrás de um proxy do script, que recusa todo o resto: nenhuma reunião, nenhum pedido ao Google. As abas tocam com o volume do Firefox de teste em zero.

Nesta execução havia outros Timbros abertos na máquina. Para as notificações de depuração não cruzarem entre eles, o app e o `timbro-debug` foram cópias do build com outro nome de processo e outro prefixo nas notificações; o resto é o mesmo binário.


## Preparo

- OK · `make ext-run` abriu o Firefox sem janela, num perfil temporário, com a extensão como complemento temporário · `{"name":"Timbro","version":"0.1.0"}`
- OK · meet.google.com é atendido pela página de teste local · `Teste local do Timbro · abc-defg-hij`
- OK · Com o app ocioso nada é vinculado, e a chave "Vincular automaticamente" vem ligada · `{"state":"sem-gravacao","title":"Inicie a gravação no Timbro para vincular.","button":null,"autoLink":true}`

## Uma aba de reunião

- OK · Iniciar a gravação com o Firefox como origem vincula sozinho a única aba de reunião, sem clique · `Vinculada à gravação · Meet vinculado · Firefox`
- OK · A aba vinculada ganha o selo
- OK · Recarregar a aba mantém o mesmo vínculo · `linkId igual: true`
- OK · Desvincular durante a gravação não revincula sozinho: nem na pausa e retomada, nem na recarga, nem quando a aba toca · `{"state":"pronto","title":"Pronto para vincular.","button":"Vincular esta aba","autoLink":true}`
- OK · A gravação seguinte volta a vincular sozinha
- OK · Fechar a aba vinculada encerra o vínculo no app (link.close)
- OK · Uma reunião aberta com a gravação já em curso é vinculada ao carregar

## Duas abas de reunião

- OK · Nenhuma das duas abas está tocando
- OK · Duas abas sem som: não vincula nenhuma, e o popup das duas segue pedindo o clique · `{"state":"pronto","title":"Pronto para vincular.","button":"Vincular esta aba","autoLink":true}`
- OK · Quando uma das duas começa a tocar, é ela que fica vinculada · `selo B=● A=`
- OK · Duas abas, uma já tocando no começo da gravação: vincula a que toca · `selo B=● A=`

## Preferência e origem

- OK · A chave desliga pelo clique no popup
- OK · Preferência desligada: a gravação não vincula, e o popup pede o clique · `{"state":"pronto","title":"Pronto para vincular.","button":"Vincular esta aba","autoLink":false}`
- OK · Religar a chave durante a gravação vincula na hora
- OK · Gravação sem o Firefox como origem (só microfone): não vincula sozinho · `{"state":"pronto","title":"Pronto para vincular.","button":"Vincular esta aba","autoLink":true}`
