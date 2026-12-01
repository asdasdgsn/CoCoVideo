import sys,unittest
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
import numpy as np
from CorridorBridge import finish_frame,fade_strength
class PostTests(unittest.TestCase):
 def setUp(self):
  self.rgb=np.full((5,4,3),.6,dtype=np.float32);self.fg=np.full_like(self.rgb,.4);self.a=np.full((5,4),.5,dtype=np.float32)
 def test_fade_matches_swift_pixel_centers(self):
  r=finish_frame(self.rgb,self.fg,self.a,{'bottomFadeEnabled':True,'bottomFadeStart':.5,'bottomFadeEnd':1})
  self.assertTrue(np.all(r[-1,:,3]==13));self.assertTrue(np.all(r[0,:,3]==128));self.assertTrue(np.all(r[:,:,:3]==102))
 def test_protect_and_erase_then_fade(self):
  c={'zones':[{'x':0,'y':0,'width':1,'height':1,'kind':'protect'},{'x':0,'y':0,'width':.2,'height':1,'kind':'erase'}]}
  r=finish_frame(self.rgb,self.fg,self.a,c)
  self.assertTrue(np.all(r[:,0,3]==0));self.assertTrue(np.all(r[:,2,3]==255));self.assertTrue(np.all(r[:,2,:3]==153))
 def test_later_effect_zone_removes_manual_protection(self):
  z={'x':0,'y':0,'width':1,'height':1}
  r=finish_frame(self.rgb,self.fg,self.a,{'zones':[dict(z,kind='protect'),dict(z,kind='effect')]})
  self.assertTrue(np.all(r[:,:,3]==128));self.assertTrue(np.all(r[:,:,:3]==102))
 def test_timed_fade(self):
  c={'bottomFadeEnabled':True,'fadeTimed':True,'fadeTimeStart':2,'fadeTimeEnd':6,'fadeInDuration':1,'fadeOutDuration':1}
  for t,expected in [(1,0),(2,0),(2.5,.5),(4,1),(5.5,.5),(6,0)]:
   self.assertAlmostEqual(fade_strength(t,c),expected)
  outside=finish_frame(self.rgb,self.fg,self.a,c,1)
  inside=finish_frame(self.rgb,self.fg,self.a,c,4)
  self.assertTrue(np.all(outside[:,:,3]==128));self.assertTrue(np.all(inside[-1,:,3]<128))
  self.assertTrue(np.all(outside[:,:,:3]==inside[:,:,:3]))
 def test_rotated_fade(self):
  for angle in [90,-90,180,45]:
   c={'bottomFadeEnabled':True,'bottomFadeStart':.2,'bottomFadeEnd':.8,'bottomFadeAngle':angle}
   r=finish_frame(self.rgb,self.fg,self.a,c)
   if angle==90:
    self.assertTrue(np.all(r[:,0,3]==0));self.assertTrue(np.all(r[:,-1,3]==128))
   elif angle==-90:
    self.assertTrue(np.all(r[:,0,3]==128));self.assertTrue(np.all(r[:,-1,3]==0))
   elif angle==180:
    self.assertTrue(np.all(r[0,:,3]==0));self.assertTrue(np.all(r[-1,:,3]==128))
   else:
    self.assertLess(r[-1,0,3],r[0,-1,3])
   self.assertTrue(np.all(r[:,:,:3]==102))
 def test_grade_does_not_change_alpha(self):
  self.fg[:]=[.1,.7,.2]
  r=finish_frame(self.rgb,self.fg,self.a,{'greenGradeEnabled':True,'greenGradeAmount':1})
  self.assertTrue(np.all(r[:,:,0]==r[:,:,1]));self.assertTrue(np.all(r[:,:,3]==128))
if __name__=='__main__':unittest.main()
