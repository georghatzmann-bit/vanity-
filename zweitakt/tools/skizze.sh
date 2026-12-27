#!/bin/bash
# tools/skizze.sh <ordner von dev/skizze.gd> <bild.jpg> <spalten> [breite hoehe]   malt die Skizzen und legt sie als Streifen zusammen, braucht keinen Render-Platz
D=$(cd "$(dirname "$0")" && pwd); X=${TMPDIR:-/tmp}/zt_skizze_$(stat -c %Y "$D/skizze.c"); [ -x "$X" ] || { gcc -O2 -o "$X.$$" "$D/skizze.c" -lm && mv "$X.$$" "$X"; } || exit 1
W=${4:-384}; H=${5:-400}; "$X" "$1" $W $H && python3 -I - "$1" "$2" "$3" <<'P'
import sys,glob
from PIL import Image
f=sorted(glob.glob(sys.argv[1]+'/*.ppm')); s=min(int(sys.argv[3]),len(f)); b=[Image.open(x) for x in f]; w,h=b[0].size; o=Image.new('RGB',(w*s,h*((len(b)+s-1)//s)))
for i,x in enumerate(b): o.paste(x,(i%s*w,i//s*h))
o.save(sys.argv[2],quality=88); print('BILD',sys.argv[2],o.size)
P
rm -f "$1"/*.ppm "$1"/*.sz "$1"/*.netz
