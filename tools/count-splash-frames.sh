#!/bin/bash
# How many different frames in <dir> show our boot splash: purple in the middle, black along the top (not the login screen).
n=0
for f in $(md5sum "$1"/*.png | awk '!s[$1]++ {print $2}'); do
  c=$(magick "$f" -gravity center -crop 80x80+0+0 +repage -scale '1x1!' -format '%[fx:int(255*(r+b-2*g))]' info:)
  t=$(magick "$f" -gravity north -crop 100%x10%+0+0 +repage -format '%[fx:int(255*maxima)]' info:)
  [ "${c:-0}" -gt 60 ] && [ "${t:-255}" -lt 8 ] && n=$((n + 1))
done
echo $n
