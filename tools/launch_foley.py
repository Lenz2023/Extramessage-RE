"""Mix Kenney Interface Sounds, CC0. Requires ffmpeg."""
from pathlib import Path
import array, wave, subprocess, functools
R=24000
app=Path(__file__).resolve().parents[1]
src=app/'tools/kenney'
@functools.cache
def clip(key,rate):
    data=subprocess.check_output(['ffmpeg','-v','error','-i',str(src/(key+'.ogg')),'-af',f'asetrate={round(44100*rate)}','-ar',str(R),'-ac','1','-f','s16le','-'])
    a=array.array('h',data)
    peak=max(map(abs,a))
    start=next(i for i,x in enumerate(a) if abs(x)>peak*.015)
    return [x/peak for x in a[max(0,start-60):]]
def render(name,duration,events):
    samples=[0.]*round(R*duration)
    for t,key,rate,gain,length in events:
        start=round(t*R)
        sound=clip(key,rate)
        n=min(round(length*R),len(sound),len(samples)-start)
        for i in range(n):
            samples[start+i]+=sound[i]*gain*min(1,i/16,(n-i)/220)
    with wave.open(str(app/'assets/music'/('launch_'+name+'.bin')),'wb') as w:
        w.setparams((1,2,R,0,'NONE',''))
        w.writeframes(array.array('h',(round(32767*x) for x in samples)).tobytes())
render('sweep',2.45,[(.03,'switch_002',.77,.32,.3),(.23,'open_001',.48,.135,1.45),(1.87,'glitch_001',.64,.11,.31),(2.32,'click_001',.74,.24,.12)])
for quick in [False,True]:
    def at(x):
        v=(x-2.08)*.9
        if not quick:return v
        if v<1.54:return v*.22*3.76/1.54
        if v<7.91:return 3.76*(.22+.44*(v-4.86)/3.05)
        return 3.76*(.66+.34*(v-7.91)/2.15)
    fx=[(at(t),'tick_001',.78+i%3*.09,.095+i%2*.055,.063) for i,t in enumerate((2.13,2.26,2.37,2.53,2.76,2.83,2.99,3.16,3.4,3.6))]
    for i in range(4 if quick else 0,6):
        t=3.81+i*.93
        fx += [(at(t+.11),'scroll_001',.67,.18,.13),(at(t+.35),'tick_001',.88,.09,.052)]
        if i<5:fx.append((at(t+.65),'glitch_001',.69+i*.055,.11,.094))
    for lost in [False,True]:
        reply=[(at(9.04),'glitch_001',.51,.22,.32),(at(10.89),'minimize_001',.66,.29,.45)] if lost else [(at(9.04),'switch_002',.84,.25,.2),(at(9.88),'click_001',.77,.14,.09),(at(10.89),'confirmation_001',.72,.21,.45)]
        render(('short' if quick else 'full')+('_lost' if lost else ''),3.54 if quick else 9.65,fx+reply)
