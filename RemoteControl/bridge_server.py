#!/usr/bin/env python3
"""GoldSniper AI local control bridge. Python standard library only."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json, os, secrets, time

ROOT = Path(__file__).resolve().parent
TOKEN_FILE = ROOT / "control.token"
TOKEN = os.environ.get("GOLDSNIPER_TOKEN", "").strip()
if not TOKEN:
    if TOKEN_FILE.exists():
        TOKEN = TOKEN_FILE.read_text(encoding="utf-8").strip()
    else:
        TOKEN = secrets.token_urlsafe(32)
        TOKEN_FILE.write_text(TOKEN + "\n", encoding="utf-8")
        try:
            TOKEN_FILE.chmod(0o600)
        except OSError:
            pass

COMMON = Path(os.environ.get(
    "MT5_COMMON_FILES",
    str(Path(os.environ.get("APPDATA", str(Path.home()))) /
        "MetaQuotes" / "Terminal" / "Common" / "Files")
))
COMMAND = COMMON / "GoldSniperAI.command"
STATUS = COMMON / "GoldSniperAI.status.json"

PAGE = r"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="theme-color" content="#101827"><title>GoldSniper AI</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#101827;color:#eef3fb;font:16px system-ui,sans-serif}
main{max-width:520px;margin:30px auto;padding:18px}.panel{background:#1b293d;border:1px solid #34445b;border-radius:18px;padding:20px;margin:14px 0}
h1{font-size:25px;margin:0 0 6px}.muted{color:#aab8cb;font-size:14px}.state{font-size:23px;font-weight:700;margin:12px 0}
input{width:100%;padding:14px;border-radius:10px;border:1px solid #60738d;background:#101827;color:white;margin:10px 0}
button{width:100%;padding:16px;border:0;border-radius:12px;font-size:17px;font-weight:700;margin:7px 0;color:#fff}
.on{background:#16845b}.off{background:#b43b48}.refresh{background:#425875}
button:disabled{opacity:.45}.row{display:flex;justify-content:space-between;gap:12px;padding:8px 0;border-bottom:1px solid #34445b}
small{color:#aab8cb}.warning{color:#ffd27a;font-size:13px;line-height:1.5}
</style></head><body><main>
<h1>GoldSniper AI</h1><div class="muted">Remote control · Deriv MT5 · XAUUSDm</div>
<section class="panel"><label for="token">Secure access token</label><input id="token" type="password" autocomplete="off" placeholder="Paste token from control.token">
<div id="state" class="state">Not connected</div><div id="details" class="muted">Connect to your laptop's private Tailscale address.</div>
<button class="on" onclick="command('enable')">START EA</button><button class="off" onclick="command('disable')">STOP NEW TRADES</button><button class="refresh" onclick="refresh()">REFRESH STATUS</button>
</section>
<section class="panel"><div class="row"><span>EA loaded</span><b id="loaded">—</b></div><div class="row"><span>Trading permission</span><b id="enabled">—</b></div><div class="row"><span>Symbol</span><b id="symbol">—</b></div><div class="row"><span>Timeframe</span><b id="tf">—</b></div><div class="row"><span>Risk per trade</span><b id="risk">—</b></div><div class="row"><span>Last update</span><b id="updated">—</b></div></section>
<p class="warning">STOP NEW TRADES disables new entries only. It does not close an open position or remove its stop-loss/take-profit. Keep MT5 and the laptop running. Use a private Tailscale connection; never expose this control server directly to the public internet.</p>
</main>
<script>
const $=id=>document.getElementById(id);
async function api(path,method='GET'){
 const res=await fetch(path,{method,headers:{'Authorization':'Bearer '+$('token').value}});
 const data=await res.json();if(!res.ok)throw Error(data.error||'Request failed');return data;
}
async function command(action){try{const d=await api('/api/'+action,'POST');$('state').textContent=d.message;await refresh()}catch(e){$('state').textContent=e.message}}
async function refresh(){try{const d=await api('/api/status');const s=d.mt5;
 $('state').textContent=s?'Connected to bridge':'Bridge connected · waiting for EA status';
 $('details').textContent=d.message;$('loaded').textContent=s?(s.ea_loaded?'Yes':'No'):'—';
 $('enabled').textContent=s?(s.trading_enabled?'Enabled':'Disabled'):'—';
 $('symbol').textContent=s?.symbol||'—';$('tf').textContent=s?.timeframe||'—';
 $('risk').textContent=s?s.risk_percent+'%':'—';$('updated').textContent=s?.server_time||'—';
 }catch(e){$('state').textContent=e.message}}
</script></body></html>"""

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def send(self, code, obj, content_type="application/json; charset=utf-8"):
        body = obj if isinstance(obj, bytes) else json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def authorized(self):
        return secrets.compare_digest(self.headers.get("Authorization", ""), "Bearer " + TOKEN)

    def do_GET(self):
        if self.path == "/":
            return self.send(200, PAGE.encode(), "text/html; charset=utf-8")
        if self.path != "/api/status":
            return self.send(404, {"error": "Not found"})
        if not self.authorized():
            return self.send(401, {"error": "Enter the correct access token"})
        status = None
        try:
            status = json.loads(STATUS.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            pass
        message = "EA status received" if status else "Waiting for MT5 EA to write its first status. Attach the EA and enable Algo Trading."
        return self.send(200, {"mt5": status, "message": message})

    def do_POST(self):
        if self.path not in ("/api/enable", "/api/disable"):
            return self.send(404, {"error": "Not found"})
        if not self.authorized():
            return self.send(401, {"error": "Enter the correct access token"})
        try:
            COMMON.mkdir(parents=True, exist_ok=True)
            action = "ENABLE" if self.path.endswith("enable") else "DISABLE"
            tmp = COMMAND.with_suffix(".tmp")
            tmp.write_text(action + "\n", encoding="ascii")
            os.replace(tmp, COMMAND)
            return self.send(200, {"message": "Command sent: " + action})
        except OSError as exc:
            return self.send(500, {"error": "Cannot write MT5 command file: " + str(exc)})

if __name__ == "__main__":
    COMMON.mkdir(parents=True, exist_ok=True)
    print("GoldSniper AI bridge is starting.")
    print("MT5 Common Files:", COMMON)
    print("Local address: http://127.0.0.1:8765")
    print("Access token:", TOKEN)
    print("Keep this window open. Bind is localhost-only; use a private Tailscale Serve connection for phone access.")
    ThreadingHTTPServer(("127.0.0.1", 8765), Handler).serve_forever()
