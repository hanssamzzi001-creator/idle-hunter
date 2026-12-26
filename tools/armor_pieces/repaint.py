from PIL import Image
import numpy as np
SF="/tmp/dl/sf/x/Sci-fi Soldiers 2/"
def load(p,n=1024): return np.asarray(Image.open(p).convert('RGB').resize((n,n),Image.LANCZOS)).astype(np.float32)/255
def save(a,p): Image.fromarray((np.clip(a,0,1)*255).astype(np.uint8)).save(p)
def lum(a): return a[...,0]*0.3+a[...,1]*0.59+a[...,2]*0.11
mil=load(SF+"MilitarySkin_Albedo.tga"); fed=load(SF+"FederalSoldierSkin_Albedo.tga")
# C: hazard yellow plates on black, brightened.
yel=(mil[...,0]>mil[...,2]*1.6)&(mil[...,0]>0.12)
l=lum(mil)
c=np.where(yel[...,None], np.array([0.78,0.66,0.12])*(0.55+2.2*l)[...,None], np.array([0.2,0.22,0.15])*(0.8+3*l)[...,None])
save(c,"/tmp/tx/sf_c.png")
# SSS legs: gold plates on black.
g=np.where(yel[...,None], np.array([0.72,0.5,0.18])*(0.5+1.6*l)[...,None], np.array([0.17,0.17,0.2])*(0.8+3*l)[...,None])
save(g,"/tmp/tx/sf_sss.png")
# S: blue -> white plates, brown -> dark red.
blue=(fed[...,2]>fed[...,0]*1.3)&(fed[...,2]>0.25)&~((fed[...,1]>0.45)&(fed[...,2]>0.45)&(fed[...,0]>0.35))
lf=lum(fed)
s=np.where(blue[...,None], np.array([0.92,0.92,0.94])*(0.75+0.6*lf)[...,None], np.array([0.36,0.37,0.4])*(0.7+1.5*lf)[...,None])
save(s,"/tmp/tx/sf_s.png")
oc=load("/tmp/dl2/Octaminator_0/1C.png")
red=(oc[...,0]>oc[...,1]*1.6)&(oc[...,0]>0.3)
lo=lum(oc)
# S shoulders: white with red.
w=np.where(red[...,None], np.array([0.62,0.08,0.07])*(0.6+0.8*oc[...,0])[...,None], np.array([0.92,0.92,0.94])*(0.35+0.65*lo)[...,None])
save(w,"/tmp/tx/octa_s.png")
# SSS: black gunmetal shell with gold where it was red.
k=np.where(red[...,None], np.array([0.85,0.64,0.26])*(0.6+0.6*oc[...,0])[...,None], np.array([0.3,0.32,0.37])*(0.35+0.65*lo)[...,None])
save(k,"/tmp/tx/octa_sss.png")
