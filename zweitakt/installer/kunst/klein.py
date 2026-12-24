"""Kleine Dateien fuer den Launcher packen: LZMA ohne Kopf, davor rohe Groesse und Kennwerte. Auspacken: setup/Vorrat.cs"""
import lzma, struct
def packe(roh, lc=3, lp=0, pb=2):
    d = lzma.compress(roh, lzma.FORMAT_RAW, filters=[dict(id=lzma.FILTER_LZMA1, dict_size=max(4096, len(roh)), lc=lc, lp=lp, pb=pb, preset=9 | lzma.PRESET_EXTREME)]); return struct.pack("<2i", len(roh), 1 + (pb * 5 + lp) * 9 + lc) + d
