# global frame-to-frame motion via phase correlation, folded over the beat
import subprocess, sys, numpy as np
W,H=480,270; f=sys.argv[1]
raw=subprocess.run(["ffmpeg","-v","error","-i",f,"-vf",f"scale={W}:{H}","-pix_fmt","gray","-f","rawvideo","-"],capture_output=True).stdout
v=np.frombuffer(raw,np.uint8).reshape(-1,H,W).astype(np.float32); win=np.outer(np.hanning(H),np.hanning(W))
g=[np.fft.rfft2((np.hypot(*np.gradient(x)))*win) for x in v]
def shift(a,b):
    r=a*np.conj(b); c=np.fft.irfft2(r/(np.abs(r)+1e-6),s=(H,W)); y,x=np.unravel_index(c.argmax(),c.shape)
    return np.hypot((y+H//2)%H-H//2,(x+W//2)%W-W//2)*1920/W
m=np.array([shift(g[i],g[i-1]) for i in range(1,len(g))]); m[m>120]=np.nan # drop hard cuts
b=(np.arange(1,len(g))/60-.06)*154/60
for n,lo,hi in(("artillery",1,12),("map",12,16),("grenade (silence)",28,31),("climb",48,60)):
    s=(b>=lo)&(b<hi); print(f"{n:18s} px/frame by beat quarter:",*["%5.1f"%np.nanmean(m[s&(b%1>=q/4)&(b%1<(q+1)/4)]) for q in range(4)])
