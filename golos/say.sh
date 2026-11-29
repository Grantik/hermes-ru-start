#!/bin/bash
# Русский голос для Hermes (Silero, локально): say.sh <вход.txt> <выход.(ogg|mp3|wav)> [голос]
# Голоса: xenia (по умолчанию), kseniya, baya, aidar, eugene.
set -e
G="$(cd "$(dirname "$0")" && pwd)"
IN="$1"; OUT="$2"; SPK="${3:-xenia}"
W="$(mktemp "${TMPDIR:-/tmp}/golos.XXXXXX").wav"
export SILERO_SR="${SILERO_SR:-24000}"   # 24 кГц хватает для речи и вдвое легче для процессора
FF="$(command -v ffmpeg || echo /usr/local/bin/ffmpeg)"
nice -n 15 "$G/venv/bin/python" "$G/silero_say.py" "$IN" "$W" "$SPK" 2>/dev/null
case "$OUT" in
  *.wav) mv "$W" "$OUT";;
  *.mp3) "$FF" -loglevel error -y -i "$W" -b:a 64k "$OUT"; rm -f "$W";;
  *)     "$FF" -loglevel error -y -i "$W" -c:a libopus -b:a 32k "$OUT"; rm -f "$W";;
esac
