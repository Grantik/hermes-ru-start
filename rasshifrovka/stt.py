#!/usr/bin/env python3
"""Голосовые в текст для Hermes (HERMES_LOCAL_STT_COMMAND): faster-whisper large-v3-turbo, int8, на процессоре.

  stt.py ВХОД --output_dir ПАПКА [--language ru] [--model large-v3-turbo]

Пишет ПАПКА/<имя>.txt. Модель лежит рядом, в whisper/. Звук декодирует ffmpeg (16 кГц, моно): встроенный
декодер faster-whisper на части систем ломается из-за версии PyAV.
"""
import argparse
import os
import pathlib
import shutil
import subprocess

import numpy as np

R = pathlib.Path(__file__).resolve().parent
FFMPEG = shutil.which("ffmpeg") or "/usr/local/bin/ffmpeg"

ap = argparse.ArgumentParser()
ap.add_argument("input")
ap.add_argument("--output_dir", required=True)
ap.add_argument("--language", default="ru")
ap.add_argument("--model", default="large-v3-turbo")
a = ap.parse_args()

# Шлюз по умолчанию подставляет модель «base» — берём large-v3-turbo, она в разы лучше для русского.
model = os.environ.get("RASSHIFROVKA_MODEL") or ("large-v3-turbo" if a.model in ("", "base") else a.model)

from faster_whisper import WhisperModel  # noqa: E402

m = WhisperModel(model, device="cpu", compute_type="int8", cpu_threads=os.cpu_count() or 4,
                 download_root=str(R / "whisper"))
pcm = subprocess.run([FFMPEG, "-nostdin", "-v", "error", "-i", a.input, "-f", "s16le", "-ac", "1", "-ar", "16000", "-"],
                     check=True, capture_output=True).stdout
audio = np.frombuffer(pcm, np.int16).astype(np.float32) / 32768.0
segs, _ = m.transcribe(audio, language=a.language or "ru", vad_filter=True, beam_size=5)
text = " ".join(s.text.strip() for s in segs).strip()
out = pathlib.Path(a.output_dir) / (pathlib.Path(a.input).stem + ".txt")
out.write_text(text + "\n", encoding="utf-8")
