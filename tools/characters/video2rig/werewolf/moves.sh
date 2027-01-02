#!/bin/bash
# Приёмы оборотня из принятых дублей: сборка (join) -> лапы (paws) -> пасть (mouth). Из корня игры: bash tools/characters/video2rig/werewolf/moves.sh [swipe combo low bite leap leap_fours drop rise turn run stalk idle roar hit maul death dodge]
# Прочитанные дубли на риге лежат в art/blender/werewolf_moves (не в git): take_motion.py, затем arm_points.py с *_arm.txt. Готовое — m_*.blend.
# stance — стойка, fours — поза на четвереньках (stance.py из съёмочных сцен): каждый приём начинается и кончается ровно в одной из них.
# swipe — дубль 2; combo — дубль 4, последний удар заменён захватом с укусом из дубля 9; low — начало дубля 8; bite — укус из дубля 9 отдельно;
# leap — дубль 11 из стойки в стойку; leap_fours — он же с четверенек; drop — опускается на четвереньки, rise — встаёт (начало того же дубля, вперёд и назад).
D=art/blender/werewolf_moves; T=tools/characters/werewolf
B(){ "$MS_BLENDER" -b --factory-startup --python "$@" 2>&1 | grep -E "СОБРАНО|ПЕРЕСТУПИЛ|ПРЫЖОК|СТЫК|ШАГ|ОПОРА|НИЖЕ|КОГТИ|УДАР|РУКА|ПАСТЬ|КРУГ|Error|line [0-9]"; }
IN="$D/stance.blend:0-5 fade=5:Left"; OUT="$D/stance.blend:0-11"; FOUR="$D/fours.blend:0-5 fade=5:Left"; FLY="$D/h3_leap.blend:41-75:x0.35"   # в ролике он висит в воздухе две секунды
join(){ n=$1; shift; B $T/join.py -- $D/j_$n.blend "$@"; }
UP=$D/stance.json; DOWN=$D/fours.json   # исходные позы после paws.py: в них начинаются и кончаются все приёмы
for p in stance fours; do [ -f $D/$p.json ] && [ $D/$p.json -nt $T/paws.py ] || B $T/paws.py -- $D/$p.blend $D/p_$p.blend pose=$D/$p.json > /dev/null; done
paws(){ n=$1; shift; B $T/paws.py -- $D/j_$n.blend $D/p_$n.blend "$@"; }
mouth(){ n=$1; shift; B $T/mouth.py -- $D/p_$n.blend $D/m_$n.blend "$@"; }
swipe(){ join swipe $IN $D/a_swipe.blend:7-116 fade=10:Left $OUT settle=64-92; paws swipe from=$UP to=$UP swing=Right:44,46,51@50,56@55,59@58,65@64,82@86,96 Right=6:-.35,18:-1,46:-1,54:.1,57:.5,68:.35,84:-.35; mouth swipe 1:0:0 44:2:0 50:8:10 54:19:30 62:17:30 74:5:10 88:0:0; }
low(){ join low $IN $D/a_low.blend:4-54 fade=12:Left $D/a_low.blend:106-123 fade=8:Left $OUT; paws low from=$UP to=$UP air=Right low=0.3 Right=7:-.35,15:-1,19:-1,22:.5,29:.35,41:-.35; mouth low 1:0:0 12:3:10 18:8:25 22:18:30 30:12:25 40:2:5 48:0:0; }
combo(){ join combo $IN $D/h3_combo_s2.blend:4-57:stick fade=8:Left $D/a_bite.blend:32-62 fade=6:Left $D/a_bite.blend:74-123 fade=10:Left $OUT; paws combo from=$UP to=$UP Right=7:-.35,13:-1,18:-1,22:.5,27:.3,37:-.35,69:-.35,80:-1,88:-1,93:.5,100:.5,110:-.35 Left=25:-.35,32:-1,35:-1,39:.5,45:.3,52:-.35,69:-.35,80:-1,88:-1,93:.5,100:.5,110:-.35; mouth combo 1:0:0 15:3:10 21:12:25 28:5:10 34:5:10 39:13:25 47:5:10 75:0:0 84:9:10 89:18:30 93:21:30 96:-7:30 101:-7:30 107:-2:15 112:0:0; }
bite(){ C=1:-.35,9:-1,22:-1,27:.5,34:.5,44:-.35; join bite $D/stance.blend:0-6 fade=6:Left $D/a_bite.blend:54-62 fade=5:Left $D/a_bite.blend:73-123 fade=10:Left $OUT; paws bite from=$UP to=$UP Right=$C Left=$C; mouth bite 1:0:0 10:2:10 18:9:20 23:18:30 27:21:30 30:-7:30 35:-7:30 41:-2:15 46:0:0; }
leap(){ C=1:-.35,34:-.35,42:-1,54:-1,60:-.6,68:-.35; join leap $IN $D/h3_leap.blend:3-40 $FLY $D/h3_leap.blend:76-93 fade=10:Left $D/h3_leap.blend:22-3:x1.2 fade=6:Left $OUT pair=52-60:Right; paws leap from=$UP to=$UP land=6 split=0.07 Right=$C Left=$C; mouth leap 1:0:0 16:-4:10 30:-4:20 36:6:25 42:19:30 56:20:30 64:10:25 72:0:10 88:0:0; }
leap_fours(){ C=1:-.35,18:-.35,26:-1,38:-1,44:-.6,52:-.35; join leap_fours $FOUR $D/h3_leap.blend:19-40 $FLY $D/h3_leap.blend:76-93 fade=12:Left $D/fours.blend:0-14 pair=36-44:Right; paws leap_fours from=$DOWN to=$DOWN land=6 split=0.07 Right=$C Left=$C; mouth leap_fours 1:0:0 14:-4:20 20:6:25 26:19:30 40:20:30 48:10:25 56:0:10; }
drop(){ join drop $IN $D/h3_leap.blend:3-20 fade=8:Left $D/fours.blend:0-10; paws drop from=$UP to=$DOWN; mouth drop 1:0:0 12:3:10 20:0:0; }
rise(){ join rise $FOUR $D/h3_leap.blend:20-3:x1.2 fade=6:Left $OUT; paws rise from=$DOWN to=$UP; mouth rise 1:0:0 20:0:0; }
# turn — разворот спиной, дубль 17: кончает в той же стойке лицом назад; поворот тела для игры вынимается при экспорте
turn(){ join turn $IN $D/turn_v30.blend:14-60 fade=8:Left $D/stance.blend:0-11:back settle=33-46:legs; paws turn from=$UP to=$UP back=1 calm=1 ease=17 swing=Left:1,9@7,19@.80~-.25~-.55~.50~-.05~-.86,30@.62~-.32~-.72~.38~0~-.92,50/Right:1,5,9,15@.72~-.45~-.53~.70~-.05~-.71,22@.80~.10~-.59~.62~.50~-.60,31@.62~.15~-.77~.40~.50~-.77,50; mouth turn 1:0:0 8:8:15 20:12:20 34:3:10 46:0:0; }
# Второй круг (2027-01-02): idle — стойка с дыханием по кругу, дубль 21; roar — рёв, дубль 24; hit — вздрог, дубль 29; maul — терзает лежачего: три размашистых удара из-за спины, дубль 34 (четвёртый, недобитый, вырезан).
idle(){ join idle $D/a_idle.blend:0-123; paws idle from=$UP to=$UP loose=Right:-12:1/Left:-12:1; mouth idle 1:0:0 16:5:5 34:1:0 54:6:5 74:1:0 94:5:5 112:1:0 124:0:0; }
roar(){ C=1:-.35,12:-.1,18:-.1,24:-1,76:-1,90:-.35; join roar $IN $D/a_roar.blend:3-104 fade=8:Left $OUT; paws roar from=$UP to=$UP loose=Right:84/Left:84 Right=$C Left=$C; mouth roar 1:0:0 10:-6:0 19:-6:5 25:20:30 36:22:30 48:20:30 60:22:30 72:19:30 86:10:15 98:0:0; }
hit(){ C=1:-.35,8:-.8,14:-.8,26:-.35; join hit $IN $D/a_hit.blend:9-84 fade=10:Left $OUT; paws hit from=$UP to=$UP loose=Right:13:1.1:0.35:0.16/Left:14:1.1:0.35:0.1 Right=$C Left=$C; mouth hit 1:0:0 6:2:10 9:18:30 16:12:30 28:5:15 44:9:20 56:3:5 70:0:0; }
maul(){ join maul $FOUR $D/a_maul2.blend:2-75 $D/a_maul2.blend:76-78:x4 fade=9:Left $D/fours.blend:0-20; paws maul from=$DOWN to=$DOWN air=Right:9-26/Left:27-42/Right:42-56/Left:57-76/Right:70-76:0.06/Left:85-91:0.06 pin=Right:59-69/Right:76-94:end/Left:77-84 Right=1:-.35,12:-1,23:-1,26:.6,34:.1,43:-1,53:-1,56:.6,66:-.35 Left=26:-.35,32:-1,39:-1,42:.6,50:.1,58:-1,72:-1,76:.6,84:-.35; mouth maul 1:0:0 14:6:10 24:22:30 32:8:15 40:22:30 48:8:15 55:22:30 65:8:15 74:22:30 82:8:15 92:0:0; }
# Смерть — дубль 32, чтение из wolf_death (сеть бега знает лежачие позы лучше); dodge — отскок назад на четвереньки, дубль 25, чтение из wolf_dodge2.
death(){ C=1:-.35,8:.3,20:.3,28:-.35,66:-.35,78:-.1; join death $IN $D/b_death.blend:9-106 free=14; paws death from=$UP kneel=15-22 lie=66-75 Right=$C Left=$C; mouth death 1:0:0 5:10:30 11:20:30 20:20:30 28:10:25 40:5:15 56:9:20 64:3:10 70:12:30 80:5:10 96:3:0; }
dodge(){ C=1:-.35,12:-.6,20:-.9,30:-.35; join dodge $IN $D/b_dodge.blend:5-58 fade=14:Left $D/fours.blend:0-18; paws dodge from=$UP to=$DOWN land=6 low=0.26 air=Right:40-48:0.06/Left:46-54:0.06 Right=$C Left=$C; mouth dodge 1:0:0 8:-4:20 16:10:30 28:16:30 36:6:20 50:0:10; }
# Походки по кругу (gait.py): run — галоп, дубль 14 (вид спереди опережал на 3 кадра — view_shift.py; подгонка с w_acc=0.0004); stalk — подкрадывание, дубль 15.
gait(){ n=$1; len=$2; B $T/join.py -- $D/j_$n.blend moving=$3 $D/g_$n.blend:0-$((len*4)); B $T/paws.py -- $D/j_$n.blend $D/w_$n.blend gait=$3 low=0.3; B $T/gait.py -- cut $D/w_$n.blend $D/p_$n.blend $len 2; }
run(){ B $T/gait.py -- $D/run_b.blend $D/g_run.blend 68 12 2 head=14; gait run 12 0.06; mouth run 1:10:25 7:13:25 13:10:25; }
stalk(){ B $T/gait.py -- $D/stalk_v30.blend $D/g_stalk.blend 22 46 2; gait stalk 46 0.012; mouth stalk 1:1:10 24:4:5 47:1:10; }
for m in ${@:-swipe combo low bite leap leap_fours drop rise turn run stalk idle roar hit maul death dodge}; do $m; done
