"""Run against a built app: python3 Tests/integration.py '/absolute/绿幕工坊 AI.app'
Requires Pillow. Tests export alpha, static corrections, silent input, preview/export agreement.
"""
import json, pathlib, subprocess, sys, tempfile, uuid, time, os, signal, array, math
from PIL import Image, ImageDraw
app=pathlib.Path(sys.argv[1]).resolve()
worker=app/'Contents/Resources/AIWorker'
ffmpeg=app/'Contents/Resources/ffmpeg'
def run(args):
    result=subprocess.run(list(map(str,args)),stdout=subprocess.PIPE,stderr=subprocess.PIPE)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors='replace'))
with tempfile.TemporaryDirectory(prefix='greenstudio-tests-') as tmp:
    d=pathlib.Path(tmp)
    im=Image.new('RGB',(320,240),(26,204,51))
    draw=ImageDraw.Draw(im)
    draw.rectangle((160,0,319,239),fill=(140,230,153))
    draw.rectangle((20,160,60,200),fill=(240,20,20))
    im.save(d/'input.png')
    c=dict(exportAlphaMode="straight",enabled=False,autoKey=True,key=dict(r=.1,g=.8,b=.2),similarity=.03,softness=.02,protection=1,erosion=3,recovery=1,zones=[
      dict(id=str(uuid.uuid4()),x=.1,y=.1,width=.1,height=.1,kind='protect'),
      dict(id=str(uuid.uuid4()),x=.05,y=.65,width=.15,height=.2,kind='erase')])
    (d/'config.json').write_text(json.dumps(c))
    run([ffmpeg,'-v','error','-loop','1','-i',d/'input.png','-t','0.1','-r','30','-c:v','prores_ks','-profile:v','4','-y',d/'input.mov'])
    run([worker,'preview',d/'input.mov',d/'config.json',d/'preview.png','0'])
    run([worker,'export',d/'input.mov',d/'config.json',d/'output.mov','0',ffmpeg])
    run([ffmpeg,'-v','error','-i',d/'output.mov','-frames:v','1','-pix_fmt','rgba','-y',d/'decoded.png'])
    exported=Image.open(d/'decoded.png')
    preview=Image.open(d/'preview.png').convert('RGBA')
    bg,body,smoke,erased=[exported.getpixel(p) for p in [(10,10),(45,35),(200,100),(35,180)]]
    assert bg[3]<3, bg
    assert body[3]>252, body
    assert 100<smoke[3]<165 and min(smoke[:3])>230, smoke
    assert erased[3]<3, erased
    for point in [(10,10),(45,35),(200,100),(35,180)]:
        a=exported.getpixel(point);b=preview.getpixel(point)
        if b[3]>0:
            assert max(abs(x-y) for x,y in zip(a,b))<10,(point,a,b)
    # Fade is top-to-bottom, multiplies existing translucent alpha and survives MOV encoding.
    fade=dict(c,bottomFadeEnabled=True,bottomFadeStart=0.2,bottomFadeEnd=0.8)
    (d/'fade.json').write_text(json.dumps(fade))
    run([worker,'preview',d/'input.mov',d/'fade.json',d/'fade-preview.png','0'])
    run([worker,'export',d/'input.mov',d/'fade.json',d/'fade.mov','0',ffmpeg])
    run([ffmpeg,'-v','error','-i',d/'fade.mov','-frames:v','1','-pix_fmt','rgba','-y',d/'fade.png'])
    faded=Image.open(d/'fade.png').convert('RGBA')
    faded_preview=Image.open(d/'fade-preview.png').convert('RGBA')
    for y in [15,80,120,160,220]:
        t=max(0,min(1,((y+0.5)/240-0.2)/0.6))
        expected=exported.getpixel((200,y))[3]*(1-t*t*(3-2*t))
        actual=faded.getpixel((200,y))[3]
        assert abs(actual-expected)<3,(y,actual,expected)
        # Worker preview is un-faded; the UI overlays the live fade independently.
        assert abs(preview.getpixel((200,y))[3]-faded_preview.getpixel((200,y))[3])<3
    assert faded.getpixel((45,35))[3]>252, 'top product changed'
    # Post-key green grading must preserve the encoded alpha exactly, including an opaque green product.
    grade=dict(c)
    grade.update(greenGradeEnabled=True,greenGradeAmount=1,greenGradeRange=45,greenGradeScope='all')
    (d/'grade.json').write_text(json.dumps(grade))
    run([worker,'export',d/'input.mov',d/'grade.json',d/'grade.mov','0',ffmpeg])
    run([ffmpeg,'-v','error','-i',d/'grade.mov','-frames:v','1','-pix_fmt','rgba','-y',d/'grade.png'])
    graded=Image.open(d/'grade.png').convert('RGBA')
    assert graded.getchannel('A').tobytes()==exported.getchannel('A').tobytes(), 'green grading altered alpha'
    green=graded.getpixel((45,35))
    assert max(green[:3])-min(green[:3])<4 and green[3]>252,green
    # Grade annotations are independent of effect/erase/protect regions.
    grade['greenGradeScope']='regions'
    grade['zones']=c['zones']+[dict(id=str(uuid.uuid4()),x=.09,y=.09,width=.15,height=.15,kind='grade')]
    (d/'grade-region.json').write_text(json.dumps(grade))
    run([worker,'export',d/'input.mov',d/'grade-region.json',d/'grade-region.mov','0',ffmpeg])
    run([ffmpeg,'-v','error','-i',d/'grade-region.mov','-frames:v','1','-pix_fmt','rgba','-y',d/'grade-region.png'])
    region=Image.open(d/'grade-region.png').convert('RGBA')
    assert region.getchannel('A').tobytes()==exported.getchannel('A').tobytes(), 'color region changed existing protection'
    assert max(region.getpixel((45,35))[:3])-min(region.getpixel((45,35))[:3])<4
    # Audio begins at 0; video begins at 0.5 s. A tone begins alongside video.
    # Correct rebasing removes the silent lead-in from audio together with video.
    run([ffmpeg,'-v','error','-loop','1','-framerate','30','-i',d/'input.png',
         '-f','lavfi','-i','sine=frequency=440:sample_rate=48000:duration=0.7',
         '-filter_complex','[0:v]trim=duration=0.6,setpts=PTS+0.5/TB[v];[1:a]adelay=500[a]',
         '-map','[v]','-map','[a]','-fps_mode','passthrough','-c:v','prores_ks','-profile:v','4','-c:a','pcm_s16le','-y',d/'offset.mov'])
    run([worker,'export',d/'offset.mov',d/'config.json',d/'offset-out.mov','0',ffmpeg])
    run([ffmpeg,'-v','error','-i',d/'offset-out.mov','-t','0.15','-map','0:a:0','-f','s16le','-y',d/'audio.raw'])
    pcm=array.array('h',(d/'audio.raw').read_bytes())
    assert len(pcm)>1000 and math.sqrt(sum(x*x for x in pcm)/len(pcm))>1000, 'audio lead-in was not rebased'
    # Exercise worker termination while its remux child is running.
    slow=d/'slow-remux'
    slow.write_text('#!/bin/sh\necho $$ > "'+str(d/'child.pid')+'"\ntrap "" TERM\nwhile :; do sleep 1; done\n')
    slow.chmod(0o755)
    process=subprocess.Popen([str(worker),'export',str(d/'input.mov'),str(d/'config.json'),str(d/'cancel.mov'),'0',str(slow)],stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
    deadline=time.monotonic()+20
    while not (d/'child.pid').exists() and process.poll() is None and time.monotonic()<deadline: time.sleep(.05)
    assert (d/'child.pid').exists(), 'did not enter remux stage'
    pid=int((d/'child.pid').read_text())
    process.terminate();process.wait(timeout=8)
    assert process.returncode!=0
    try:
        os.kill(pid,0)
    except ProcessLookupError: pass
    else: raise AssertionError('remux child survived cancellation')
    # Colored beam: preserve faint coverage and recompose onto its original screen.
    light=Image.new('RGB',(320,240),(26,204,51))
    ld=ImageDraw.Draw(light)
    ld.rectangle((160,0,319,239),fill=(60,196,47))
    ld.rectangle((220,80,300,160),fill=(255,153,26))
    light.save(d/'light.png')
    run([ffmpeg,'-v','error','-loop','1','-i',d/'light.png','-t','0.1','-r','30','-c:v','prores_ks','-profile:v','4','-y',d/'light.mov'])
    lightConfig=dict(c)
    lightConfig['similarity']=0.16;lightConfig['softness']=0.08
    lightConfig['zones']=[dict(id=str(uuid.uuid4()),x=.5,y=0,width=.5,height=1,kind='effect')]
    (d/'light.json').write_text(json.dumps(lightConfig))
    run([worker,'export',d/'light.mov',d/'light.json',d/'light-out.mov','0',ffmpeg])
    run([ffmpeg,'-v','error','-i',d/'light-out.mov','-frames:v','1','-pix_fmt','rgba','-y',d/'light-out.png'])
    lightConfig['zones']=[dict(id=str(uuid.uuid4()),x=0,y=0,width=1,height=1,kind='protect')]
    (d/'identity.json').write_text(json.dumps(lightConfig))
    run([worker,'preview',d/'light.mov',d/'identity.json',d/'identity.png','0'])
    keyed=Image.open(d/'light-out.png').convert('RGBA');identity=Image.open(d/'identity.png').convert('RGBA')
    pixel=keyed.getpixel((180,20));back=identity.getpixel((10,10));expected=identity.getpixel((180,20))
    alpha=pixel[3]/255
    assert .05<alpha<.5, pixel
    recomposed=[pixel[i]*alpha+back[i]*(1-alpha) for i in range(3)]
    assert max(abs(recomposed[i]-expected[i]) for i in range(3))<10,(pixel,recomposed,expected)
    c['softness']=0
    (d/'invalid.json').write_text(json.dumps(c))
    failure=subprocess.run([str(worker),'export',str(d/'input.mov'),str(d/'invalid.json'),str(d/'bad.mov'),'0',str(ffmpeg)],capture_output=True)
    assert failure.returncode!=0 and not (d/'bad.mov').exists()
print('PASS: MOV alpha, same-green protection, translucent RGB, erasure, preview/export agreement, silent input, nonzero track timing, child cancellation, colored light recomposition, post-key green grading/region alpha preservation, invalid configuration')
