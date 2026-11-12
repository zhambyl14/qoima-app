#!/bin/bash
cd "$(dirname "$0")"
while pgrep -f gen_story_vo.py >/dev/null; do sleep 10; done
grep -q "^done" gen_story_ru.log || { echo "VOFAIL" >> pipeline_story.log; exit 1; }
rm -f pipeline_story.log
./pipeline_story.sh v7ru v8ru v9ru v10ru
