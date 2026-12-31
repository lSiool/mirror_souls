#!/bin/bash
# Собрать названные вещи и снять их рядом: tools/props/village/check.sh <снимок.jpg> <имя> …
PY="$(cygpath -u "$MS_AI_ROOT")/ComfyUI_windows_portable/python_embeded/python.exe"; O="$MS_AI_ROOT/ComfyUI_windows_portable/ComfyUI/output/3d"; P=assets/props/village
out="$1"; shift; f=""
for n in "$@"; do "$PY" -I -X utf8 tools/props/village/build_village_props.py "$O" $P $n 2>&1 | grep -E "размер|Error|нет|фитил" & [ -f "$O/prop_${n}_00001.glb" ] && f="$f $P/prop_$n.glb"; done; wait
"$MS_BLENDER" -b --python "$MS_AI_ROOT/comfy_tools/glb_pbr_view.py" -- "${out%.jpg}" $f --views side,tq --res 420 >/dev/null 2>&1
"$PY" -I -c "
from PIL import Image; import sys
b=sys.argv[1]; im=[Image.open(f'{b}_{v}.png').convert('RGB') for v in ('side','tq')]
s=Image.new('RGB',(im[0].width,im[0].height*2)); s.paste(im[0],(0,0)); s.paste(im[1],(0,im[0].height)); s.save(b+'.jpg',quality=90)" "$(cygpath -m "${out%.jpg}")"
