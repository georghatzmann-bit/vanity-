"""Moped unter einem Tuch: steht auf den Podesten, solange ein Katalog-Moped noch kein Modell hat ("Demnaechst").
Das Tuch wird mit der Stoff-Simulation von Blender ueber eine grobe Moped-Form gelegt, danach als eine Flaeche gespeichert.
-> wahrzeichen/shop_huelle.glb      Aufruf: python3 blender/wz_shop_huelle.py      (Ursprung = Bodenmitte, Moped schaut nach +Y / im Spiel -Z)"""
import math,sys
import numpy as np
import bpy
from wz_shop_lib import *
def form():
    """grobe Moped-Form als Kollision"""
    C=bpy.ops.mesh
    def fertig(d=.012):
        o=bpy.context.object;m=o.modifiers.new('k','COLLISION');o.collision.thickness_outer=d;o.collision.cloth_friction=14.;return o
    for y in(.62,-.62):C.primitive_cylinder_add(radius=.30,depth=.09,vertices=32,location=(0,y,.30),rotation=(0,math.pi/2,0));fertig()
    for p,s in(((0,.13,.74),(.135,.27,.12)),((0,-.38,.76),(.125,.40,.055)),((0,-.05,.42),(.15,.34,.22)),((0,.56,.80),(.095,.10,.095)),((0,-.88,.66),(.07,.08,.07)),((0,.60,.62),(.08,.32,.05))):
        C.primitive_uv_sphere_add(segments=20,ring_count=12,location=p);bpy.context.object.scale=s;bpy.ops.object.transform_apply(scale=True);fertig()
    C.primitive_cylinder_add(radius=.024,depth=.68,vertices=12,location=(0,.40,.985),rotation=(0,math.pi/2,0));fertig()
    for s in(-1,1):C.primitive_uv_sphere_add(segments=12,ring_count=8,radius=.055,location=(s*.33,.42,1.09));fertig()
    C.primitive_plane_add(size=8,location=(0,0,0));fertig(.008)
def tuch(nx=78,ny=112,bx=2.16,by=3.06,bilder=95):
    bpy.ops.wm.read_factory_settings(use_empty=True);form()
    X=np.linspace(-bx/2,bx/2,nx);Y=np.linspace(-by/2,by/2,ny);V_=[(x,y,1.19+.012*math.sin(5*x+3*y)) for y in Y for x in X];F=[(j*nx+i,j*nx+i+1,(j+1)*nx+i+1,(j+1)*nx+i) for j in range(ny-1) for i in range(nx-1)]
    m=bpy.data.meshes.new('t');m.from_pydata(V_,[],F);o=bpy.data.objects.new('t',m);bpy.context.collection.objects.link(o);c=o.modifiers.new('c','CLOTH');s=c.settings
    s.quality=7;s.mass=.35;s.tension_stiffness=s.compression_stiffness=18;s.shear_stiffness=7;s.bending_stiffness=.35;s.air_damping=1.4;c.collision_settings.distance_min=.012;c.collision_settings.collision_quality=3;c.collision_settings.use_self_collision=True;c.collision_settings.self_distance_min=.010;c.point_cache.frame_end=bilder
    for f in range(1,bilder+1):bpy.context.scene.frame_set(f)
    e=o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh();P=np.array([v.co[:] for v in e.vertices]);U=np.array([(x+bx/2,y+by/2) for y in Y for x in X]);return P,U,np.array(F),nx,ny
def huelle():
    P,U,F,nx,ny=tuch();Q=P.reshape(ny,nx,3).copy()
    for _ in range(2):Q[1:-1,1:-1]=.5*Q[1:-1,1:-1]+.125*(Q[:-2,1:-1]+Q[2:,1:-1]+Q[1:-1,:-2]+Q[1:-1,2:])
    P=Q.reshape(-1,3);P[:,2]=np.maximum(P[:,2],.006);T_=np.concatenate([F[:,[0,1,2]],F[:,[0,2,3]]]);n=np.cross(P[T_[:,1]]-P[T_[:,0]],P[T_[:,2]]-P[T_[:,0]]);N=np.zeros_like(P)
    for k in range(3):np.add.at(N,T_[:,k],n)
    N/=np.linalg.norm(N,axis=1)[:,None]+1e-12;b=Bau((0,0,0));c=srgb('#8f2a1c')
    b.tris(P,N,U,col(c),T_,'stoff')
    print('Tuch: Hoehe %.2f..%.2f  Breite %.2f  Laenge %.2f'%(P[:,2].min(),P[:,2].max(),np.ptp(P[:,0]),np.ptp(P[:,1])));schreibe(b,'shop_huelle')
if __name__=='__main__':huelle()
