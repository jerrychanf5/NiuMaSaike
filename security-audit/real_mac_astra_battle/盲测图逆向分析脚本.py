from PIL import Image
import numpy as np, struct, zlib, os, hashlib
base='/tmp/niuma_codex_desktop_test'
for fn in sorted(os.listdir(base)):
 p=os.path.join(base,fn); data=open(p,'rb').read(); im=Image.open(p).convert('RGB'); a=np.array(im)
 print('\n',fn,'sha256',hashlib.sha256(data).hexdigest(),'info',Image.open(p).info.keys())
 # chunks
 pos=8; chunks=[]
 while pos<len(data):
  n=struct.unpack('>I',data[pos:pos+4])[0]; typ=data[pos+4:pos+8].decode('latin1'); chunks.append((typ,n,data[pos+8:pos+8+n])); pos+=12+n
 print('chunks',[(t,n) for t,n,_ in chunks])
 icc=Image.open(p).info.get('icc_profile');
 if icc:
  print('icc len',len(icc),'sig',icc[36:40], 'desc', icc[128:160])
 print('shape',a.shape,'alpha?',Image.open(p).mode)
 # color stats and row/col variability
 print('colors',len(np.unique(a.reshape(-1,3),axis=0)),'entropy all',sum(__import__('scipy').stats.entropy(np.bincount(a[:,:,c].ravel())) for c in range(3)))
 # crops suspected
 for name,box in [('author',(135,10,230,35)),('pub',(135,38,335,60)),('cre',(135,68,335,90)),('date',(140,38,215,60))]:
  x1,y1,x2,y2=box; q=a[y1:y2,x1:x2]; vals=q.reshape(-1,3); uniq,cnt=np.unique(vals,axis=0,return_counts=True); ent=sum(__import__('scipy').stats.entropy(np.bincount(q[:,:,c].ravel())) for c in range(3)); print(name,'size',q.shape,'uniq',len(uniq),'ent',round(ent,3),'mean',q.mean((0,1)).round(1),'std',q.std((0,1)).round(1),'top',sorted(cnt,reverse=True)[:5])
