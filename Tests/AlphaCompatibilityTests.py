"""Exercise both real encoders; assert partial-alpha RGB matches the Jianying workaround."""
from pathlib import Path
import json,subprocess,tempfile,sys
import numpy as np
app=Path(sys.argv[1]).resolve()/'Contents/Resources'
f=app/'ffmpeg'
def run(args,**kw):return subprocess.run(list(map(str,args)),check=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE,**kw).stdout
with tempfile.TemporaryDirectory() as temp:
 d=Path(temp);source=d/'source.mov'
 run([f,'-v','error','-f','lavfi','-i','color=c=0x80a0c0:s=128x128:r=25:d=0.12','-c:v','prores_ks','-profile:v','4','-y',source])
 def decode(path):return np.frombuffer(run([f,'-v','error','-i',path,'-frames:v','1','-pix_fmt','rgba','-f','rawvideo','-']),dtype=np.uint8).reshape(128,128,4).astype(float)
 pairs={}
 for mode in ['straight','premultiplied']:
  c=dict(enabled=False,autoKey=False,key=dict(r=.1,g=.8,b=.2),similarity=.1,softness=.06,protection=1,erosion=3,recovery=1,zones=[],clipStart=1,clipEnd=2,exportFPS=25,exportAlphaMode=mode,bottomFadeEnabled=True,bottomFadeStart=.2,bottomFadeEnd=.9)
  config=d/(mode+'.json');config.write_text(json.dumps(c))
  out=d/('native-'+mode+'.mov')
  run([app/'AIWorker','export',source,config,out,'0',f]);pairs['native',mode]=decode(out)
  rgba=np.empty((128,128,4),dtype=np.uint8);rgba[:]=[128,160,192,128]
  out=d/('corridor-'+mode+'.mov')
  run([app/'CorridorEncoder','encode',source,out,128,128,25,'prores',0,mode],input=rgba.tobytes()*3)
  pairs['corridor',mode]=decode(out)
 for engine in ['native','corridor']:
  a,b=pairs[engine,'straight'],pairs[engine,'premultiplied'];mask=(a[:,:,3]>25)&(a[:,:,3]<230)
  assert mask.any()
  assert abs(a[:,:,3]-b[:,:,3]).max()<=1,(engine,'alpha changed')
  error=abs(a[:,:,:3]*a[:,:,3,None]/255-b[:,:,:3])[mask].mean()
  assert error<3,(engine,error)
  print('PASS',engine,'premultiplied RGB error',round(error,3),'Alpha preserved')
