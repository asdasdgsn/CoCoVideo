from pathlib import Path
import subprocess,json,sys
import numpy as np
r=Path.cwd();app=Path(sys.argv[1]).resolve()/'Contents/Resources';d=r/'work/corridor-integration/gif-validation';source=d/'source.mov'
def run(args):return subprocess.run(list(map(str,args)),stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True).stdout
for fps in [25,30]:
 c=dict(enabled=True,autoKey=True,key=dict(r=.1,g=.8,b=.2),similarity=.1,softness=.06,protection=1,erosion=3,recovery=1,zones=[],bypassKeying=True,exportFPS=fps,exportAlphaMode='straight',bottomFadeEnabled=False)
 config=d/'export.json';config.write_text(json.dumps(c));out=d/f'gif-{fps}.mov';out.unlink(missing_ok=True)
 run([app/'AIWorker','export',source,config,out,0,app/'ffmpeg'])
 raw=run([app/'ffmpeg','-v','error','-i',out,'-pix_fmt','rgba','-f','rawvideo','-'])
 frames=np.frombuffer(raw,dtype=np.uint8).reshape(-1,48,64,4)
 assert len(frames)==round(.6*fps),(fps,len(frames))
 assert frames[:,0,0,3].max()==0
 assert frames[:,24,32,3].min()>250
 mid=frames[int(.25*fps),24,32,:3];assert mid[1]>100 and mid[0]<20 and mid[2]<20,mid
 assert frames[0,24,32,0]>240 and frames[-1,24,32,2]>240
 print('PASS GIF export',fps,'fps, original colors/alpha, frame order, duration')
