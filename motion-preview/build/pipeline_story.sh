#!/bin/bash
# meta -> audio -> render for all story videos (kk first, then ru)
cd "$(dirname "$0")"; export NODE_PATH=$(npm root -g)
VIDS="${@:-v3 v4 v5 v6 v3ru v4ru v5ru v6ru}"
node -e "
const {chromium}=require('playwright');(async()=>{const b=await chromium.launch({args:['--allow-file-access-from-files']});const p=await b.newPage({viewport:{width:1080,height:1920}});
for(const v of process.argv.slice(1)){await p.goto('file://'+process.cwd()+'/page.html?v='+v);await p.waitForFunction('window.READY===true');const m=await p.evaluate(()=>window.META);require('fs').writeFileSync(v+'_meta.json',JSON.stringify(m));}
await b.close();})()" $VIDS
for v in $VIDS; do
  python3 audio.py $v > audio_$v.log 2>&1 || { echo "audio failed $v"; continue; }
  rm -f seg_${v}_*.mp4 video_$v.mp4
  ./build.sh $v 4 > build_$v.log 2>&1
  echo "DONE $v $(date +%H:%M:%S)" >> pipeline_story.log
done
echo ALLDONE >> pipeline_story.log
