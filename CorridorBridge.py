"""CoCoVideo adapter for a separately installed CorridorKey MLX environment."""
import sys, os, json, signal, subprocess, io, gc
from pathlib import Path
import numpy as np
from PIL import Image, ImageFilter

children=[]
def launch(args, **kwargs):
 p=subprocess.Popen(args,start_new_session=True,**kwargs);children.append(p);return p

def cleanup():
 for p in reversed(children):
  if p.poll() is None:
   try:
    os.killpg(p.pid,signal.SIGTERM);p.wait(timeout=2)
   except (ProcessLookupError,subprocess.TimeoutExpired):
    if p.poll() is None:
     os.killpg(p.pid,signal.SIGKILL);p.wait()

def smooth(lo,hi,x):
 t=np.clip((x-lo)/max(.0001,hi-lo),0,1);return t*t*(3-2*t)

def fade_strength(t,c):
 if not c.get('fadeTimed',False):return 1.
 start=c.get('fadeTimeStart') or 0.;end=c.get('fadeTimeEnd')
 end=float('inf') if end is None else end
 if t<start or t>=end:return 0.
 fi=c.get('fadeInDuration');fo=c.get('fadeOutDuration')
 fi=.5 if fi is None else fi;fo=.5 if fo is None else fo
 if fi+fo>end-start:
  scale=(end-start)/(fi+fo);fi*=scale;fo*=scale
 return min(float(smooth(0,fi,t-start)) if fi>0 else 1.,float(smooth(0,fo,end-t)) if fo>0 else 1.)

def finish_frame(rgb,fg,alpha,c,time=0):
 base_fg=fg;fg=fg.copy();a=alpha.copy();h,w=a.shape
 yy,xx=np.mgrid[:h,:w];xx=(xx+.5)/w;yy=(yy+.5)/h
 effects=np.zeros((h,w),bool);grades=effects.copy()
 for z in c.get('zones',[]):
  mask=(xx>=z['x'])&(xx<=z['x']+z['width'])&(yy>=z['y'])&(yy<=z['y']+z['height'])
  kind=z['kind']
  if kind=='grade':grades|=mask;continue
  effects[mask]=kind=='effect'
  if kind=='protect':fg[mask]=rgb[mask];a[mask]=1
  elif kind=='erase':a[mask]=0;fg[mask]=0
  elif kind=='effect':fg[mask]=base_fg[mask];a[mask]=alpha[mask]
 if c.get('greenGradeEnabled',False):
  hi=fg.max(2);lo=fg.min(2);delta=hi-lo;safe=np.maximum(delta,1e-6)
  r,g,b=fg[:,:,0],fg[:,:,1],fg[:,:,2]
  hue=np.where(hi==r,((g-b)/safe)%6,np.where(hi==g,(b-r)/safe+2,(r-g)/safe+4))*60
  dist=np.minimum(np.abs(hue-120),360-np.abs(hue-120));width=c.get('greenGradeRange',45)
  amount=(1-smooth(width,width+15,dist))*c.get('greenGradeAmount',.65)*(delta>1e-5)*(a>0)
  scope=c.get('greenGradeScope','all')
  if scope=='regions':amount*=grades
  elif scope=='effects':amount*=effects
  elif scope=='translucent':amount*=a<.999
  gray=(fg*np.array([.2126,.7152,.0722])).sum(2)
  fg+=(gray[:,:,None]-fg)*amount[:,:,None]
 if c.get('bottomFadeEnabled',False):
  # Clockwise range-line rotation, corrected for the video aspect ratio.
  angle=np.deg2rad(c.get('bottomFadeAngle') or 0)
  nx,ny=-np.sin(angle),np.cos(angle)
  extent=max(1e-6,abs(nx)*w/h+abs(ny))
  y=.5+(nx*(xx-.5)*w/h+ny*(yy-.5))/extent
  a*=1-smooth(c.get('bottomFadeStart',.7),c.get('bottomFadeEnd',1),y)*fade_strength(time,c)
 return np.rint(np.clip(np.dstack((fg,a)),0,1)*255).astype('uint8')

def read_exact(pipe,n):
 chunks=[];remaining=n
 while remaining:
  data=pipe.read(remaining)
  if not data:break
  chunks.append(data);remaining-=len(data)
 data=b''.join(chunks)
 if data and len(data)!=n:raise RuntimeError('视频帧数据不完整')
 return data

