#!/usr/bin/env python3
"""orq-servir — o `orq painel --servir`: serve o painel das demandas só em 127.0.0.1.

Só biblioteca padrão (roda com `python3 -I`). Serve uma lista fechada de caminhos da pasta de demandas:
  /  e  /painel.html             o índice
  /<slug>/resumo.html            a página da demanda
  /<slug>/<nome>.md              os documentos que a página da demanda linka (brief, spec, contrato…)
e  POST /atualizar, que roda a leitura completa (`orq-painel`, com o lock dele) e responde ao terminar.

Nada sai da máquina: o bind é fixo em 127.0.0.1 (sem opção para mudar), e o Host (e o Origin, no POST)
tem de ser 127.0.0.1/localhost na porta do servidor, contra DNS rebinding e POST vindo de outra página.
"""
import argparse
import http.server
import json
import os
import re
import subprocess
import sys
import threading
from urllib.parse import unquote, urlsplit

HOST = "127.0.0.1"   # nunca 0.0.0.0
SLUG = r"[a-z0-9][a-z0-9-]*"
CAMINHOS = [
    re.compile(r"^/(painel\.html)$"),
    re.compile(r"^/(%s/resumo\.html)$" % SLUG),
    re.compile(r"^/(%s/[A-Za-z0-9][A-Za-z0-9_-]*\.md)$" % SLUG),
]
TIPOS = {".html": "text/html; charset=utf-8", ".md": "text/plain; charset=utf-8"}


def main():
    ap = argparse.ArgumentParser(description="serve o painel das demandas em 127.0.0.1")
    ap.add_argument("--estado", required=True)
    ap.add_argument("--porta", type=int, default=8765)
    ap.add_argument("--painel", required=True, help="o scripts/orq-painel (leitura completa no POST /atualizar)")
    ap.add_argument("--timeout", type=int, default=int(os.environ.get("ORQ_PAINEL_TIMEOUT", "900")))
    a = ap.parse_args()
    estado = os.path.realpath(a.estado)
    hosts = {"%s:%d" % (HOST, a.porta), "localhost:%d" % a.porta}
    origens = {"http://" + h for h in hosts}
    uma_por_vez = threading.Lock()   # o lock do orq-painel cobre outros processos; este, as abas

    class H(http.server.BaseHTTPRequestHandler):
        server_version = "orq-painel"
        sys_version = ""

        def log_message(self, fmt, *args):   # calado: só erros vão ao terminal
            pass

        def responder(self, codigo, corpo, tipo="text/plain; charset=utf-8"):
            dados = corpo if isinstance(corpo, bytes) else corpo.encode("utf-8")
            self.send_response(codigo)
            self.send_header("Content-Type", tipo)
            self.send_header("Content-Length", str(len(dados)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(dados)

        def host_ok(self):
            return self.headers.get("Host", "") in hosts

        def arquivo(self):
            caminho = unquote(urlsplit(self.path).path)
            if caminho in ("", "/"):
                caminho = "/painel.html"
            for r in CAMINHOS:
                m = r.match(caminho)
                if m:
                    f = os.path.realpath(os.path.join(estado, m.group(1)))
                    if f.startswith(estado + os.sep) and os.path.isfile(f):
                        return f
            return None

        def do_GET(self):
            if not self.host_ok():
                return self.responder(403, "host não permitido\n")
            f = self.arquivo()
            if f is None:
                return self.responder(404, "não encontrado\n")
            with open(f, "rb") as fh:
                self.responder(200, fh.read(), TIPOS.get(os.path.splitext(f)[1], "text/plain; charset=utf-8"))

        do_HEAD = do_GET

        def do_POST(self):
            origem = self.headers.get("Origin")
            if not self.host_ok() or (origem is not None and origem not in origens):
                return self.responder(403, json.dumps({"ok": False, "erro": "origem não permitida"}), "application/json")
            if urlsplit(self.path).path != "/atualizar":
                return self.responder(404, json.dumps({"ok": False, "erro": "não encontrado"}), "application/json")
            with uma_por_vez:
                try:
                    r = subprocess.run([a.painel], stdin=subprocess.DEVNULL, capture_output=True, text=True,
                                       timeout=a.timeout)
                    ok, saida = r.returncode == 0, (r.stdout + r.stderr).strip().splitlines()
                except subprocess.TimeoutExpired:
                    ok, saida = False, ["a leitura passou de %ds" % a.timeout]
            self.responder(200 if ok else 500,
                           json.dumps({"ok": ok, "saida": saida[-1] if saida else ""}, ensure_ascii=False),
                           "application/json; charset=utf-8")

    try:
        srv = http.server.ThreadingHTTPServer((HOST, a.porta), H)
    except OSError as e:
        print("orq painel: não consegui abrir %s:%d (%s)" % (HOST, a.porta, e.strerror), file=sys.stderr)
        return 1
    print("painel em http://%s:%d/  (só nesta máquina; Ctrl-C para parar)" % (HOST, a.porta), flush=True)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
