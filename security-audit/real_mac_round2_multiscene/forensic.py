from PIL import Image, ImageFont, ImageDraw, ImageFilter
import numpy as np, struct, zlib, json, os, itertools, statistics
from pathlib import Path
ROOT=Path('/tmp/niuma_codex_round2'); OUT=Path('outputs'); OUT.mkdir(exist_ok=True)
fonts=['/System/Library/Fonts/SFNS.ttf','~/Library/Fonts/SourceHanSans-VF.otf.ttc','/System/Library/Fonts/Helvetica.ttc']
fonts=[f for f in fonts if os.path.exists(f)]

def chunks(path):
 b=Path(path).read_bytes(); pos=8; out=[]
 while pos+8<=len(b):
  n=struct.unpack('>I',b[pos:pos+4])[0]; typ=b[pos+4:pos+8].decode('latin1'); dat=b[pos+8:pos+8+n]; out.append((typ,n,zlib.crc32(typ.encode()+dat)&0xffffffff==struct.unpack('>I',b[pos+8+n:pos+12+n])[0])); pos+=12+n
 return out

def region(a,b,c):
 d=np.max(np.stack([a,b,c]),axis=0)-np.min(np.stack([a,b,c]),axis=0)
 m=np.max(d,axis=2)>3
 ys,xs=np.where(m)
 # use connected-ish bbox but remove outer edges by requiring > 2 differing peers? 
 return (int(xs.min()),int(ys.min()),int(xs.max()),int(ys.max()),int(m.sum()))

def render(text,fontpath,size,w,h,ink=(0,0,0),xy=(0,0)):
 im=Image.new('L',(w,h),255); d=ImageDraw.Draw(im)
 try: f=ImageFont.truetype(fontpath,size)
 except: return np.array(im)
 d.text(xy,text,font=f,fill=0,stroke_width=0)
 return np.array(im)

def fit_score(obs, pred):
 # normalized RMSE plus correlation, grayscale
 o=obs.astype(float); p=pred.astype(float)
 return float(np.mean(np.abs(o-p))), float(np.sqrt(np.mean((o-p)**2)))

def search(name, box):
 paths=[ROOT/f'{name}_{i}.png' for i in range(1,4)]
 ims=[np.array(Image.open(p).convert('RGB')) for p in paths]
 x0,y0,x1,y1=box; w=x1-x0+1; h=y1-y0+1
 rows=[]
 for idx,im in enumerate(ims,1):
  obs=np.mean(im[y0:y1+1,x0:x1+1],axis=2)
  # background median around region, retain color by grayscale conversion
  for alg in ['direct','box2','box3','box4','box5','box6','box7','box8','blur1','blur2','blur3']:
   for fp in fonts:
    for size in range(7,17):
     for n in range(1000):
      text=str(n)
      # render on wider canvas, crop to bbox by trying x offset; center baseline heuristically
      canv=Image.new('L',(w,h),255); d=ImageDraw.Draw(canv)
      f=ImageFont.truetype(fp,size)
      # try x offsets and y offsets; number should occupy interior
      for xx in [0,1,2,3,4]:
       for yy in range(-4,4):
        c=Image.new('L',(w,h),255); ImageDraw.Draw(c).text((xx,yy),text,font=f,fill=0)
        if alg=='direct': t=c
        else:
         if alg.startswith('box'):
          k=int(alg[3:]); small=c.resize((max(1,w//k),max(1,h//k)),Image.Resampling.BOX); t=small.resize((w,h),Image.Resampling.NEAREST)
         else: t=c.filter(ImageFilter.GaussianBlur(float(alg[4:])))
        pred=np.array(t)
        mae,rmse=fit_score(obs,pred)
        rows.append((mae,rmse,n,fp,size,alg,xx,yy))
  rows.sort(key=lambda x:x[0]); return rows[:5]

def analyze():
 report={'files':{},'groups':{}}
 for p in sorted(ROOT.glob('*.png')):
  im=Image.open(p); report['files'][p.name]={'size':im.size,'mode':im.mode,'info':dict(im.info),'chunks':chunks(p),'alpha': 'A' in im.getbands(),'bytes':p.stat().st_size}
 for name,box in [('wx',(65,4,160,20)),('doc',(600,5,690,32))]:
  ps=[np.array(Image.open(ROOT/f'{name}_{i}.png').convert('RGB')) for i in range(1,4)]
  report['groups'][name]={'box':box,'diff_bbox':region(*ps)}
  # use cheaper search with templates only and candidate transform; 1000*fonts*10*11*offset too heavy but manageable optimize below
  results={}
  x0,y0,x1,y1=box; w=x1-x0+1; h=y1-y0+1
  for idx,im in enumerate(ps,1):
   obs=np.mean(im[y0:y1+1,x0:x1+1],axis=2); rows=[]
   for fp in fonts:
    for size in range(8,14):
     f=ImageFont.truetype(fp,size)
     for n in range(1000):
      c=Image.new('L',(w,h),255); ImageDraw.Draw(c).text((1,0),str(n),font=f,fill=0)
      variants=[('direct',c)]
      for k in [2,3,4,5,6,7,8]: variants.append((f'box{k}',c.resize((max(1,w//k),max(1,h//k)),Image.Resampling.BOX).resize((w,h),Image.Resampling.NEAREST)))
      for k in [1,2,3]: variants.append((f'blur{k}',c.filter(ImageFilter.GaussianBlur(float(k)))))
      scores=[(float(np.mean(np.abs(obs-np.array(t)))),alg) for alg,t in variants]
      best,alg=min(scores)
      rows.append((best,n,Path(fp).name,size,(alg,1,0)))
   rows.sort(key=lambda z:z[0]); results[f'{name}_{idx}']=rows[:5]
  report['groups'][name]['top5']=results
 return report
if __name__=='__main__':
 r=analyze(); Path('outputs/forensic_results.json').write_text(json.dumps(r,ensure_ascii=False,indent=2)); print(json.dumps(r,ensure_ascii=False,indent=2))
