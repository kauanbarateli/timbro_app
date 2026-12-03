#!/usr/bin/python3
"""As conferências e o `versao.json` do `make release` (ticket 25, D20). Quem chama é o
`release.sh`; roda com `/usr/bin/python3 -I`.

  release-tool.py check-personal <raiz do repositório> <arquivo ou pasta>...
      Procura, em cada arquivo, o team ID, o e-mail e o nome do certificado desta máquina e o
      caminho da pasta pessoal e do repositório. Os valores são lidos na hora, do
      `Signing.local.xcconfig` e do `security`, e **nunca são escritos na saída**: ela diz só o
      que foi achado e em qual arquivo. Sai com 1 se achar algo, ou se não tiver com o que
      comparar.

  release-tool.py check-xpi <xpi> <manifests/firefox.json>
      Confere que o XPI está assinado pela AMO e é desta extensão, nesta versão.

  release-tool.py check-chrome <zip> <manifests/chrome.json>
      Confere que o zip do Chrome leva, na raiz, o manifesto de agora (versão, `key` e o resto).

  release-tool.py versao <saída> <Info.plist> <Timbro.zip> <Timbro-Chrome.zip> [<Timbro-Firefox.xpi>]
      Escreve o `versao.json` que a página lê.

Só para o teste do próprio comando (`test-release.sh`): `TIMBRO_RELEASE_XCCONFIGS` (caminhos
separados por `:`) e `TIMBRO_RELEASE_SECURITY` (um `security` de mentira) trocam de onde os
valores vêm.
"""

import datetime
import hashlib
import json
import os
import plistlib
import pwd
import re
import subprocess
import sys
import zipfile

#: Menor que isto, um valor casaria por acaso com os bytes de um binário.
SHORTEST_VALUE = 6


