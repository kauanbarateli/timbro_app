// Empacotar e assinar a extensão (ticket 15). O teste roda os scripts de verdade, como o `make`
// roda: o de empacotar gera um XPI de verdade, e o de assinar fala com um servidor local no lugar da
// AMO (TIMBRO_AMO_BASE_URL), então não gasta chave, não cria conta e nunca chega à AMO.
import { execFileSync, spawn } from "node:child_process";
import { createHmac, randomBytes } from "node:crypto";
import { existsSync, mkdtempSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { createServer, type IncomingMessage, type Server } from "node:http";
import type { AddressInfo } from "node:net";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, beforeEach, describe, expect, it } from "vitest";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const manifest = JSON.parse(readFileSync(join(root, "manifests", "firefox.json"), "utf8")) as {
  version: string;
  browser_specific_settings: { gecko: { id: string } };
};
const chromeManifest = JSON.parse(readFileSync(join(root, "manifests", "chrome.json"), "utf8")) as { version: string };
const XPI = `timbro-${manifest.version}-sem-assinatura.xpi`;
const CHROME_ZIP = `timbro-${chromeManifest.version}-chrome.zip`;

const entriesOf = (path: string) => execFileSync("unzip", ["-Z1", path], { encoding: "utf8" }).split("\n").filter(Boolean);

// Sorteados a cada execução: assim nenhuma linha de comando (nem a de quem roda o teste) pode
// conter o valor, e o teste da lista de processos só acusa o que o script de fato expôs.
const ISSUER = `user:${randomBytes(4).readUInt32BE()}:${randomBytes(3).readUIntBE(0, 3)}`;
const SECRET = `segredo-${randomBytes(20).toString("hex")}`;

type Result = { code: number; stdout: string; stderr: string };

function runScript(script: string, args: string[], env: Record<string, string | undefined>): Promise<Result> {
  return new Promise((resolve) => {
    const child = spawn(process.execPath, [join(root, "scripts", script), ...args], {
      cwd: root,
      env,
      stdio: ["ignore", "pipe", "pipe"],
    });
    let stdout = "";
    let stderr = "";
    child.stdout.on("data", (chunk) => (stdout += chunk));
    child.stderr.on("data", (chunk) => (stderr += chunk));
    child.on("close", (code) => resolve({ code: code ?? 1, stdout, stderr }));
  });
}

/** O ambiente do teste, sem as chaves da AMO que o Kauan possa ter no terminal dele. */
function cleanEnv(extra: Record<string, string> = {}): Record<string, string | undefined> {
  const env: Record<string, string | undefined> = { ...process.env };
  delete env.AMO_JWT_ISSUER;
  delete env.AMO_JWT_SECRET;
  delete env.TIMBRO_AMO_BASE_URL;
  delete env.WEB_EXT_API_KEY;
  delete env.WEB_EXT_API_SECRET;
  return { ...env, ...extra };
}

let outDir = "";
beforeEach(() => {
  outDir = mkdtempSync(join(tmpdir(), "timbro-release-test-"));
});
afterEach(() => {
  rmSync(outDir, { recursive: true, force: true });
});

