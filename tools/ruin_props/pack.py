import json,subprocess,os,struct,sys
import numpy as np
from PIL import Image
# python3 pack.py MODELS_DIR OUT_DIR GLTFPACK  (MODELS_DIR/<name>/<name>.gltf from Poly Haven)
M=sys.argv[1]+'/'; O=sys.argv[2]+'/'; GP=sys.argv[3]
L=[('concrete_road_barrier_02','barrier',300),('metal_trash_can','trashcan',250),('trashbag','trashbag',180),('old_tyre','tyre',300),('wooden_crate_02','crate',300),('plastic_crate_02','pcrate',350),('Sofa_01','sofa',500),('SchoolDesk_01','schooldesk',450),('metal_office_desk','desk',600),('steel_frame_shelves_01','shelves',500),('old_bed_frame','bed',450),('drawer_cabinet','drawer',350),('wooden_bookshelf_worn','bookshelf',450),('propane_tank','tank',300),('planter_box_01','planter',300),('rusted_wheel_rim_02','rim',300),('covered_car','covered_car',700),('street_lamp_01','lamp',350),('potted_plant_04','pot',300),('metal_office_desk','_x',0)]
L=[x for x in L if x[2]]
# Many texture seams stop these from getting small: let the cut go across them.
SEAMS={'trashcan','trashbag','rim','pot','covered_car','tyre'}
HARD={'desk','drawer','shelves','bookshelf','crate','schooldesk'}
def rd(f):
    b=open(f,'rb').read(); jl=struct.unpack('<I',b[12:16])[0]; j=json.loads(b[20:20+jl]); bn=b[20+jl+8:]
    def acc(i):
        a=j['accessors'][i]; v=j['bufferViews'][a['bufferView']]; n={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4}[a['type']]
        dt={5126:'<f4',5125:'<u4',5123:'<u2',5121:'u1',5120:'i1',5122:'<i2'}[a['componentType']]; o=v.get('byteOffset',0)+a.get('byteOffset',0)
        st=v.get('byteStride',0) or n*np.dtype(dt).itemsize
        r=np.array([np.frombuffer(bn,dt,n,o+k*st) for k in range(a['count'])]); return r.astype(float) if n>1 else r[:,0].astype(int)
    return j,acc
