#!/usr/bin/env bash
# Подключает Hermes к модели через apiclo.com (Claude Opus 5.5). Запускать САМОМУ в терминале, не через бота:
#   bash podklyuchit_apiclo.sh
# Ключ спрашивается скрытым вводом и пишется только в ~/.hermes/.env (не в чат, не в git).
set -euo pipefail
HH="${HERMES_HOME:-$HOME/.hermes}"
MODEL="${APICLO_MODEL:-claude-opus-5-5}"
command -v hermes >/dev/null 2>&1 || { echo "не найден hermes — сначала поставь Hermes Agent"; exit 1; }

if [ -t 0 ]; then
  printf 'Вставь ключ apiclo (apiclo.com → личный кабинет → API-ключ) и нажми Enter. Символы не видны: '
  read -rs KEY; echo
else
  read -r KEY
fi
[ -n "${KEY:-}" ] || { echo "ключ пустой"; exit 1; }

echo "проверяю ключ…"
code=$(curl -s -o /dev/null -w '%{http_code}' -m 30 -H "Authorization: Bearer $KEY" https://apiclo.com/v1/models || true)
[ "$code" = 200 ] || { echo "apiclo не принял ключ (ответ $code). Проверь ключ и интернет/VPN."; exit 1; }

mkdir -p "$HH"; ENV="$HH/.env"; touch "$ENV"; chmod 600 "$ENV"
grep -v '^APICLO_KEY=' "$ENV" > "$ENV.tmp" || true
printf 'APICLO_KEY=%s\n' "$KEY" >> "$ENV.tmp"
mv "$ENV.tmp" "$ENV"; chmod 600 "$ENV"
unset KEY

hermes config set model.provider custom >/dev/null
hermes config set model.base_url https://apiclo.com/v1 >/dev/null
hermes config set model.default "$MODEL" >/dev/null
hermes config set model.key_env APICLO_KEY >/dev/null
hermes config set model.api_mode chat_completions >/dev/null

echo "проверяю модель…"
body=$(printf '{"model":"%s","max_tokens":20,"messages":[{"role":"user","content":"Ответь одним словом по-русски: ты на связи?"}]}' "$MODEL")
KEYV=$(grep '^APICLO_KEY=' "$ENV" | cut -d= -f2-)
ans=$(curl -s -m 120 https://apiclo.com/v1/chat/completions -H "Authorization: Bearer $KEYV" -H 'Content-Type: application/json' \
      -d "$body" | python3 -c 'import sys,json; print(json.load(sys.stdin)["choices"][0]["message"]["content"].strip())' 2>/dev/null || true)
unset KEYV
if [ -n "$ans" ]; then
  echo "Готово: модель ${MODEL} через apiclo отвечает (${ans}). Hermes настроен на неё."
  echo "Перезапусти шлюз Hermes в отдельном окне терминала, если он уже был запущен."
else
  echo "Настройки записаны, но модель не ответила. Проверь баланс на apiclo.com и интернет/VPN."; exit 1
fi
