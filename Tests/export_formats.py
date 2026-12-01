"""Native decode checks for HEVC alpha and 25/30 fps; requires Pillow."""
import subprocess,json,pathlib,sys,tempfile
from PIL import Image,ImageDraw
app=pathlib.Path(sys.argv[1]).resolve()/'Contents/Resources'
def run(args):
 r=subprocess.run(list(map(str,args)),capture_output=True,text=True)
 assert r.returncode==0,r.stderr
 return r.stdout
with tempfile.TemporaryDirectory() as tmp:
 p=pathlib.Path(tmp)
 run(['xcrun','swiftc','-parse-as-library',pathlib.Path(__file__).with_name('ExportInspect.swift'),'-o',p/'inspect'])
 im=Image.new('RGB',(320,240),(26,204,51));ImageDraw.Draw(im).rectangle((80,0,240,239),fill=(230,60,25));im.save(p/'input.png')
 run([app/'ffmpeg','-v','error','-loop','1','-framerate','24','-i',p/'input.png','-f','lavfi','-i','sine=frequency=440:sample_rate=48000','-t','1','-c:v','prores_ks','-profile:v','4','-c:a','pcm_s16le','-y',p/'input.mov'])
 c=dict(enabled=False,autoKey=False,key=dict(r=.1,g=.8,b=.2),similarity=.03,softness=.02,protection=1,erosion=3,recovery=1,zones=[],bottomFadeEnabled=True,bottomFadeStart=0,bottomFadeEnd=1)
 for codec in ['hevc','prores']:
  for fps in [25,30]:
   for sourceRate in [24,60]:
    source=p/'input.mov'
    if sourceRate==60:
     source=p/'input60.mov'
     run([app/'ffmpeg','-v','error','-i',p/'input.mov','-r','60','-c:v','prores_ks','-profile:v','4','-c:a','copy','-y',source])
    name=f'{codec}-{fps}-{sourceRate}'
    (p/(name+'.json')).write_text(json.dumps(dict(c,exportCodec=codec,exportFPS=fps)))
    run([app/'AIWorker','export',source,p/(name+'.json'),p/(name+'.mov'),'0',app/'ffmpeg'])
    info=json.loads(run([p/'inspect',p/(name+'.mov')]))
    assert info['count']==fps and abs(info['rate']-fps)<.01,info
    assert info['size']==[320,240] and info['audio']==1,info
    assert all(abs(a-b)<10 for a,b in zip(info['alpha'],[214,127,39])),info
    assert all(abs(t-i/fps)<.0001 for i,t in enumerate(info['pts'])),info
    print('PASS',name,'alpha',info['alpha'],'frames',info['count'],'bytes',(p/(name+'.mov')).stat().st_size,flush=True)
 # Offset video starts at .5s; audio tone must align after trimming the silent lead-in.
 run([app/'ffmpeg','-v','error','-loop','1','-framerate','30','-i',p/'input.png','-f','lavfi','-i','sine=frequency=440:sample_rate=48000:duration=0.7','-filter_complex','[0:v]trim=duration=0.6,setpts=PTS+0.5/TB[v];[1:a]adelay=500[a]','-map','[v]','-map','[a]','-fps_mode','passthrough','-c:v','prores_ks','-profile:v','4','-c:a','pcm_s16le','-y',p/'offset.mov'])
 cfg=p/'hevc-30-24.json'
 run([app/'AIWorker','export',p/'offset.mov',cfg,p/'offset-out.mov','0',app/'ffmpeg'])
 run([app/'ffmpeg','-v','error','-i',p/'offset-out.mov','-t','0.15','-map','0:a:0','-f','s16le','-y',p/'audio.raw'])
 import array,math
 pcm=array.array('h',(p/'audio.raw').read_bytes())
 assert len(pcm)>1000 and math.sqrt(sum(x*x for x in pcm)/len(pcm))>1000
 run([app/'ffmpeg','-v','error','-i',p/'input.mov','-map','0:v','-c','copy','-y',p/'silent.mov'])
 run([app/'AIWorker','export',p/'silent.mov',cfg,p/'silent-out.mov','0',app/'ffmpeg'])
 info=json.loads(run([p/'inspect',p/'silent-out.mov']))
 assert info['audio']==0 and info['count']==30
 print('PASS HEVC native mux silent input and offset audio alignment',flush=True)