def mt(n):
    T=np.eye(4)
    if 'matrix' in n: return np.array(n['matrix']).reshape(4,4).T
    if 'scale' in n: T=np.diag(list(n['scale'])+[1.])
    if 'rotation' in n:
        x,y,z,w=n['rotation']; R=np.eye(4); R[:3,:3]=[[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]; T=R@T
    if 'translation' in n: A=np.eye(4); A[:3,3]=n['translation']; T=A@T
    return T
C,R_,T=8,4,256
atlas=Image.new('RGB',(C*T,R_*T),(90,85,80))
bin_=b''; views=[]; accs=[]; meshes=[]; nodes=[]
def put(a,ty,ct,tgt):
    global bin_
    while len(bin_)%4: bin_+=b'\0'
    views.append({'buffer':0,'byteOffset':len(bin_),'byteLength':a.nbytes,'target':tgt}); bin_+=a.tobytes()
    d={'bufferView':len(views)-1,'componentType':ct,'count':len(a),'type':ty}
    if ty=='VEC3': d['min']=a.min(0).tolist(); d['max']=a.max(0).tolist()
    accs.append(d); return len(accs)-1
for k,(src,name,want) in enumerate(L):
    g=json.load(open(M+src+'/'+src+'.gltf')); tot=sum(g['accessors'][p['indices']]['count']//3 for m in g['meshes'] for p in m['primitives'])
    subprocess.run([GP,'-i',M+src+'/'+src+'.gltf','-o',O+name+'.glb','-noq','-kn','-km','-si',str(min(1,want/tot)),'-sa','-vpf']+(['-sp'] if name in SEAMS else []),check=True,capture_output=True)
    j,acc=rd(O+name+'.glb'); tiles=[]; V=[];N=[];U=[];I=[];base=0
    def walk(i,P):
        global base
        n=j['nodes'][i]; W=P@mt(n)
        if 'mesh' in n:
            for p in j['meshes'][n['mesh']]['primitives']:
                m=j['materials'][p['material']]; 
                if 'indices' not in p: continue
                a=p['attributes']; v=acc(a['POSITION']); nn=acc(a['NORMAL']); u=acc(a['TEXCOORD_0']); ii=acc(p['indices'])
                bt=m.get('pbrMetallicRoughness',{}).get('baseColorTexture')
                if bt and 'extensions' in bt and 'KHR_texture_transform' in bt['extensions']:
                    x=bt['extensions']['KHR_texture_transform']; u=u*np.array(x.get('scale',[1,1]))+np.array(x.get('offset',[0,0]))
                v=(W@np.c_[v,np.ones(len(v))].T).T[:,:3]; nn=(np.linalg.inv(W[:3,:3]).T@nn.T).T; nn/=np.linalg.norm(nn,axis=1)[:,None]+1e-9
                V.append(v);N.append(nn);U.append(u);I.append(ii+base); base+=len(v)
    for i in j['scenes'][0]['nodes']: walk(i,np.eye(4))
    V=np.concatenate(V);N=np.concatenate(N);U=np.concatenate(U);I=np.concatenate(I)
    out=((U<-.01)|(U>1.01)).any(1).mean(); U=np.where(out>0,U-np.floor(U),U) if out>0 else U
    size=V.max(0)-V.min(0)
    if size.max()>9: V=V*0.1; size=size*.1
    if name=='covered_car' or True:
        c=(V.max(0)+V.min(0))/2; V=V-[c[0],V[:,1].min(),c[2]]
    im=[i['uri'] for i in g['images'] if 'diff' in i['uri'].lower()][0]
    t=Image.open(M+src+'/'+im).convert('RGB').resize((T,T),Image.LANCZOS); cx,cy=k%C,k//C; atlas.paste(t,(cx*T,cy*T))
    # Few triangles leave smooth normals bent over hard edges: use the face's own there.
    V=V[I]; N=N[I]; U=U[I]; I=np.arange(len(I)); fn=np.cross(V[1::3]-V[0::3],V[2::3]-V[0::3]); fn/=np.linalg.norm(fn,axis=1)[:,None]+1e-9; fn=np.repeat(fn,3,0)
    N=np.where(((N*fn).sum(1)<(1.1 if name in HARD else 0.9))[:,None],fn,N)
    if name=='desk':
        # The cut-down top lost its texture seams: lay the plain grey sheet over it.
        H=V[:,1].max(); s=np.repeat((V[:,1].reshape(-1,3).min(1)>H-0.06)&(np.abs(fn[::3,1])>0.8),3); lo=V.min(0); hi=V.max(0)
        U[s]=np.c_[0.03+0.17*(V[s,2]-lo[2])/(hi[2]-lo[2]),0.54+0.42*(V[s,0]-lo[0])/(hi[0]-lo[0])]; print('  top',s.sum()//3, 'of', len(s)//3)
    x,I=np.unique(np.c_[V,N,U].round(5),axis=0,return_inverse=True); I=I.ravel(); V,N,U=x[:,:3],x[:,3:6],x[:,6:]
    e=2/T; U=np.clip(U,e,1-e); U=(U+[cx,cy])/[C,R_]
    pr={'attributes':{'POSITION':put(V.astype('<f4'),'VEC3',5126,34962),'NORMAL':put(N.astype('<f4'),'VEC3',5126,34962),'TEXCOORD_0':put(U.astype('<f4'),'VEC2',5126,34962)},'indices':put(I.astype('<u4'),'SCALAR',5125,34963)}
    meshes.append({'name':name,'primitives':[pr]}); nodes.append({'name':name,'mesh':len(meshes)-1})
    print(name,'tris',len(I)//3,'verts',len(V),'size',size.round(2),'uvout %.2f'%out)
j=json.dumps({'asset':{'version':'2.0'},'buffers':[{'byteLength':len(bin_)}],'bufferViews':views,'accessors':accs,'meshes':meshes,'nodes':nodes,'scenes':[{'nodes':list(range(len(nodes)))}],'scene':0}).encode()
j+=b' '*(-len(j)%4); bin_+=b'\0'*(-len(bin_)%4)
D=O; os.makedirs(D,exist_ok=True)
open(D+'/props.glb','wb').write(struct.pack('<III',0x46546C67,2,28+len(j)+len(bin_))+struct.pack('<II',len(j),0x4E4F534A)+j+struct.pack('<II',len(bin_),0x4E4942)+bin_)
atlas.save(D+'/props.jpg',quality=88)