def run(command, text_in=None):
    """A saída de um comando, ou vazio se ele não existe ou falha."""
    try:
        done = subprocess.run(command, input=text_in, capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return ""
    return done.stdout if done.returncode == 0 else ""


# --- De onde vêm os valores a procurar ----------------------------------------------------------


def xcconfig_paths(root):
    """O `Signing.local.xcconfig` deste repositório e, num worktree, o do checkout principal."""
    override = os.environ.get("TIMBRO_RELEASE_XCCONFIGS")
    if override is not None:
        return [path for path in override.split(":") if path]
    roots = [root]
    common = run(["git", "-C", root, "rev-parse", "--path-format=absolute", "--git-common-dir"])
    if common.strip():
        roots.append(os.path.dirname(common.strip()))
    return [os.path.join(item, "App", "Signing.local.xcconfig") for item in dict.fromkeys(roots)]


def from_xcconfig(paths):
    for path in paths:
        try:
            with open(path, encoding="utf-8") as file:
                lines = file.read().splitlines()
        except OSError:
            continue
        for line in lines:
            match = re.match(r"\s*DEVELOPMENT_TEAM\s*=\s*([^\s/;]+)", line)
            if match:
                yield "team ID", match.group(1)


def from_security():
    """Os certificados de assinatura do chaveiro: o nome de cada identidade e o assunto dela."""
    security = os.environ.get("TIMBRO_RELEASE_SECURITY", "/usr/bin/security")
    listing = run([security, "find-identity", "-p", "codesigning"])
    for common_name in dict.fromkeys(re.findall(r'"([^"]+)"', listing)):
        # "Apple Development: pessoa@exemplo.com (ABCDE12345)"
        match = re.match(r"[^:]+:\s*(.*?)\s*(?:\(([A-Z0-9]{10})\))?$", common_name)
        if match:
            who, identifier = match.group(1), match.group(2)
            yield ("e-mail do certificado" if "@" in who else "nome do certificado"), who
            if identifier:
                yield "identificador do certificado", identifier
        pem = run([security, "find-certificate", "-c", common_name, "-p"])
        if not pem:
            continue
        subject = run(
            ["/usr/bin/openssl", "x509", "-noout", "-subject", "-nameopt", "multiline,utf8"], pem)
        for field, value in re.findall(r"^\s*(\w+)\s*=\s*(.+?)\s*$", subject, re.MULTILINE):
            if field == "organizationalUnitName":
                yield "team ID", value
            elif field == "organizationName":
                yield "nome do certificado", value
            elif field == "emailAddress":
                yield "e-mail do certificado", value


def local_paths(root):
    homes = [pwd.getpwuid(os.getuid()).pw_dir, os.environ.get("HOME", "")]
    for home in homes:
        yield "caminho da sua pasta pessoal", home
    yield "caminho do repositório", os.path.realpath(root)


def needles(value):
    """As formas em que um texto aparece num app: UTF-8 e, num plist binário, UTF-16."""
    lowered = value.lower()
    return {lowered.encode("utf-8"), lowered.encode("utf-16-le"), lowered.encode("utf-16-be")}


def collect(root):
    certificate, machine = {}, {}
    for label, value in list(from_xcconfig(xcconfig_paths(root))) + list(from_security()):
        if len(value) >= SHORTEST_VALUE:
            certificate.setdefault(value, label)
    for label, value in local_paths(root):
        if len(value) >= SHORTEST_VALUE:
            machine.setdefault(value, label)
    return certificate, machine


# --- A procura -----------------------------------------------------------------------------------


def contents(target):
    """(nome para mostrar, bytes) de cada arquivo. Um zip entra inteiro (os nomes das entradas
    ficam sem compressão) e entrada por entrada."""
    if os.path.isdir(target):
        for folder, folders, files in os.walk(target):
            folders.sort()
            for name in sorted(files):
                path = os.path.join(folder, name)
                shown = os.path.relpath(path, target)
                if os.path.islink(path):
                    yield shown, os.readlink(path).encode("utf-8")
                else:
                    with open(path, "rb") as file:
                        yield shown, file.read()
        return
    name = os.path.basename(target)
    with open(target, "rb") as file:
        yield name, file.read()
    if zipfile.is_zipfile(target):
        with zipfile.ZipFile(target) as archive:
            for entry in archive.infolist():
                yield f"{name} › {entry.filename}", archive.read(entry)


def check_personal(root, targets):
    certificate, machine = collect(root)
    if not certificate:
        print(
            "RECUSADO: não consegui ler o team ID nem o e-mail do certificado, então não há com o\n"
            "          que comparar o pacote. Rode no Mac que tem o certificado, ou depois de\n"
            "          `make signing`.",
            file=sys.stderr)
        return 1
    wanted = {**machine, **certificate}
    searched = [(label, value, needles(value)) for value, label in wanted.items()]

    def mask(text):
        for value in wanted:
            text = re.sub(re.escape(value), "***", text, flags=re.IGNORECASE)
        return text

    found, files = [], 0
    for target in targets:
        for shown, data in contents(target):
            files += 1
            lowered = data.lower()
            name = shown.lower()
            for label, value, forms in searched:
                if value.lower() in name:
                    found.append((label, "um nome de arquivo"))
                elif any(form in lowered for form in forms):
                    found.append((label, mask(shown)))
    if found:
        print("RECUSADO: o pacote leva dados do seu certificado ou da sua máquina:", file=sys.stderr)
        for label, where in sorted(set(found)):
            print(f"  - {label} em {where}", file=sys.stderr)
        return 1
    compared = sorted(set(certificate.values())) + sorted(set(machine.values()))
    print(f"Nada pessoal no pacote ({files} arquivos conferidos). Comparado com: {', '.join(compared)}.")
    return 0


# --- O XPI ---------------------------------------------------------------------------------------


def check_xpi(xpi, firefox_manifest):
    with open(firefox_manifest, encoding="utf-8") as file:
        expected = json.load(file)
    try:
        with zipfile.ZipFile(xpi) as archive:
            names = set(archive.namelist())
            manifest = json.loads(archive.read("manifest.json"))
    except (OSError, KeyError, ValueError, zipfile.BadZipFile):
        return "não é um XPI com manifest.json"
    if not names & {"META-INF/mozilla.rsa", "META-INF/cose.sig"}:
        return "não está assinado pela AMO (falta a assinatura em META-INF)"
    gecko = lambda item: item.get("browser_specific_settings", {}).get("gecko", {}).get("id")
    if gecko(manifest) != gecko(expected):
        return "é de outra extensão (o ID Gecko não é o do Timbro)"
    if manifest.get("version") != expected.get("version"):
        return f"é da versão {manifest.get('version')}, e a extensão está na {expected.get('version')}"
    return None


# --- O zip do Chrome ------------------------------------------------------------------------------


def check_chrome(package, chrome_manifest):
    with open(chrome_manifest, encoding="utf-8") as file:
        expected = json.load(file)
    try:
        with zipfile.ZipFile(package) as archive:
            manifest = json.loads(archive.read("manifest.json"))
    except (OSError, KeyError, ValueError, zipfile.BadZipFile):
        return "não é um zip com manifest.json na raiz"
    if manifest.get("key") != expected.get("key"):
        return "é de outra extensão (a key, que fixa o ID, não é a do Timbro)"
    if manifest.get("version") != expected.get("version"):
        return f"é da versão {manifest.get('version')}, e a extensão está na {expected.get('version')}"
    if manifest != expected:
        return "leva um manifesto diferente do de agora"
    return None


# --- versao.json ---------------------------------------------------------------------------------


def describe(path):
    digest = hashlib.sha256()
    with open(path, "rb") as file:
        for block in iter(lambda: file.read(1 << 20), b""):
            digest.update(block)
    return {"arquivo": os.path.basename(path), "bytes": os.path.getsize(path), "sha256": digest.hexdigest()}


def write_version(output, info_plist, app_zip, chrome_zip, xpi=None):
    with open(info_plist, "rb") as file:
        info = plistlib.load(file)
    minimum = str(info["LSMinimumSystemVersion"])
    data = {
        "versao": info["CFBundleShortVersionString"],
        "macos": minimum.removesuffix(".0"),
        "gerado": datetime.date.today().isoformat(),
        "app": describe(app_zip),
        "extensao": {**describe(xpi), "navegador": "Firefox"} if xpi else None,
        "extensaoChrome": {**describe(chrome_zip), "navegador": "Chrome"},
    }
    with open(output, "w", encoding="utf-8") as file:
        json.dump(data, file, indent=2, ensure_ascii=False)
        file.write("\n")


def main(argv):
    # Sem `match`: o /usr/bin/python3 do macOS ainda é o 3.9.
    command, args = (argv[0], argv[1:]) if argv else ("", [])
    if command == "check-personal" and len(args) >= 2:
        return check_personal(args[0], args[1:])
    checks = {"check-xpi": check_xpi, "check-chrome": check_chrome}
    if command in checks and len(args) == 2:
        problem = checks[command](*args)
        if problem:
            print(problem)
            return 1
        return 0
    if command == "versao" and len(args) in (4, 5):
        write_version(*args)
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
