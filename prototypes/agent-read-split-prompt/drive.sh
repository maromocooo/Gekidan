#!/usr/bin/env bash
# p2〜p6 を 2 本ずつ回す（p4 の擬似端末は単独で）。それぞれの結果のディレクトリを 1 行ずつ出す。
HERE="$(cd "$(dirname "$0")" && pwd)"
pair() { bash "$HERE/run.sh" $1 & a=$!; bash "$HERE/run.sh" $2 & b=$!; wait $a; wait $b; }
pair "p2" "p3"
bash "$HERE/run.sh" p4
pair "p5r 1" "p5r 2"
pair "p5r 3" "p5r 4"
pair "p5r 5" "p5w 1"
pair "p5w 2" "p5w 3"
bash "$HERE/run.sh" p6
