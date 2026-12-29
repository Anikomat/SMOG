from http.server import ThreadingHTTPServer,BaseHTTPRequestHandler
from pathlib import Path
import subprocess as sp,threading,time
b=Path(__file__).resolve().parent
page=(b/'maptest.html').read_text().replace('</script>',"""const ping=new XMLHttpRequest;ping.open("POST","/ok",false);ping.send(document.body.textContent.slice(0,70));document.body.textContent='done';</script>""")
class Client(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header('Content-Length',str(len(page)))
        self.send_header('Content-Type','text/html;charset=utf-8')
        self.end_headers()
        self.wfile.write(page.encode())
    def do_POST(self):
        print(self.rfile.read(int(self.headers.get('Content-Length'))))
        self.send_response(200); self.end_headers()
srv=ThreadingHTTPServer(('127.0.0.1',0),Client)
threading.Thread(target=srv.serve_forever,daemon=True).start()
cmd=[r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe','--headless','--disable-extensions','--no-first-run','--no-default-browser-check','--disable-sync','--disable-background-networking','--disable-gpu','--user-data-dir='+str(b/'qa-edge2'),'--dump-dom','http://127.0.0.1:'+str(srv.server_address[1])+'/']
a=time.monotonic()
p=sp.run(cmd,capture_output=True,timeout=60,creationflags=sp.CREATE_NO_WINDOW)
print(p.returncode,p.stdout[:100],p.stderr[:150],round(time.monotonic()-a,2))
time.sleep(8)