describe("make ext-package: o XPI sem assinatura e o zip do Chrome", () => {
  it("gera build/extension/timbro-<versão>-sem-assinatura.xpi só com o que a extensão usa", async () => {
    const result = await runScript("package.mjs", [`--out=${outDir}`], cleanEnv());
    expect(result.code, result.stderr).toBe(0);

    expect(readdirSync(outDir).sort()).toEqual([CHROME_ZIP, XPI].sort());
    expect(result.stdout).toContain(join(outDir, XPI));

    const entries = entriesOf(join(outDir, XPI));
    for (const expected of [
      "manifest.json",
      "background.js",
      "content.js",
      "popup.js",
      "popup.html",
      "popup.css",
      "icons/timbro-icone-claro.svg",
      "icons/timbro-icone-escuro.svg",
    ]) {
      expect(entries).toContain(expected);
    }
    // Nada de fonte, teste, mapa de código nem assinatura: o XPI é só o que o Firefox carrega.
    expect(entries.filter((entry) => /^(src|test|node_modules|META-INF)\//.test(entry))).toEqual([]);
    expect(entries.filter((entry) => entry.endsWith(".map") || entry.endsWith(".ts"))).toEqual([]);
  }, 60_000);

  it("gera o zip do Chrome com o manifesto do Chrome na raiz, para carregar sem compactação", async () => {
    const result = await runScript("package.mjs", [`--out=${outDir}`], cleanEnv());
    expect(result.code, result.stderr).toBe(0);
    expect(result.stdout).toContain(join(outDir, CHROME_ZIP));

    const zip = join(outDir, CHROME_ZIP);
    const entries = entriesOf(zip);
    for (const expected of ["manifest.json", "background.js", "content.js", "popup.js", "popup.html", "popup.css", "icons/timbro-128.png"]) {
      expect(entries).toContain(expected);
    }
    expect(entries.filter((entry) => /^(src|test|node_modules|META-INF)\//.test(entry))).toEqual([]);
    expect(entries.filter((entry) => /\.(map|ts|svg|pem)$/.test(entry))).toEqual([]);
    expect(JSON.parse(execFileSync("unzip", ["-p", zip, "manifest.json"], { encoding: "utf8" }))).toEqual(chromeManifest);
  }, 60_000);

  it("leva o manifesto do Firefox: id, versão e permissões", async () => {
    const result = await runScript("package.mjs", [`--out=${outDir}`], cleanEnv());
    expect(result.code, result.stderr).toBe(0);
    const xpi = join(outDir, XPI);
    const inside = JSON.parse(execFileSync("unzip", ["-p", xpi, "manifest.json"], { encoding: "utf8" })) as {
      version: string;
      permissions: string[];
      browser_specific_settings: { gecko: { id: string } };
    };
    expect(inside.browser_specific_settings.gecko.id).toBe("timbro@kauanbarateli");
    expect(inside.version).toBe(manifest.version);
    expect(inside.permissions).toEqual(["nativeMessaging", "storage"]);
  }, 60_000);

  it("repetir sobrescreve os mesmos arquivos", async () => {
    for (let round = 0; round < 2; round += 1) {
      const result = await runScript("package.mjs", [`--out=${outDir}`], cleanEnv());
      expect(result.code, result.stderr).toBe(0);
    }
    expect(readdirSync(outDir)).toHaveLength(2);
  }, 90_000);
});

describe("make ext-sign: chaves só do ambiente", () => {
  it("sem as duas variáveis, para com uma mensagem clara, sem compilar nem gerar nada", async () => {
    const result = await runScript("sign.mjs", [`--out=${outDir}`], cleanEnv());
    expect(result.code).toBe(1);
    expect(result.stderr).toContain("AMO_JWT_ISSUER");
    expect(result.stderr).toContain("AMO_JWT_SECRET");
    expect(result.stderr).toContain("https://addons.mozilla.org/developers/addon/api/key/");
    expect(result.stdout).toBe("");
    expect(readdirSync(outDir)).toEqual([]);
  });

  it("com só uma variável, diz qual falta e não escreve o valor da outra", async () => {
    const result = await runScript("sign.mjs", [`--out=${outDir}`], cleanEnv({ AMO_JWT_ISSUER: ISSUER }));
    expect(result.code).toBe(1);
    expect(result.stderr).toContain("Faltam as chaves da AMO: AMO_JWT_SECRET.");
    expect(result.stderr + result.stdout).not.toContain(ISSUER);
  });

  it("variável só com espaços conta como ausente", async () => {
    const result = await runScript(
      "sign.mjs",
      [`--out=${outDir}`],
      cleanEnv({ AMO_JWT_ISSUER: ISSUER, AMO_JWT_SECRET: "   " }),
    );
    expect(result.code).toBe(1);
    expect(result.stderr).toContain("AMO_JWT_SECRET");
  });

  describe("com um servidor local no lugar da AMO", () => {
    let server: Server;
    let baseUrl = "";
    let received: {
      method?: string;
      url?: string;
      authorization?: string;
      secretInProcessList: boolean;
      issuerInProcessList: boolean;
    }[] = [];
    let respondWith: (request: IncomingMessage) => object = () => ({ detail: "Signature verification failed" });

    beforeEach(async () => {
      received = [];
      respondWith = () => ({ detail: "Signature verification failed" });
      server = createServer((request, response) => {
        // O que um outro usuário do Mac veria enquanto o web-ext fala com a AMO.
        const processes = execFileSync("ps", ["-axo", "command"], { encoding: "utf8" });
        received.push({
          method: request.method,
          url: request.url,
          authorization: request.headers.authorization,
          // Só dois booleanos: se o teste falhar, a lista inteira de processos não vai para o log.
          secretInProcessList: processes.includes(SECRET),
          issuerInProcessList: processes.includes(ISSUER),
        });
        response.writeHead(401, { "content-type": "application/json" });
        response.end(JSON.stringify(respondWith(request)));
      });
      await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
      baseUrl = `http://127.0.0.1:${(server.address() as AddressInfo).port}/api/v5/`;
    });
    afterEach(async () => {
      await new Promise((resolve) => server.close(resolve));
    });

    const signEnv = () => cleanEnv({ AMO_JWT_ISSUER: ISSUER, AMO_JWT_SECRET: SECRET, TIMBRO_AMO_BASE_URL: baseUrl });

    it("a chave chega à AMO como JWT assinado com o segredo do ambiente", async () => {
      const result = await runScript("sign.mjs", [`--out=${outDir}`], signEnv());
      expect(result.code).toBe(1);
      expect(received.length).toBeGreaterThan(0);
      const first = received[0];
      expect(first?.method).toBe("POST");
      expect(first?.url).toBe("/api/v5/addons/upload/");
      const token = (first?.authorization ?? "").replace(/^JWT /, "");
      const [header, payload, signature] = token.split(".");
      expect(JSON.parse(Buffer.from(payload ?? "", "base64url").toString()).iss).toBe(ISSUER);
      const expected = createHmac("sha256", SECRET).update(`${header}.${payload}`).digest("base64url");
      expect(signature).toBe(expected);
    }, 60_000);

    it("o segredo e o emissor nunca aparecem na lista de processos", async () => {
      await runScript("sign.mjs", [`--out=${outDir}`], signEnv());
      expect(received.length).toBeGreaterThan(0);
      for (const request of received) {
        expect(request.secretInProcessList).toBe(false);
        expect(request.issuerInProcessList).toBe(false);
      }
    }, 60_000);

    it("o segredo e o emissor nunca chegam ao terminal, nem quando o servidor os devolve", async () => {
      respondWith = () => ({ detail: `chave ${ISSUER} com segredo ${SECRET} recusada` });
      const result = await runScript("sign.mjs", [`--out=${outDir}`], signEnv());
      expect(result.code).toBe(1);
      expect(result.stderr).toContain("recusada");
      expect(result.stderr + result.stdout).not.toContain(SECRET);
      expect(result.stderr + result.stdout).not.toContain(ISSUER);
      expect(result.stderr).toContain("***");
    }, 60_000);

    it("a assinatura que falha não deixa XPI e diz que falhou", async () => {
      const result = await runScript("sign.mjs", [`--out=${outDir}`], signEnv());
      expect(result.code).toBe(1);
      expect(result.stderr).toContain("A assinatura falhou");
      expect(readdirSync(outDir).filter((name) => name.endsWith(".xpi"))).toEqual([]);
    }, 60_000);

    it("quando a AMO já tem a versão, manda aumentar a versão do manifesto", async () => {
      respondWith = () => ({ detail: `Version ${manifest.version} already exists.` });
      const result = await runScript("sign.mjs", [`--out=${outDir}`], signEnv());
      expect(result.code).toBe(1);
      expect(result.stderr).toContain("Aumente \"version\" em Extension/manifests/firefox.json");
    }, 60_000);
  });
});

describe("as chaves nunca entram no repositório", () => {
  it("nenhum arquivo dos scripts nem do Makefile guarda o valor de uma chave", () => {
    const files = ["scripts/sign.mjs", "scripts/package.mjs", "scripts/lib/release.mjs", "package.json"];
    for (const file of files) {
      expect(existsSync(join(root, file)), file).toBe(true);
      const text = readFileSync(join(root, file), "utf8");
      // Só os nomes das variáveis: nada de `user:<número>:<número>` nem de um segredo de 64 hexadecimais.
      expect(text, file).not.toMatch(/user:\d+:\d+/);
      expect(text, file).not.toMatch(/\b[0-9a-f]{64}\b/);
    }
  });
});
