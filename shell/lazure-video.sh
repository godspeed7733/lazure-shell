#!/usr/bin/env bash
set -u
dur() { ffprobe -v error -show_entries format=duration -of csv=p=0 "$1"; }
case "${1:-}" in
  thumb) ffmpeg -v error -y -i "$2" -frames:v 1 -vf "scale='min(800,iw)':-2" "$3" </dev/null ;;
  strip)
    mkdir -p "$3"; d="$(dur "$2")"
    for i in $(seq 0 $(($4 - 1))); do
      t="$(awk -v d="$d" -v i="$i" -v n="$4" 'BEGIN { print d * (i + 0.5) / n }')"
      ffmpeg -v error -y -ss "$t" -i "$2" -frames:v 1 -vf scale=-2:112 "$3/$i.jpg" </dev/null && echo "$3/$i.jpg"
    done ;;
  trim)
    tmp="$(dirname "$2")/.trim-$$.${2##*.}"; trap 'rm -f "$tmp"' EXIT
    len="$(awk -v a="$3" -v b="$4" 'BEGIN { print b - a }')"
    if [ "$3" = 0 ]; then enc=(-c copy); else enc=(-c:v libx264 -preset veryfast -crf 18 -c:a aac -b:a 192k); fi
    ffmpeg -v error -y -ss "$3" -i "$2" -t "$len" "${enc[@]}" -movflags +faststart -progress pipe:1 "$tmp" </dev/null | sed -un 's/^out_time_us=\([0-9]*\).*/\1/p' | awk '{ print $1 / 1000000; fflush() }'
    [ "${PIPESTATUS[0]}" = 0 ] && [ -n "$(dur "$tmp")" ] && mv -f "$tmp" "$2" ;;
  *) echo "usage: lazure-video thumb <video> <image> | strip <video> <dir> <n> | trim <video> <from> <to>"; exit 1 ;;
esac
