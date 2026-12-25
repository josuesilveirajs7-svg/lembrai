# Lembraí

Notas (texto, lista, voz, áudio, desenho e foto) e agenda no mesmo lugar. É um PWA: abre no
navegador e se instala na tela inicial do Android e do iPhone. Feito em Flutter, com login do
Google e dados no Firebase.

## Partes

- `lib/`: o app. `web/`: página, ícones, modo offline (`sw.js`) e leitura de texto em fotos (`ocr/`).
- `publicar/`: o que a Vercel publica. `public/` é o app já compilado; `api/` envia os lembretes.
- `firestore.rules`: regras do banco. Ao mudar, cole em Firestore > Regras no console do Firebase.

## Publicar uma mudança

    ferramentas/montar.sh
    git add -A && git commit && git push

A Vercel publica sozinha o que chega ao ramo principal. A pasta raiz do projeto lá é `publicar`.

## Lembretes com o app fechado

1. O app guarda no Firestore, em `avisos/{código sorteado}`, os próximos lembretes e os aparelhos.
2. Um agendamento da Vercel roda a cada 15 minutos por conta, com o código, e põe na fila o que
   vence em até 40 minutos, com a espera exata.
3. Na hora, `api/disparo.js` relê a lista. Se o compromisso mudou ou foi apagado, não envia.

Variáveis na Vercel: `VAPID_PUBLICA`, `VAPID_PRIVADA` (secreta) e `VAPID_ASSUNTO` (endereço de
contato). A pública também está em `web/index.html`. Trocar as chaves exige religar os avisos em cada
aparelho.

## Testes

    flutter test
    cd publicar && npm install && npm test

As fotos e os áudios ficam no próprio Firestore, em pedaços, porque o Cloud Storage exige cartão.
O plano grátis guarda 1 GB.