def run():
 # mode, source, config, output, position, ffmpeg, native encoder, runtime root
 mode,source,config_path,output,seconds,ffmpeg,encoder,root=sys.argv[1:]
 if mode not in ('preview','export'):raise ValueError('未知处理模式')
 c=json.loads(Path(config_path).read_text());fps=c.get('exportFPS') or 30
 if fps not in (25,30):raise ValueError('仅支持 25 或 30 帧')
 root=Path(root);sys.path.insert(0,str(root/'src'))
 checkpoint=next((root/'checkpoints'/n for n in ('corridorkey-parallel.safetensors','corridorkey_mlx.safetensors') if (root/'checkpoints'/n).is_file()),None)
 if checkpoint is None:raise RuntimeError('未找到 CorridorKey 模型权重，请在专用面板重新选择已配置的环境目录')
 import mlx.core as mx
 from corridorkey_mlx.inference.pipeline import load_model
 from corridorkey_mlx.io.image import preprocess
 # Bound MLX allocations to avoid the 2048 memory pressure observed on 16 GB Macs.
 mx.set_memory_limit(6*1024**3);mx.set_cache_limit(512*1024**2)
 model=load_model(checkpoint,img_size=1024,compile=False,slim=True);mx.eval(model.parameters())
 def infer(im,time=0):
  rgb=np.asarray(im.convert('RGB'),dtype=np.float32)/255
  if c.get('bypassKeying') or time < (c.get('clipStart') or 0.) or time >= (c.get('clipEnd') if c.get('clipEnd') is not None else float('inf')):
   passthrough=dict(c);passthrough['zones']=[];passthrough['greenGradeEnabled']=False
   return finish_frame(rgb,rgb.copy(),np.asarray(im.convert('RGBA'),dtype=np.float32)[:,:,3]/255,passthrough,time)
  excess=rgb[:,:,1]-np.maximum(rgb[:,:,0],rgb[:,:,2])
  hint=Image.fromarray(np.uint8(np.clip(1-excess/.22,0,1)*255)).filter(ImageFilter.GaussianBlur(2))
  small=np.asarray(im.convert('RGB').resize((1024,1024),Image.Resampling.BICUBIC),dtype=np.float32)/255
  mask=np.asarray(hint.resize((1024,1024),Image.Resampling.BICUBIC),dtype=np.float32)[:,:,None]/255
  pred=model(preprocess(small,mask));mx.eval(pred)
  a=Image.fromarray(np.clip(np.array(pred['alpha_final'][0,:,:,0]),0,1),mode='F').resize(im.size,Image.Resampling.BICUBIC)
  fg=np.clip(np.array(pred['fg_final'][0]),0,1)
  fg=np.stack([np.asarray(Image.fromarray(fg[:,:,i],mode='F').resize(im.size,Image.Resampling.BICUBIC)) for i in range(3)],axis=2)
  result=finish_frame(rgb,np.clip(fg,0,1),np.clip(np.asarray(a),0,1),c,time)
  result[:,:,3]=np.uint8(result[:,:,3].astype(np.float32)*(np.asarray(im.convert('RGBA'),dtype=np.float32)[:,:,3]/255))
  del pred;gc.collect();mx.clear_cache();return result
 if mode=='preview':
  p=launch([ffmpeg,'-hide_banner','-loglevel','error','-seek_timestamp','1','-ss',seconds,'-i',source,'-frames:v','1','-f','image2pipe','-vcodec','png','pipe:1'],stdout=subprocess.PIPE,stderr=sys.stderr)
  data=p.communicate()[0]
  if p.returncode or not data:raise RuntimeError('无法读取当前视频帧')
  probe=launch([encoder,'inspect',source],stdout=subprocess.PIPE,stderr=sys.stderr)
  meta=probe.communicate()[0]
  if probe.returncode:raise RuntimeError('无法读取原片时间')
  result=infer(Image.open(io.BytesIO(data)).convert('RGBA'),float(seconds)-json.loads(meta)['start'])
  Image.fromarray(result).save(output);Image.fromarray(result[:,:,3]).save(output+'.mask.png')
 else:
  p=launch([encoder,'inspect',source],stdout=subprocess.PIPE,stderr=sys.stderr);metadata=p.communicate()[0]
  if p.returncode:raise RuntimeError('无法读取视频信息')
  info=json.loads(metadata);w,h=info['width'],info['height']
  start=c.get('exportStart') or 0.;end=min(info['duration'],c.get('exportEnd') if c.get('exportEnd') is not None else info['duration'])
  if not 0<=start<end:raise ValueError('导出范围不在视频时长内')
  decode=launch([ffmpeg,'-hide_banner','-loglevel','error','-seek_timestamp','1','-ss',str(info['start']+start),'-i',source,'-map','0:v:0','-an','-t',str(end-start),'-vf',f'fps={fps}','-pix_fmt','rgba','-f','rawvideo','pipe:1'],stdout=subprocess.PIPE,stderr=sys.stderr)
  encode=launch([encoder,'encode',source,output,str(w),str(h),str(fps),c.get('exportCodec') or 'prores',str(start),c.get('exportAlphaMode') or 'premultiplied'],stdin=subprocess.PIPE,stdout=subprocess.DEVNULL,stderr=sys.stderr)
  count=0
  while True:
   data=read_exact(decode.stdout,w*h*4)
   if not data:break
   result=infer(Image.frombytes('RGBA',(w,h),data),start+count/fps);encode.stdin.write(result.tobytes());count+=1
   print(f'out_time_us={int(count/fps*900000)}',flush=True)
  if decode.wait()!=0:raise RuntimeError('视频解码失败')
  encode.stdin.close()
  if encode.wait()!=0:raise RuntimeError('透明视频编码失败，请查看编码错误信息')
  if count==0:raise RuntimeError('视频没有可处理的帧')
 print('progress=end',flush=True)

if __name__=='__main__':
 signal.signal(signal.SIGTERM,lambda *_:sys.exit(130))
 try:run()
 except Exception as e:print('CorridorKey：'+str(e),file=sys.stderr);sys.exit(1)
 finally:cleanup()
