# 31.3 : l'onglet Film de la fiche : revoir un but, voir le résultat, caler la minute
fiche() { # nom id ext
 U="http://10.0.2.2:8991/timeshift/u/p/13/2026-12-27:14-00/$2.$3"; RS=$(date -d 2026-12-27T14:12:24Z +%s)000; RE=$((RS+780000)); L="[{\"n\":\"Sport Un\",\"u\":\"$U\",\"g\":\"Replay\",\"rt\":\"Football : Championnat | Port-Azur / Vallombre $1\",\"rc\":\"Sport Un\",\"rs\":$RS,\"re\":$RE,\"ro\":0,\"c\":\"Football\"}]"
 echo "$L" > /tmp/l.json; adb shell "am start -n $P/.PlayerActivity --es url '$U' --es title 'Sport Un' --es list '$(echo "$L" | sed 's/|/-/')' --ei index 0 --es epgBase ''"; sleep 30; adb shell input keyevent 19; sleep 3; adb exec-out screencap -p > $S/$1-0.png; sleep 14; adb exec-out screencap -p > $S/$1-1.png
 adb shell input keyevent 183; sleep 14; adb exec-out screencap -p > $S/$1-2.png; adb shell input keyevent 23; sleep 3; adb exec-out screencap -p > $S/$1-3.png; sleep 12; adb exec-out screencap -p > $S/$1-4.png
 for i in 1 2 3 4 5 6; do adb shell input keyevent 19; done; adb shell input keyevent 23; sleep 3; adb exec-out screencap -p > $S/$1-5.png; adb shell input keyevent 23; sleep 2; adb shell input keyevent 20; adb shell input keyevent 23; sleep 3; adb exec-out screencap -p > $S/$1-6.png; adb shell input keyevent 23; sleep 3; adb exec-out screencap -p > $S/$1-7.png
 echo "== $1 : $(adb shell pidof $P)" | tee -a $S/journal.txt; adb shell input keyevent 4; sleep 4
}
fiche fihls 8 m3u8; fiche fits 9 ts
