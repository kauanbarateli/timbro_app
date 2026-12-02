/** Código de reunião do Meet: três letras, quatro e três, como em `abc-defg-hij`. */
const MEETING_CODE = /^[a-z]{3}-[a-z]{4}-[a-z]{3}$/;

/**
 * Devolve o código da reunião quando a URL aponta para uma sala do Google Meet, ou `null`.
 * É o que separa o estado "Fora do Meet" do popup dos demais.
 */
export function meetingCodeFromURL(url: string): string | null {
  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    return null;
  }
  if (parsed.protocol !== "https:" || parsed.hostname !== "meet.google.com") return null;

  const code = parsed.pathname.replace(/^\/+|\/+$/g, "");
  return MEETING_CODE.test(code) ? code : null;
}
