#!/usr/bin/env python3
"""Nur fuers Netzlabor: ein Heimrouter, der Freigaben auf Zuruf macht (UPnP IGD, das Noetigste). Laeuft im Namensraum des Routers.
   python3 dev/netz_igd.py LAN-ADRESSE INTERNET-ADRESSE [LAN-Karte] [Internet-Karte]"""
import http.server, re, socket, struct, subprocess as sp, sys, threading
LAN, WAN = sys.argv[1], sys.argv[2]; L = sys.argv[3] if len(sys.argv) > 3 else 'l0'; W = sys.argv[4] if len(sys.argv) > 4 else 'w0'
D = 'urn:schemas-upnp-org:device:'; T = 'urn:schemas-upnp-org:service:WANIPConnection:1'; C = 'urn:schemas-upnp-org:service:WANCommonInterfaceConfig:1'
def dienst(t, i, p): return '<service><serviceType>%s</serviceType><serviceId>urn:upnp-org:serviceId:%s</serviceId><SCPDURL>/%s.xml</SCPDURL><controlURL>/%s</controlURL><eventSubURL>/e%s</eventSubURL></service>' % (t, i, p, p, p)
def geraet(a, name, innen): return '<device><deviceType>%s%s:1</deviceType><friendlyName>%s</friendlyName><manufacturer>Labor</manufacturer><modelName>Labor</modelName><UDN>uuid:zt-%s</UDN>%s</device>' % (D, a, name, a, innen)
XML = '<?xml version="1.0"?><root xmlns="urn:schemas-upnp-org:device-1-0"><specVersion><major>1</major><minor>0</minor></specVersion><URLBase>http://%s:5000</URLBase>' % LAN + geraet('InternetGatewayDevice', 'Laborrouter', '<deviceList>' + geraet('WANDevice', 'WAN', '<serviceList>' + dienst(C, 'WANCommonIFC1', 'cic') + '</serviceList><deviceList>' + geraet('WANConnectionDevice', 'Verbindung', '<serviceList>' + dienst(T, 'WANIPConn1', 'ip') + '</serviceList>') + '</deviceList>') + '</deviceList>') + '</root>'
offen = {}
def regel(was, port, ziel):
    for r in ('-t nat %s PREROUTING -i %s -p udp --dport %s -j DNAT --to-destination %s' % (was, W, port, ziel), '%s FORWARD -i %s -p udp -d %s --dport %s -j ACCEPT' % (was, W, *ziel.split(':'))): sp.run('iptables ' + r, shell=True)
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'
    def log_message(s, *a): pass
    def raus(s, t, c=200, art='text/xml; charset="utf-8"'): b = t.encode(); s.send_response(c); s.send_header('Content-Type', art); s.send_header('Content-Length', str(len(b))); s.send_header('Connection', 'close'); s.end_headers(); s.wfile.write(b); s.close_connection = True
    def do_GET(s): s.raus(XML)
    def do_POST(s):
        b = s.rfile.read(int(s.headers.get('Content-Length', 0))).decode(); a = s.headers.get('SOAPAction', '').strip('"'); t, _, n = a.partition('#'); f = lambda k: (re.search('<%s[^>]*>([^<]*)<' % k, b) or [0, ''])[1]; e = ''
        if n == 'GetStatusInfo': e = '<NewConnectionStatus>Connected</NewConnectionStatus><NewLastConnectionError>ERROR_NONE</NewLastConnectionError><NewUptime>1000</NewUptime>'
        elif n == 'GetExternalIPAddress': e = '<NewExternalIPAddress>%s</NewExternalIPAddress>' % WAN
        elif n == 'AddPortMapping':
            p, z = f('NewExternalPort'), '%s:%s' % (f('NewInternalClient'), f('NewInternalPort'))
            if offen.get(p) not in (None, z): s.raus('<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring><detail><UPnPError xmlns="urn:schemas-upnp-org:control-1-0"><errorCode>718</errorCode></UPnPError></detail></s:Fault></s:Body></s:Envelope>', 500); return
            if p not in offen: offen[p] = z; regel('-A', p, z); print('offen', p, z, flush=True)
        elif n == 'DeletePortMapping':
            p = f('NewExternalPort')
            if p in offen: regel('-D', p, offen.pop(p)); print('zu', p, flush=True)
        s.raus('<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:%sResponse xmlns:u="%s">%s</u:%sResponse></s:Body></s:Envelope>' % (n, t, e, n))
def suche():
    u = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); u.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1); u.bind(('', 1900)); u.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, struct.pack('4s4s', socket.inet_aton('239.255.255.250'), socket.inet_aton(LAN)))
    while True:
        b, von = u.recvfrom(2048); m = re.search(rb'(?im)^ST: *(.*?)\r?$', b)
        if b.startswith(b'M-SEARCH') and m and (b'InternetGatewayDevice' in m[1] or m[1] in (b'ssdp:all', b'upnp:rootdevice')):
            u.sendto(('HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=120\r\nEXT:\r\nLOCATION: http://%s:5000/geraet.xml\r\nSERVER: Labor/1 UPnP/1.0 Labor/1\r\nST: %s\r\nUSN: uuid:zt-InternetGatewayDevice::%s\r\n\r\n' % (LAN, m[1].decode(), m[1].decode())).encode(), von)
threading.Thread(target=suche, daemon=True).start(); srv = http.server.ThreadingHTTPServer((LAN, 5000), H); print('bereit', flush=True); srv.serve_forever()
