"""Native 4K shared forest surface maps for Blender and Godot.
No third-party inputs. Stripe evaluation bounds peak memory; no upsampling.
R=relative pigment, G=roughness, B=surface detail. RGB normals are OpenGL.
"""
import hashlib,json,os,pathlib,sys
import numpy as np
from PIL import Image
TAU=2*np.pi
def fields(kind,x,y):
    if kind=="leaf":
        across=np.abs(x-.5)
        mid=np.exp(-((x-.5)/.016)**2)*np.sin(np.pi*y)**2
        vein=np.exp(-(np.sin(TAU*(6*y-4*across))/.19)**2)*np.sin(np.pi*y)**2
        grain=.5+.5*np.sin(TAU*(73*x+19*y)+.6*np.sin(TAU*7*y))
        pores=(.5+.5*np.cos(TAU*127*x)*np.sin(TAU*109*y))**4
        h=.5+.11*mid+.045*vein+.009*grain-.008*pores
        pigment=.80+.14*mid+.075*vein+.055*grain-.025*pores
        rough=.76-.13*mid-.06*vein+.08*pores
        detail=np.clip(mid*.45+vein*.45+pores*.1,0,1)
    else:
        warp=.28*np.sin(TAU*(3*x+2*y))+.13*np.sin(TAU*(9*x-5*y))
        flow=np.sin(TAU*(17*x+5*y)+warp*5)
        capillary=np.sin(TAU*(59*x-31*y)+warp*8)*np.cos(TAU*(13*x+29*y))
        bubbles=(.5+.5*np.sin(TAU*43*x+warp)*np.cos(TAU*37*y))**5
        h=.5+.045*flow+.012*capillary+.009*bubbles
        pigment=.79+.12*flow+.055*capillary+.045*bubbles
        rough=.19+.07*flow+.035*capillary+.12*bubbles
        detail=np.clip(.5+.32*flow+.15*capillary+.1*bubbles,0,1)
    return h,pigment,rough,detail

def bake(dest,edge):
    assert edge in (1024,2048,3072,4096)
    axis=np.arange(edge,dtype=np.float32)/edge
    x=axis[None,:]
    files=[]
    def rgb(a):return np.clip(np.rint(a*255),0,255).astype(np.uint8)
    for kind in ("leaf","water"):
        packed=np.empty((edge,edge,3),np.uint8)
        normals=np.empty_like(packed)
        for start in range(0,edge,64):
            end=min(start+64,edge)
            y=axis[start:end,None]
            h,p,r,d=fields(kind,x,y)
            dx=(np.roll(h,-1,axis=1)-np.roll(h,1,axis=1))*edge/2
            prev=fields(kind,x,((np.arange(start,end)-1)%edge).astype(np.float32)[:,None]/edge)[0]
            nxt=fields(kind,x,((np.arange(start,end)+1)%edge).astype(np.float32)[:,None]/edge)[0]
            dy=(nxt-prev)*edge/2
            strength=.025 if kind=="leaf" else .018
            nx=-dx*strength;ny=-dy*strength
            length=np.sqrt(nx*nx+ny*ny+1)
            normals[start:end]=rgb(np.stack((nx/length,ny/length,1/length),axis=-1)*.5+.5)
            packed[start:end]=rgb(np.stack((p,r,d),axis=-1))
        for role,arr in (("surface",packed),("normal",normals)):
            path=dest/(kind+"_"+role+".png")
            Image.fromarray(arr,"RGB").save(path,optimize=True)
            with Image.open(path) as image:assert image.size==(edge,edge)
            files.append({"file":path.name,"edge":edge,"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"bytes":path.stat().st_size})
    (dest/"manifest.json").write_text(json.dumps({"source":"original Kindria procedural materials","resolution":edge,"files":files,"art_approved":False},indent=2)+"\n")
    print("KINDRIA_A43_SURFACES_PASS maps=4 edge="+str(edge),flush=True)
if __name__=="__main__":
    dest=pathlib.Path(sys.argv[1]);dest.mkdir(parents=True,exist_ok=True)
    bake(dest,int(os.environ.get("KINDRIA_WOODS_TEXTURE_EDGE","4096")))
