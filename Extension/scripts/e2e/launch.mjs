// Abre o Firefox com a extensão como complemento temporário, num perfil novo, e devolve um cliente de Marionette.
// Só mata o que ele mesmo abriu: o grupo de processos do web-ext e, de reserva, o PID que o Firefox informa.
import { spawn } from "node:child_process";
import { createServer } from "node:net";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { Marionette } from "./marionette.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
export const FIREFOX = process.env.TIMBRO_FIREFOX_BIN ?? "/Applications/Firefox.app/Contents/MacOS/firefox";
export const GECKO_ID = "timbro@kauanbarateli";

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Uma porta livre: outra sessão pode estar com o Marionette dela na 2828. */
function freePort() {
  return new Promise((resolve, reject) => {
    const server = createServer();
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      server.close(() => resolve(port));
    });
  });
}

export async function launchFirefox({ env = {}, prefs = {}, startUrl = "about:blank" } = {}) {
  const port = await freePort();
  const prefArgs = Object.entries({ "marionette.port": port, ...prefs }).flatMap(([k, v]) => ["--pref", `${k}=${v}`]);
  const child = spawn(
    "pnpm",
    ["exec", "web-ext", "run", "--source-dir", "dist", "--firefox", FIREFOX, "--no-input", "--no-reload", "--arg=-marionette", "--start-url", startUrl, ...prefArgs],
    { cwd: root, env: { ...process.env, MOZ_REMOTE_ALLOW_SYSTEM_ACCESS: "1", ...env }, detached: true, stdio: ["ignore", "pipe", "pipe"] },
  );
  let log = "";
  child.stdout.on("data", (chunk) => (log += chunk));
  child.stderr.on("data", (chunk) => (log += chunk));

  const marionette = new Marionette(port);
  await marionette.conectar();
  await marionette.enviar("WebDriver:NewSession", { capabilities: {} });
  await marionette.enviar("Marionette:SetContext", { value: "chrome" });
  const firefoxPid = await marionette.executar("return Services.appinfo.processID");
  await marionette.enviar("Marionette:SetContext", { value: "content" });

  const stop = async () => {
    marionette.fechar();
    for (const target of [-child.pid, firefoxPid]) {
      try {
        process.kill(target, "SIGTERM");
      } catch {
        /* já saiu */
      }
    }
    await sleep(1500);
    try {
      process.kill(firefoxPid, 0);
      process.kill(firefoxPid, "SIGKILL");
    } catch {
      /* encerrou */
    }
  };
  return { marionette, port, firefoxPid, stop, log: () => log };
}
