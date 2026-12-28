"""Render A3's three original instrumental beds. Requires numpy, scipy and ffmpeg."""
from pathlib import Path
import subprocess
import numpy as np
from scipy.signal import butter, sosfilt

ROOT = Path(__file__).resolve().parents[1] / 'mobile/assets/music'
ROOT.mkdir(exist_ok=True)
SR = 44100
TAU = np.pi * 2


def render(name, bpm, chords, melody, seed):
    rng = np.random.default_rng(seed)
    beat = 60 / bpm
    frames = round(SR * 64 * beat)
    mix = np.zeros((frames, 2))
    echo = np.zeros_like(mix)

    def put(start, signal, pan=0, send=0):
        idx = (round(SR * start * beat) + np.arange(len(signal))) % frames
        stereo = signal[:, None] * np.sqrt([1 - pan, 1 + pan])
        mix[idx] += stereo
        echo[idx] += stereo * send

    def voice(at, pitch, beats, volume, kind, pan=0):
        t = np.arange(round(beats * beat * SR)) / SR
        f = 440 * 2 ** ((pitch - 69) / 12)
        p = TAU * t * f
        if kind == 'bass':
            y = np.tanh(1.4 * np.sin(p) + .25 * np.sin(2*p)) * np.exp(-1.55*t)
        elif kind == 'pad':
            y = (np.sin(.997*p)+np.sin(p)+.45*np.sin(2.001*p)) * .47
            y *= np.minimum(t/.17,1) * np.exp(-.88*t)
        elif kind == 'keys':
            y = np.sin(p + .95 * np.exp(-9*t) * np.sin(2*p)) * np.exp(-2.75*t)
            y += .2 * np.sin(3.004*p) * np.exp(-7*t)
        else:
            y = np.sin(p + .11*np.sin(26*t)) + (.38 if seed==2 else .2)*np.sin(2.002*p)
            y += .46*np.sin((3.998 if seed==1 else 3.01)*p)*np.exp(-15*t)
            y *= np.exp(-(4.4 if seed==2 else 3.2)*t)
        y *= np.minimum(1, t/.006) * np.clip((t[-1]-t)/.075, 0, 1)
        put(at, volume*y, pan, .28 if kind == 'lead' else .09 if kind == 'keys' else 0)

    def drum(at, kind, strength):
        t = np.arange(int(.4*SR)) / SR
        noise = rng.normal(0,1,len(t))
        if kind=='kick':
            y = np.sin(TAU*(49*t+2.9*(1-np.exp(-48*t)))) * np.exp(-14*t)
            y += .04*noise*np.exp(-230*t)
        elif kind=='rim':
            y = np.sin(TAU*190*t)*np.exp(-33*t) + .5*np.diff(noise,prepend=0)*np.exp(-24*t)
        else:
            y = sosfilt(butter(2, 6800, 'highpass', fs=SR, output='sos'), noise)*np.exp(-55*t)
        put(at, y*strength*np.minimum(1,t/.001), rng.uniform(-.38,.38) if kind=='hat' else 0)

    for bar in range(16):
        base = 4*bar
        root, *notes = chords[bar%len(chords)]
        for j,n in enumerate(notes):
            voice(base+.022*j,n,4.3,.083,'pad',(-.55,.3,.55,-.3)[j])
            voice(base+.032*j,n,2.4,.082,'keys',.25-.15*j)
            voice(base+2.5+.016*j,n,1.4,.048,'keys',-.15+.15*j)
        voice(base,root,1.85,.27,'bass')
        voice(base+(2 if seed==2 else 2.5),root+(7 if bar%4==1 else 0),1.42,.19,'bass')
        if seed==2:
            voice(base+1.5,root+12,.38,.17,'bass')
            voice(base+3.5,root+7,.45,.14,'bass')
        for j, n in enumerate(melody[bar%4]):
            if not n or (bar in (7,15) and j>=4): continue
            pitch = n + (12 if bar in (10,11) and j%3==0 else 0)
            voice(base+.5*j+(.045 if j%2 and seed==1 else 0),pitch,1.75,.128 if j%2==0 else .1,'lead',.18*np.sin(base+j))
        for j in range(8):
            if seed!=3 or j%2:
                drum(base+j*.5+(.04 if j%2 and seed==1 else 0),'hat',.028 if j%2==0 else .056)
        for offset in ([0,1,2,3] if seed==2 else [0,1.75,2.5] if seed==1 else [0,2.5]):
            drum(base+offset,'kick',.36 if seed!=3 else .23)
        for offset in [1,3] if seed!=3 else [2]:
            drum(base+offset,'rim',.135 if seed!=3 else .07)
        if bar%4==3:
            for n in range(3): drum(base+3.25+.25*n,'hat',.046+.01*n)
    for repeat in range(1,4):
        mix += np.roll(echo[:,::(-1 if repeat%2 else 1)],round(SR*beat*.75*repeat),axis=0) * .51**(repeat-1)
    mix = np.tanh(1.5*mix)
    mix *= .87/np.max(np.abs(mix))
    subprocess.run(['ffmpeg','-loglevel','error','-y','-f','f32le','-ar',str(SR),'-ac','2','-i','pipe:0','-c:a','libmp3lame','-b:a','128k','-map_metadata','-1',str(ROOT/(name+'.mp3'))],input=mix.astype('<f4').tobytes(), check=True)


render('tan-truong',100,[(38,53,57,60,64),(43,55,59,62,65),(36,52,55,59,62),(45,55,60,64,67)],
       [(69,0,72,76,0,74,0,65),(0,67,71,0,74,0,69,0),(67,0,64,0,0,71,72,76),(0,72,0,69,67,0,64,0)],1)
render('bat-nhip',124,[(42,54,57,61,64),(38,54,57,61,62),(45,52,57,59,61),(40,52,56,59,66)],
       [(73,0,69,73,0,76,78,0),(0,69,74,0,73,0,69,66),(64,0,0,69,71,73,0,76),(71,0,68,0,0,71,66,0)],2)
render('may-giay',84,[(41,53,57,60,67),(40,52,55,59,64),(38,53,57,60,62),(36,52,55,60,64)],
       [(72,0,0,67,69,0,0,0),(71,0,67,0,0,64,0,67),(65,0,0,69,0,72,0,74),(76,0,0,72,0,67,0,0)],3)
