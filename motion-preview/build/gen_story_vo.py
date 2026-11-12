"""Generate VO for story videos v3..v6 in kk+ru. Writes vo/<pfx>v3_a.mp3 and story_vo.js (durations)."""
import json, os, subprocess, time, sys
HERE = os.path.dirname(os.path.abspath(__file__))
L = json.load(open(HERE + '/story_lines.json', encoding='utf8'))
env = dict(os.environ, SSL_CERT_FILE='/root/.ccr/ca-bundle.crt')
out_path = HERE + '/story_vo.js'
out = {}
if os.path.exists(out_path):
    out = json.loads(open(out_path, encoding='utf8').read().split('=', 1)[1].rstrip().rstrip(';'))
def dur(p): return float(subprocess.run(['ffprobe','-v','error','-show_entries','format=duration','-of','csv=p=0',p],capture_output=True,text=True).stdout.strip())
only = set(sys.argv[1:])
for v, spec in L.items():
    for lang in ('kk', 'ru'):
        for k, texts in spec['lines']:
            key = ('ru_' if lang == 'ru' else '') + f'{v}_{k}'
            if not texts.get(lang): continue
            if only and key not in only: continue
            if not only and key in out and os.path.exists(f'{HERE}/vo/{key}.mp3'): continue
            p = f'{HERE}/vo/{key}.mp3'
            for attempt in range(30):
                r = subprocess.run(['edge-tts','--proxy',os.environ['HTTPS_PROXY'],'--voice',spec['voice'][lang],'--rate=-3%','--text',texts[lang],'--write-media',p],env=env,capture_output=True,timeout=60)
                if r.returncode == 0 and os.path.getsize(p) > 2000: break
                time.sleep(5)
            else:
                raise SystemExit('TTS failed ' + key)
            out[key] = {'dur': round(dur(p), 3), 'text': texts[lang]}
            print(key, out[key]['dur'], flush=True)
            open(out_path, 'w', encoding='utf8').write('const STORYVO = ' + json.dumps(out, ensure_ascii=False) + ';\n')
print('done')
