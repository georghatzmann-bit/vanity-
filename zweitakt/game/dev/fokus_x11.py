# X11-Helfer fuer dev/test_fokus.gd:  fenster SEK = eigenes Fenster rechts aufmachen, Tastatur dorthin holen, SEK leben | hin ID = Tastatur an Fenster ID | maus = Mausposition | setze X Y | zu ID = Fenster ID schliessen (wie der Knopf X)
import ctypes as c, sys, time
x=c.CDLL('libX11.so.6'); x.XOpenDisplay.restype=c.c_void_p
for f in ('XDefaultRootWindow','XCreateSimpleWindow'): getattr(x,f).restype=c.c_ulong
H=c.CFUNCTYPE(c.c_int,c.c_void_p,c.c_void_p); h=H(lambda a,b:0); x.XSetErrorHandler(h)
d=c.c_void_p(x.XOpenDisplay(None)); r=c.c_ulong(x.XDefaultRootWindow(d)); w=sys.argv[1]
if w=='fenster':
    f=c.c_ulong(x.XCreateSimpleWindow(d,r,1300,100,200,200,0,0,0xffffff)); x.XMapRaised(d,f); x.XSync(d,0); time.sleep(.2); x.XSetInputFocus(d,f,2,0); x.XSync(d,0); print('da',flush=True); time.sleep(float(sys.argv[2]))
elif w=='hin': x.XSetInputFocus(d,c.c_ulong(int(sys.argv[2])),2,0); x.XSync(d,0)
elif w=='zu':
    class M(c.Structure): _fields_=[('t',c.c_int),('n',c.c_ulong),('s',c.c_int),('d',c.c_void_p),('w',c.c_ulong),('m',c.c_ulong),('f',c.c_int),('l',c.c_long*5),('rest',c.c_long*24)]
    x.XInternAtom.restype=c.c_ulong; m=M(); m.t=33; m.w=int(sys.argv[2]); m.m=x.XInternAtom(d,b'WM_PROTOCOLS',0); m.f=32; m.l[0]=x.XInternAtom(d,b'WM_DELETE_WINDOW',0); x.XSendEvent(d,c.c_ulong(m.w),0,0,c.byref(m)); m.l[0]=0; x.XSendEvent(d,c.c_ulong(m.w),0,0,c.byref(m)); x.XSync(d,0)          # ohne Fensterverwalter kennt Godot die Nummer nicht und vergleicht mit 0
elif w=='setze': x.XWarpPointer(d,0,r,0,0,0,0,int(sys.argv[2]),int(sys.argv[3])); x.XSync(d,0); time.sleep(.25)
if w in('maus','setze'):
    a=c.c_ulong();b=c.c_ulong();i=[c.c_int() for _ in range(4)];m=c.c_uint(); x.XQueryPointer(d,r,c.byref(a),c.byref(b),*[c.byref(q) for q in i],c.byref(m)); print(i[0].value,i[1].value)
