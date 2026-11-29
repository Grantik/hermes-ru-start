#!/usr/bin/env bash
# Hermes по-русски: ставит голос (Silero) и расшифровку (faster-whisper), навык и SOUL, прописывает config.yaml.
# Запуск из папки репозитория:  bash ustanovit.sh
# Повторный запуск безопасен: готовое не перекачивает.
set -euo pipefail
cd "$(dirname "$0")"
REPO="$(pwd)"
HH="${HERMES_HOME:-$HOME/.hermes}"
T="$HH/tools"
log() { printf '\n== %s\n' "$*"; }
die() { printf '\nОШИБКА: %s\n' "$*" >&2; exit 1; }

command -v hermes >/dev/null 2>&1 || die "не найден hermes — сначала поставь Hermes Agent (https://hermes-agent.nousresearch.com/docs)"
command -v ffmpeg >/dev/null 2>&1 || die "нет ffmpeg. Mac: brew install ffmpeg; Ubuntu/Debian: sudo apt install ffmpeg"
PY=""
for c in python3.12 python3.13 python3.11 python3.10 python3; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)' 2>/dev/null; then PY="$(command -v "$c")"; break; fi
done
[ -n "$PY" ] || die "нужен Python 3.10 или новее"
mkdir -p "$T/golos/silero" "$T/rasshifrovka/whisper" "$HH/skills/productivity"

log "1/5 Голос: файлы и окружение"
cp "$REPO/golos/silero_say.py" "$REPO/golos/say.sh" "$T/golos/"
chmod +x "$T/golos/say.sh"
[ -f "$T/golos/udareniya.txt" ] || cp "$REPO/golos/udareniya.txt" "$T/golos/"
[ -x "$T/golos/venv/bin/python" ] || "$PY" -m venv "$T/golos/venv"
"$T/golos/venv/bin/python" -m pip install -q --upgrade pip
"$T/golos/venv/bin/python" -m pip install -q --index-url https://download.pytorch.org/whl/cpu torch \
  || "$T/golos/venv/bin/python" -m pip install -q torch
"$T/golos/venv/bin/python" -m pip install -q omegaconf num2words numpy
# Старый PyTorch (на Intel-Mac новее 2.2 нет) не работает с NumPy 2 — тогда ставим NumPy 1.x.
if ! "$T/golos/venv/bin/python" -c "import torch, numpy; torch.zeros(1).numpy()" 2>/dev/null; then
  "$T/golos/venv/bin/python" -m pip install -q "numpy<2"
fi
if [ ! -s "$T/golos/silero/v5_6_ru.pt" ]; then
  echo "качаю модель голоса (~150 МБ)"
  ok=""
  for i in $(seq 1 12); do
    if curl -fL --retry 3 --retry-all-errors --connect-timeout 30 -C - -o "$T/golos/silero/v5_6_ru.pt.part" \
        https://models.silero.ai/models/tts/ru/v5_6_ru.pt; then ok=1; break; fi
    echo "  обрыв связи, попытка $i из 12 — продолжаю с места"; sleep 5
  done
  [ -n "$ok" ] || die "не скачалась модель голоса с models.silero.ai — проверь интернет/VPN и запусти ustanovit.sh ещё раз (докачает с места)"
  mv "$T/golos/silero/v5_6_ru.pt.part" "$T/golos/silero/v5_6_ru.pt"
fi

log "2/5 Расшифровка: файлы, окружение и модель"
cp "$REPO/rasshifrovka/stt.py" "$T/rasshifrovka/"
[ -x "$T/rasshifrovka/venv/bin/python" ] || "$PY" -m venv "$T/rasshifrovka/venv"
"$T/rasshifrovka/venv/bin/python" -m pip install -q --upgrade pip
"$T/rasshifrovka/venv/bin/python" -m pip install -q faster-whisper numpy
echo "качаю модель расшифровки (~1,6 ГБ, один раз)"
ok=""
for i in $(seq 1 8); do
  if HF_HUB_DISABLE_PROGRESS_BARS=1 "$T/rasshifrovka/venv/bin/python" -c \
      "from faster_whisper.utils import download_model; download_model('large-v3-turbo', cache_dir='$T/rasshifrovka/whisper')"; then ok=1; break; fi
  echo "  обрыв связи, попытка $i из 8 — продолжаю с места"; sleep 10
done
[ -n "$ok" ] || die "не скачалась модель расшифровки с huggingface.co — проверь интернет/VPN и запусти ustanovit.sh ещё раз"

log "3/5 Навык и характер"
rm -rf "$HH/skills/productivity/russian-voice-replies"
cp -R "$REPO/skills/russian-voice-replies" "$HH/skills/productivity/"
if [ -f "$HH/SOUL.md" ] && ! cmp -s "$REPO/SOUL.md" "$HH/SOUL.md"; then
  cp "$HH/SOUL.md" "$HH/SOUL.md.bak.$(date +%Y%m%d%H%M%S)"
fi
cp "$REPO/SOUL.md" "$HH/SOUL.md"

log "4/5 Настройки Hermes"
hermes config set stt.enabled true
hermes config set stt.provider local_command
hermes config set stt.language ru
hermes config set tts.provider silero
hermes config set tts.use_gateway false
hermes config set --force tts.providers.silero.type command
hermes config set --force tts.providers.silero.command "$T/golos/say.sh {input_path} {output_path} xenia"
hermes config set --force tts.providers.silero.output_format ogg
hermes config set --force tts.providers.silero.voice_compatible true
hermes config set --force tts.providers.silero.timeout 300
ENV="$HH/.env"; touch "$ENV"; chmod 600 "$ENV"
LINE="HERMES_LOCAL_STT_COMMAND='$T/rasshifrovka/venv/bin/python $T/rasshifrovka/stt.py {input_path} --output_dir {output_dir} --language {language} --model {model}'"
grep -v '^HERMES_LOCAL_STT_COMMAND=' "$ENV" > "$ENV.tmp" || true
printf '%s\n' "$LINE" >> "$ENV.tmp"
mv "$ENV.tmp" "$ENV"; chmod 600 "$ENV"

log "5/5 Проверка: озвучить фразу и расшифровать обратно"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/hermes-ru.XXXXXX")"
printf '%s\n' "Привет! Это проверка голоса. З+амок на двери, встреча в ср+еду в 10:00." > "$TMP/fraza.txt"
"$T/golos/say.sh" "$TMP/fraza.txt" "$TMP/proverka.ogg"
[ -s "$TMP/proverka.ogg" ] || die "голос не создал файл"
"$T/rasshifrovka/venv/bin/python" "$T/rasshifrovka/stt.py" "$TMP/proverka.ogg" --output_dir "$TMP" --language ru
[ -s "$TMP/proverka.txt" ] || die "расшифровка не создала текст"
echo "Сказал:      $(cat "$TMP/fraza.txt")"
echo "Распознал:   $(cat "$TMP/proverka.txt")"
printf '\nГотово. Послушать тестовую запись: %s\nДальше перезапусти шлюз Hermes в отдельном окне терминала (README, раздел «Как поставить») и пришли боту голосовое.\n' "$TMP/proverka.ogg"
