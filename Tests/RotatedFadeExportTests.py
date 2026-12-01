"""Compare actual native and Corridor encoders against analytical rotated alpha."""
from pathlib import Path
import sys, tempfile, json, subprocess
import numpy as np
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from CorridorBridge import finish_frame
resources=Path(sys.argv[1]).resolve()/'Contents/Resources'
f=resources/'ffmpeg'
def run(args,**kw):
 return subprocess.run(list(map(str,args)),check=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE,**kw).stdout
with tempfile.TemporaryDirectory() as temp:
 d=Path(temp); w,h=128,64; source=d/'source.mov'
 run([f,'-v','error','-f','lavfi','-i',f'color=c=0x80a0c0:s={w}x{h}:r=25:d=0.12','-c:v','prores_ks','-profile:v','4','-y',source])
 for angle in [0,45,90,-90,180]:
  c=dict(enabled=False,autoKey=False,key=dict(r=.1,g=.8,b=.2),similarity=.1,softness=.06,protection=1,erosion=3,recovery=1,zones=[],clipStart=1,clipEnd=2,exportFPS=25,exportAlphaMode='straight',bottomFadeEnabled=True,bottomFadeStart=.2,bottomFadeEnd=.8,bottomFadeAngle=angle)
  config=d/'config.json';config.write_text(json.dumps(c))
  yy,xx=np.mgrid[:h,:w]; theta=np.deg2rad(angle); nx,ny=-np.sin(theta),np.cos(theta)
  position=.5+(nx*((xx+.5)/w-.5)*w+ny*((yy+.5)/h-.5)*h)/(abs(nx)*w+abs(ny)*h)
  t=np.clip((position-.2)/.6,0,1); expected=(1-t*t*(3-2*t))*255
  rgba=finish_frame(np.ones((h,w,3))*.5,np.ones((h,w,3))*.5,np.ones((h,w)),c)
  for engine in ['native','corridor']:
   out=d/(engine+str(angle)+'.mov')
   if engine=='native':run([resources/'AIWorker','export',source,config,out,0,f])
   else:run([resources/'CorridorEncoder','encode',source,out,w,h,25,'prores',0,'straight'],input=rgba.tobytes()*3)
   decoded=np.frombuffer(run([f,'-v','error','-i',out,'-frames:v','1','-pix_fmt','rgba','-f','rawvideo','-']),np.uint8).reshape(h,w,4)
   error=np.abs(decoded[:,:,3].astype(float)-expected).max()
   assert error<2.1,(engine,angle,error)
   print('PASS',engine,'angle',angle,'alpha max error',round(error,3))
