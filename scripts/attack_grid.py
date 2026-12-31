import numpy as np, soundfile as sf, json
from scipy.signal import butter,sosfiltfilt
x,sr=sf.read("audio/generations.wav"); x=x.mean(1); p=60/154; hop=44; fs=sr/hop
m=sosfiltfilt(butter(4,[500,3000],"band",fs=sr,output="sos"),x)
e=np.sqrt(np.convolve(m**2,np.ones(132)/132,"same"))[::hop]; d=np.maximum(0,np.gradient(e))
ph=np.arange(0,p,.001)
def phase(a,b):
    k=np.arange(np.ceil(a/p),np.floor(b/p)-1); s=d[((ph[:,None]+k*p)*fs).astype(int)].mean(1); return ph[s.argmax()]
R={r:phase(*r) for r in((0,11),(13,23),(25,36),(37.5,48.5),(138,148),(176,186),(313,335),(412,434))}
for r,v in R.items(): print(r,"attack phase %.3f"%v)
o=float(np.median([v for r,v in R.items() if r[1]<50])); print("offset",round(o,3))
lo=sosfiltfilt(butter(4,[30,120],"band",fs=sr,output="sos"),x)
E=lambda b:20*np.log10(np.sqrt((lo[int((o+b*p)*sr):int((o+(b+1)*p)*sr)]**2).mean())+1e-6)
print("phrase (32 beats): start | low dB in last 3 beats before / first beat")
for q in range(0,36):
    b=q*32; print(f"P{q:2d} {int((o+b*p)//60)}:{(o+b*p)%60:05.2f}", *( [f"{E(b-i):.0f}" for i in(3,2,1)] if b else []),"|",f"{E(b):.0f}")
n=int((len(x)/sr-o)/p)
json.dump({"bpm":154.0,"beat_s":p,"offset_s":o,"bar_s":4*p,"phrase_s":32*p,"beats":[round(o+i*p,4) for i in range(n)]},open("analysis/beats.json","w"))
