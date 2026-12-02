import { meetingCodeFromURL } from "./meet-url";

// Esqueleto do ticket 01. O vínculo com o app, a porta nativa e o popup chegam nos tickets 11 e 12.
console.info("[timbro] extensão carregada");

browser.action.onClicked.addListener(async (tab) => {
  const code = tab.url ? meetingCodeFromURL(tab.url) : null;
  console.info("[timbro] clique no ícone", code ? "em uma reunião do Meet" : "fora do Meet");
});
