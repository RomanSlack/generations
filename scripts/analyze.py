import librosa, numpy as np, json
import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
y,sr=librosa.load("audio/generations.wav",sr=22050,mono=True)
hop=256
S=np.abs(librosa.stft(y,n_fft=2048,hop_length=hop)); f=librosa.fft_frequencies(sr=sr,n_fft=2048)
t=librosa.frames_to_time(np.arange(S.shape[1]),sr=sr,hop_length=hop)
band=lambda a,b: np.sqrt((S[(f>=a)&(f<b)]**2).sum(0))
B={"sub/kick 20-120":band(20,120),"lowmid 120-500":band(120,500),"mid/vox 500-3k":band(500,3000),"high 5k+":band(5000,11025)}
rms=librosa.feature.rms(y=y,hop_length=hop)[0]
on=librosa.onset.onset_strength(y=y,sr=sr,hop_length=hop)
tempo,beats=librosa.beat.beat_track(onset_envelope=on,sr=sr,hop_length=hop,units="time",tightness=400)
fit=np.polyfit(np.arange(len(beats)),beats,1)
print("tempo",tempo,"fit bpm",60/fit[0],"max grid dev",np.abs(np.polyval(fit,np.arange(len(beats)))-beats).max(),"first beats",beats[:6])
chroma=librosa.feature.chroma_cqt(y=y,sr=sr).mean(1)
maj=np.array([6.35,2.23,3.48,2.33,4.38,4.09,2.52,5.19,2.39,3.66,2.29,2.88]);mi=np.array([6.33,2.68,3.52,5.38,2.6,3.53,2.54,4.75,3.98,2.69,3.34,3.17])
N="C C# D D# E F F# G G# A A# B".split()
print("key",sorted([(round(float(np.corrcoef(np.roll(p,k),chroma)[0,1]),3),N[k]+m) for k in range(12) for p,m in((maj,"maj"),(mi,"min"))])[::-1][:3])
print("\nper 4s: t rms | sub lowmid mid high (0-99, each band vs own max)")
norm={k:v/np.percentile(v,99.5) for k,v in B.items()}
for s in np.arange(0,t[-1],4):
    m=(t>=s)&(t<s+4); print(f"{int(s//60)}:{int(s%60):02d} {20*np.log10(rms[:len(t)][m[:len(rms)]].mean()+1e-6):6.1f} |",*[f"{int(min(99,99*v[m].mean())):3d}" for v in norm.values()])
kick=norm["sub/kick 20-120"]
ko=librosa.onset.onset_detect(onset_envelope=np.maximum(0,np.diff(kick,prepend=0)),sr=sr,hop_length=hop,units="time",delta=.12)
json.dump({"bpm":60/fit[0],"beats":beats.tolist(),"low_onsets":ko.tolist()},open("analysis/beats.json","w"))
print("\nlow onsets <75s",np.round(ko[ko<75],2).tolist())
def plot(a,b,fn):
    m=(t>=a)&(t<b); fig,ax=plt.subplots(6,1,figsize=(22,15),sharex=True)
    librosa.display.specshow(librosa.amplitude_to_db(S[:,m],ref=S.max()),x_coords=t[m],sr=sr,hop_length=hop,y_axis="log",x_axis=None,ax=ax[0])
    for x,(k,v) in zip(ax[1:],norm.items()): x.plot(t[m],v[m],lw=.7); x.set_title(k,loc="left",fontsize=9)
    ax[5].plot(t[m],on[:len(t)][m],lw=.7); ax[5].set_title("onset strength",loc="left",fontsize=9)
    ax[5].set_xticks(np.arange(a,b,2 if b-a<100 else 15)); [x.grid(alpha=.4) for x in ax]
    plt.tight_layout(); plt.savefig(fn,dpi=65); plt.close()
import librosa.display
plot(0,t[-1],"analysis/full.png"); plot(0,75,"analysis/first75.png")
