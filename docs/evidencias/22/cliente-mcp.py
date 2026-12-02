#!/usr/bin/env python3
"""Um cliente MCP mínimo, para a evidência do ticket 22: sobe o servidor, manda JSON-RPC por
stdio, como o Claude faz, e confere as respostas. Só reuniões sintéticas.

    cliente-mcp.py <timbro-mcp> <conjunto de preferências> <pasta de saída> <rótulo> \
        [--depois "<comando que troca a pasta de destino>"]
"""
import json
import os
import subprocess
import sys


class Server:
    def __init__(self, command, suite):
        # O ambiente enxuto que um app de IA daria, mais o conjunto de preferências do teste.
        env = {
            "HOME": os.environ["HOME"],
            "PATH": "/usr/bin:/bin",
            "TIMBRO_PREFERENCES_SUITE": suite,
        }
        self.process = subprocess.Popen(
            [command], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
            env=env, text=True, encoding="utf-8")
        self.next = 0
        self.log = []

    def send(self, message):
        self.log.append({"cliente": message})
        self.process.stdin.write(json.dumps(message, ensure_ascii=False) + "\n")
        self.process.stdin.flush()

    def request(self, method, params=None):
        self.next += 1
        message = {"jsonrpc": "2.0", "id": self.next, "method": method}
        if params is not None:
            message["params"] = params
        self.send(message)
        reply = json.loads(self.process.stdout.readline())
        self.log.append({"servidor": reply})
        assert reply.get("jsonrpc") == "2.0" and reply.get("id") == self.next, reply
        return reply

    def tool(self, name, arguments=None):
        reply = self.request("tools/call", {"name": name, "arguments": arguments or {}})
        result = reply["result"]
        return [item["text"] for item in result["content"]], result["isError"]

    def close(self):
        self.process.stdin.close()
        status = self.process.wait(timeout=10)
        return status, self.process.stdout.read(), self.process.stderr.read()


failures = 0


def check(what, passed):
    global failures
    print(f"  {'ok    ' if passed else 'FALHOU'}  {what}")
    failures += 0 if passed else 1


def main():
    command, suite, out, label = sys.argv[1:5]
    then = sys.argv[sys.argv.index("--depois") + 1] if "--depois" in sys.argv else None

    server = Server(command, suite)
    # A sonda de um cliente das duas eras, e a volta ao `initialize`.
    probe = server.request("server/discover")
    check("server/discover é recusado com -32601, e o cliente volta ao initialize",
          probe.get("error", {}).get("code") == -32601)
    hello = server.request("initialize", {
        "protocolVersion": "2025-11-25", "capabilities": {},
        "clientInfo": {"name": "cliente-de-evidencia", "version": "1"}})["result"]
    check("initialize devolve a versão pedida e a capacidade tools",
          hello["protocolVersion"] == "2025-11-25" and list(hello["capabilities"]) == ["tools"])
    check("serverInfo é timbro, com a versão do Info.plist embutido",
          hello["serverInfo"]["name"] == "timbro" and hello["serverInfo"]["version"] == "0.1.0")
    server.send({"jsonrpc": "2.0", "method": "notifications/initialized"})

    tools = server.request("tools/list")["result"]["tools"]
    check("tools/list: list_meetings, read_meeting e search_meetings, só de leitura",
          [t["name"] for t in tools] == ["list_meetings", "read_meeting", "search_meetings"]
          and all(t["annotations"]["readOnlyHint"] for t in tools))

    texts, failed = server.tool("list_meetings")
    listed = json.loads(texts[0])
    titles = [m["title"] for m in listed["meetings"]]
    check("lista as duas reuniões sintéticas, da mais nova para a mais antiga, e não a nota",
          not failed and titles == ["Planejamento de janeiro", "Retrospectiva"])

    texts, failed = server.tool("read_meeting", {"id": listed["meetings"][0]["id"]})
    check("lê a reunião: front matter e falas",
          not failed and texts[0].startswith("---\ntimbro: 1\n")
          and "**00:00:12 · Ana** Precisamos fechar o orçamento até sexta." in texts[0])

    texts, failed = server.tool("search_meetings", {"query": "ORCAMENTO"})
    found = json.loads(texts[0])
    check("a busca acha a fala sem ligar para acentos, com horário e falante",
          not failed and found["total_matches"] == 1
          and found["matches"][0]["speaker"] == "Ana"
          and found["matches"][0]["time"] == "00:00:12")

    texts, failed = server.tool("read_meeting", {"id": "../../etc/hosts"})
    check("um caminho no lugar do id não lê nada", failed and "localhost" not in texts[0])
    texts, failed = server.tool("read_meeting", {"id": "Minhas notas.md"})
    check("uma nota que não é do Timbro não se lê", failed and "segredo" not in texts[0])

    if then:
        subprocess.run(then, shell=True, check=True)
        texts, failed = server.tool("list_meetings")
        titles = [m["title"] for m in json.loads(texts[0])["meetings"]]
        check("com a pasta trocada em Configurações, o mesmo processo lê a pasta nova",
              not failed and titles == ["Só na outra pasta"])

    status, rest, errors = server.close()
    check("fecha a entrada e o servidor termina com 0", status == 0)
    check("nada além das respostas na saída, e nada na saída de erro",
          rest == "" and errors == "")

    with open(os.path.join(out, f"conversa-{label}.jsonl"), "w", encoding="utf-8") as file:
        for entry in server.log:
            file.write(json.dumps(entry, ensure_ascii=False) + "\n")
    sys.exit(1 if failures else 0)


main()
