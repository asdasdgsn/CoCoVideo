from pathlib import Path
import subprocess,json,sys,tempfile
from PIL import Image,ImageDraw
import numpy as np
repo=Path(__file__).resolve().parents[1]
app=Path(sys.argv[1]).resolve()/'Contents/Resources'
def run(args):return subprocess.run(list(map(str,args)),stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True).stdout
with tempfile.TemporaryDirectory(prefix='cocovideo-gif-test-') as temp:
 d=Path(temp);source=d/'source.mov'
 frames=[]
 for color in [(255,0,0,255),(0,128,0,255),(0,0,255,255)]:
  frame=Image.new('RGBA',(64,48),(0,0,0,0))
  ImageDraw.Draw(frame).rectangle((16,8,48,40),fill=color)
  frames.append(frame)
 gif=d/'source.gif'
 frames[0].save(gif,save_all=True,append_images=frames[1:],duration=[100,300,200],loop=0,disposal=2)
 # Exercise the real production conversion arguments, not a duplicate FFmpeg recipe.
 harness=d/'gif-import-tests'
 run(['xcrun','swiftc',repo/'GIFImport.swift',repo/'Tests/GIFImportTests.swift','-o',harness])
 print(run([harness,app/'ffmpeg',gif,source]).decode().strip())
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
