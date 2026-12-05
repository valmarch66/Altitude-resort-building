#!/bin/bash
# Raccourci vers tools/qa_drive.js : qa_drive.sh tap X Y | drag X0 Y0 X1 Y1 [n] [dt] | shot NOM | wait MS | logs | eval JS | seed FICHIER | reload | title continue|new|scenarios|sandbox|settings|erase|keep|back
# QA_SHOTS = dossier des captures, QP = port du pilote (8938 par défaut).
S=${QA_SHOTS:-out}
P=${QP:-8938}
case "$1" in
  tap) curl -s "localhost:$P/tap?x=$2&y=$3";;
  drag) curl -s "localhost:$P/drag?x0=$2&y0=$3&x1=$4&y1=$5&n=${6:-15}&dt=${7:-30}";;
  seed) curl -s "localhost:$P/seed?f=$2";;
  reload) curl -s "localhost:$P/reload";;
  title) curl -s "localhost:$P/title?b=$2";;
  shot) curl -s "localhost:$P/shot?f=$S/$2.png";;
  wait) curl -s "localhost:$P/wait?ms=$2";;
  logs) curl -s "localhost:$P/logs";;
  eval) curl -s --get "localhost:$P/eval" --data-urlencode "js=$2";;
esac
