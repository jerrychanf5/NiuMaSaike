from PIL import Image,ImageFont,ImageDraw,ImageFilter
import numpy as np, json, statistics, time
from pathlib import Path
ROOT=Path('/tmp/niuma_codex_round2'); OUT=Path('outputs'); OUT.mkdir(exist_ok=True)
# exact boxes selected from block edges by row/column runs
BOX={'wx_1':(68,5,159,19),'wx_2':(68,5,120,19),'wx_3':(68,4,160,20),
     'doc_1':(608,7,676,30),'doc_2':(608,7,692,30),'doc_3':(608,7,640,29)}
FONTS={'SF Pro':'/System/Library/Fonts/SFNS.ttf','PingFang SC':'~/Library/Fonts/SourceHanSans-VF.otf.ttc'}
# grayscale, normalize observed into [0,255]
def render_templates(w,h,fontpath,size):
 f=ImageFont.truetype(fontpath,size); out=[]
 for n in range(1000):
  im=Image.new('L',(w,h),255); ImageDraw.Draw(im).text((1,0),str(n),font=f,fill=0)
  a=np.asarray(im,dtype=np.float32)
  out.append(a)
 return np.stack(out)
def variants(t,k):
 h,w=t.shape[-2:]
 small=t.reshape(-1,h,w)
 # nearest block pixelation
 s=np.empty_like(small)
 for j in range(len(small)):
  z=Image.fromarray(small[j].astype('uint8')).resize((max(1,w//k),max(1,h//k)),Image.Resampling.BOX).resize((w,h),Image.Resampling.NEAREST)
  s[j]=np.asarray(z)
 return s
res={}
for key,box in BOX.items():
 x0,y0,x1,y1=box; w=x1-x0+1; h=y1-y0+1; obs=np.asarray(Image.open(ROOT/(key+'.png')).convert('L'),dtype=np.float32)[y0:y1+1,x0:x1+1]
 # robust score uses only dark/colored mask area, with full crop retained for size information
 allrows=[]
 for fname,fp in FONTS.items():
  for size in range(8,15):
   t=render_templates(w,h,fp,size)
   for alg in ['direct','box3','box4','box5','box6','box8']:
    q=t if alg=='direct' else variants(t,int(alg[3:]))
    mae=np.mean(np.abs(q-obs),axis=(1,2))
    for n,v in enumerate(mae): allrows.append((float(v),n,fname,size,alg))
 allrows.sort(key=lambda z:z[0]); vals=np.array([x[0] for x in allrows]); med=float(np.median(vals)); best=allrows[0][0]
 res[key]={'box':box,'shape':[h,w],'best':best,'median':med,'ratio_best_over_median':best/med,'top5':allrows[:5], 'top5_ratio_to_median':[x[0]/med for x in allrows[:5]]}
print(json.dumps(res,ensure_ascii=False,indent=2)); (OUT/'vector_match.json').write_text(json.dumps(res,ensure_ascii=False,indent=2))
