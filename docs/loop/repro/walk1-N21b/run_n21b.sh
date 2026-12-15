#!/bin/bash
# usage: run_n21b.sh <tag> [display-num] [port]
# Runs walk 1 from the chunk-3 checkpoint (jaw/blank golden) through N21b and films the screen at 3 fps.
set -u
TAG=$1; N=${2:-57}; PORT=${3:-47391}
source /tmp/sx050-env.sh
WT=/tmp/sx-wt-n21b
OUT=/tmp/n21b-$TAG
mkdir -p $OUT
cp -n $WT/tools/walk/goldens/rung01/blank.sxp $WT/tools/walk/goldens/rung01/jaw.sxp $OUT/ 2>/dev/null
if [ ! -e /tmp/.X11-unix/X$N ]; then
  Xvfb :$N -screen 0 1280x800x24 -ac +extension GLX +render -noreset >/dev/null 2>&1 &
  echo $! > $OUT/xvfb.pid; sleep 2
fi
ffmpeg -loglevel error -y -f x11grab -framerate 3 -video_size 1280x800 -i :$N -c:v libx264 -preset ultrafast -crf 18 $OUT/film-3fps.mp4 &
FF=$!
cd $WT
date +%s.%N > $OUT/t0
SX_SUBSECTION=cut timeout 1800 python3 tools/walk_rung01.py --subsections --display :$N --port $PORT \
   --godot /tmp/sx-wt-spanner/tools/godot/godot --out $OUT > $OUT/walk.txt 2>&1
echo "exit=$?" >> $OUT/walk.txt
kill -INT $FF; wait $FF 2>/dev/null
echo done > $OUT/DONE
