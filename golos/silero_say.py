#!/usr/bin/env python3
"""Русский голос для Hermes: Silero TTS (ru), локально на процессоре.

  silero_say.py ВХОД.txt ВЫХОД.wav [голос]

Текст готовится к чтению вслух: даты «23.11» → «двадцать третьего ноября» (после «к» — дательный),
время «10:00» → «десять ноль-ноль», числа → слова, «+» перед гласной — ударение, свои ударения из udareniya.txt.
Переменные окружения: SILERO_MODEL (путь к модели), SILERO_SR (частота, по умолчанию 48000; 24000 вдвое легче),
SILERO_THREADS (потоки процессора, по умолчанию 2), GOLOS_UDARENIYA (путь к словарику).
"""
import os
import re
import sys
import time
import wave
from pathlib import Path

import numpy as np
import torch
from num2words import num2words as _nw

HERE = Path(__file__).resolve().parent
torch.set_num_threads(int(os.environ.get("SILERO_THREADS", "2")))

_MON = ["января", "февраля", "марта", "апреля", "мая", "июня", "июля", "августа", "сентября", "октября",
        "ноября", "декабря"]


def _ord_gen(n, dative=False):
    w = _nw(n, lang="ru", to="ordinal").split()
    last = w[-1]
    if last.endswith("третий"):
        last = last[:-6] + ("третьему" if dative else "третьего")
    else:
        last = last[:-2] + ("ому" if dative else "ого")
    return " ".join(w[:-1] + [last])


def _date(m):
    d, mo, y = int(m.group(2)), int(m.group(3)), m.group(4)
    if not (1 <= d <= 31 and 1 <= mo <= 12):
        return m.group(0)
    pre = m.group(1) or ""
    dat = pre.strip().lower() in ("к", "ко")
    out = pre + _ord_gen(d, dat) + " " + _MON[mo - 1]
    if y:
        out += " " + _ord_gen(int(y)) + " года"
    return out


def _time(m):
    h, mi = int(m.group(1)), m.group(2)
    if h > 23:
        return m.group(0)
    if mi == "00":
        return _nw(h, lang="ru") + " ноль-ноль"
    return _nw(h, lang="ru") + (" ноль " if mi[0] == "0" else " ") + _nw(int(mi), lang="ru")


def norm(txt):
    txt = txt.replace("№", "номер ")
    txt = re.sub(r"(?<=\d)[ \u00a0](?=\d{3}\b)", "", txt)
    txt = re.sub(r"(\b[Кк]о?\s)?(?<![\d.,])([0-3]?\d)\.([01]\d)(?:\.(\d{4}))?(?!\d|[.,]\d)", _date, txt)
    txt = re.sub(r"(?<![\d:])([0-2]?\d):([0-5]\d)(?![\d:])", _time, txt)
    txt = re.sub(r"(\d+),(\d+)", lambda m: _nw(int(m.group(1)), lang="ru") + " и " + _nw(int(m.group(2)), lang="ru"), txt)
    txt = re.sub(r"\d+", lambda m: _nw(int(m.group(0)), lang="ru"), txt)
    return txt


def udareniya(txt):
    # знак ударения U+0301 после гласной → «+» перед ней
    v = "аеёиоуыэюяАЕЁИОУЫЭЮЯ"
    txt = re.sub("([" + v + "])\u0301", r"+\1", txt)
    fp = Path(os.environ.get("GOLOS_UDARENIYA", HERE / "udareniya.txt"))
    fx = {}
    if fp.exists():
        for line in fp.read_text(encoding="utf-8").splitlines():
            if "=" in line and not line.startswith("#"):
                k, val = line.split("=", 1)
                fx[k.strip().lower()] = val.strip()
    if not fx:
        return txt

    def rep(m):
        w = m.group(0)
        if "+" in w:
            return w
        f = fx.get(w.lower())
        if not f:
            return w
        return f[0].upper() + f[1:] if w[0].isupper() and f[0] != "+" else f
    return re.sub(r"[А-Яа-яЁё+]+", rep, txt)


def main():
    src, out = sys.argv[1], sys.argv[2]
    spk = sys.argv[3] if len(sys.argv) > 3 else "xenia"
    txt = Path(src).read_text(encoding="utf-8")
    txt = udareniya(norm(txt))
    txt = txt.replace("%", " процентов").replace("₽", " рублей").replace("*", "").replace("#", "")
    model_path = os.environ.get("SILERO_MODEL", str(HERE / "silero" / "v5_6_ru.pt"))
    sr = int(os.environ.get("SILERO_SR", "48000"))
    m = torch.package.PackageImporter(model_path).load_pickle("tts_models", "model")
    m.to("cpu")
    t = time.time()
    chunks = []
    for para in [p for p in re.split(r"(?<=[.!?])\s+", txt) if p.strip()]:
        a = m.apply_tts(text=para[:900], speaker=spk, sample_rate=sr, put_accent=True, put_yo=True)
        chunks.append(a.numpy())
        chunks.append(np.zeros(int(sr * 0.2), dtype=np.float32))
    a = np.concatenate(chunks)
    with wave.open(out, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes((a * 32767).clip(-32768, 32767).astype("<i2").tobytes())
    print(spk, "synth", round(time.time() - t, 1), "s, audio", round(len(a) / sr, 1), "s", file=sys.stderr)


if __name__ == "__main__":
    main()
