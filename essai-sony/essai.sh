#!/bin/bash
# lance la vraie application dans l'émulateur et avance dans une rediffusion
cd "$(dirname "$0")"; S=../sortie; mkdir -p $S; P=fr.aliandpro.ondatv
adb root; sleep 4; adb wait-for-device; adb install -r -g ../t.apk 2>&1 | tail -2 | tee -a $S/journal.txt
adb shell settings put global window_animation_scale 0; adb logcat -c; (adb logcat -v time > $S/logcat.txt &) 
adb shell am start -n $P/.MainActivity; sleep 45; adb exec-out screencap -p > $S/00-accueil.png
joue() { # nom id ext rl
 U="http://10.0.2.2:8991/timeshift/u/p/62/2026-12-30:10-00/$2.$3"; N=$(date +%s); RS=$(( (N-10800)*1000 )); RE=$(( RS+780000 ))
 L="[{\"n\":\"Sport Un\",\"u\":\"$U\",\"g\":\"Replay\",\"rt\":\"Match\",\"rc\":\"Sport Un\",\"rs\":$RS,\"re\":$RE,\"ro\":0}]"
 echo "$L" > /tmp/l.json; adb push /tmp/l.json /data/local/tmp/l.json >/dev/null
 adb shell "am start -n $P/.PlayerActivity --es url '$U' --es title 'Sport Un' --es list '$L' --ei index 0 --es epgBase ''"
 sleep 25; adb exec-out screencap -p > $S/$1-1.png; for i in 1 2 3; do adb shell input keyevent 22; sleep 0.4; done; sleep 3; adb exec-out screencap -p > $S/$1-2.png; sleep 12; adb exec-out screencap -p > $S/$1-3.png
 for i in 1 2 3 4 5 6 7 8 9 10 11 12; do adb shell input keyevent 22; done; adb shell input keyevent 19; adb shell input keyevent 19; sleep 14; adb exec-out screencap -p > $S/$1-4.png; adb shell input keyevent 21; adb shell input keyevent 21; sleep 12; adb exec-out screencap -p > $S/$1-5.png
 echo "== $1 : $(adb shell pidof $P)" | tee -a $S/journal.txt; adb shell dumpsys activity activities | grep -E "mResumedActivity|ResumedActivity" | head -2 | tee -a $S/journal.txt; adb shell dumpsys meminfo $P | grep -E "TOTAL|Native Heap|Graphics" | head -4 | tee -a $S/journal.txt; adb shell input keyevent 4; sleep 4
}
joue ts 9 ts; joue hls 8 m3u8
[ -f suite.sh ] && . ./suite.sh
grep -E "Process: fr.aliandpro|Force finishing activity fr.aliandpro|fr.aliandpro.ondatv .*has died|ANR in fr.aliandpro|>>> fr.aliandpro|Low on memory|lowmemorykiller.*aliandpro" -B3 -A45 $S/logcat.txt | head -600 > $S/plantages.txt; wc -l $S/plantages.txt | tee -a $S/journal.txt; true
