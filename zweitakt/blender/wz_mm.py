"""Goldenes Doppelbogen-M als Flaeche (shapely)."""
import numpy as np
from shapely.geometry import Polygon
from shapely.ops import unary_union
def bogen_m(h=1.,n=40):
    """Hoehe h, unten auf z=0, mittig um x=0. Zwei schlanke Boegen, unten breiter, oben spitz-rund."""
    def bg(cx):
        t=np.linspace(-1,1,n*2+1);f=lambda w,p,H:np.c_[cx+np.sign(t)*w*np.abs(t)**p,H*(1-np.abs(t)**2.35)]
        # aussen: Halbbreite .300, innen .165 ; parametrisch ueber Hoehe
        y=np.linspace(0,1,n);ho=1.0;hi=.915
        wo=lambda q:.285*np.clip(1-(q/ho)**2.6,0,1)**.62;wi=lambda q:.170*np.clip(1-(q/hi)**2.1,0,1)**.66
        yo=ho*np.sin(y*np.pi/2);yi=hi*np.sin(y*np.pi/2);o=np.r_[np.c_[cx+wo(yo),yo],np.c_[cx-wo(yo),yo][::-1]];i=np.r_[np.c_[cx+wi(yi),yi],np.c_[cx-wi(yi),yi][::-1]]
        return Polygon(o).buffer(0).difference(Polygon(np.r_[[(cx+.170,-.05)],i,[(cx-.170,-.05)]]).buffer(0))
    a=bg(-.2275);b=bg(.2275)
    # Mitte endet hoeher (Innenschenkel kuerzer)
    from shapely.geometry import box
    q=unary_union([a,b]);cut=box(-.0855,-.1,.0855,.0);q=q.difference(cut).buffer(.004).buffer(-.004)
    from shapely.affinity import scale
    return scale(q,h*1.14,h,origin=(0,0))
