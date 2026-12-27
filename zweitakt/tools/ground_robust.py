"""Verschneiden ohne Absturz. Auf einem anderen Prozessor rundet die letzte Nachkommastelle anders, dann bricht GEOS selten mit einer TopologyException ab
(27.12. im GitHub-Bau: schlitze() in ground_net.py bei 35.56/461.76, hier lief dieselbe Zeile durch). Nur in diesem Fall wird dieselbe Rechnung auf einem
feinen Raster wiederholt (1 Mikrometer, zur Not bis 1 mm), das ist immer loesbar. Ohne Ausnahme bleibt jedes Ergebnis Bit fuer Bit wie vorher.
Einmal importieren genuegt; bake_ground.py tut das vor allen ground_*-Modulen."""
import functools
import numpy as np,shapely
from shapely.errors import GEOSException
from shapely.geometry.base import BaseGeometry
RASTER=(1e-6,1e-5,1e-4,1e-3)
faelle=[]


def _glatt(g):
    def f(a):
        if a is None or a.is_valid or shapely.get_dimensions(a)<2:return a
        o=[p for p in shapely.get_parts(shapely.get_parts(shapely.make_valid(a))) if p.geom_type=='Polygon']      # nur Flaechen, keine Linienreste
        return o[0] if len(o)==1 else shapely.multipolygons(o)
    return f(g) if isinstance(g,BaseGeometry) else [f(a) for a in np.asarray(g,object).ravel()]


def _sicher(alt,name,zwei):
    @functools.wraps(alt)
    def neu(a,*rest,**kw):
        try:return alt(a,*rest,**kw)
        except GEOSException as e:
            if kw.get('grid_size') or zwei and not (rest and isinstance(a,BaseGeometry) and isinstance(rest[0],BaseGeometry)):raise
            erst=e
        for glatt in(False,True):
            for r in RASTER:
                try:
                    k=dict(kw,grid_size=r);g=[_glatt(q) for q in(a,)+rest[:1]] if zwei else [_glatt(a)]
                    o=alt(*g,*rest[1:],**k) if glatt and zwei else alt(g[0],*rest,**k) if glatt else alt(a,*rest,**k)
                    faelle.append((name,r));print(f'    Verschneiden auf Raster {r:g} wiederholt ({name}): {str(erst)[:110]}',flush=True);return o
                except GEOSException:pass
        raise erst
    neu._robust=True
    return neu


def einbauen():
    for n in('difference','intersection','union'):
        if not hasattr(getattr(BaseGeometry,n),'_robust'):setattr(BaseGeometry,n,_sicher(getattr(BaseGeometry,n),n,True))
    if not hasattr(shapely.union_all,'_robust'):shapely.union_all=_sicher(shapely.union_all,'union_all',False)


einbauen()
