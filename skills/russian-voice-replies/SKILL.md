---
name: russian-voice-replies
description: "Use when the user asks for a voice reply. Mark Russian stress."
version: 1.0.0
author: Hermes Agent
license: MIT
metadata:
  hermes:
    tags: [tts, voice, russian, telegram]
---

# Voice replies in Russian (local Silero)

## When to Use
- The user asks for an answer by voice («ответь голосом», «голосом»), e.g. to listen while driving.
- The user says a word was misread, or wants another voice.

Voice replies go out as Telegram voice messages through `text_to_speech` with provider `silero`: local, free,
no cloud. Send voice when asked, next to the text reply. Tables, links and files stay in the text.

## Setup
- Silero TTS v5.6 ru on the CPU, voice `xenia` by default.
- Wrapper: `~/.hermes/tools/golos/say.sh <text.txt> <out.ogg|mp3|wav> [xenia|kseniya|baya|aidar|eugene]`.
- Config: `tts.provider: silero`, `tts.providers.silero` is a command provider with `output_format: ogg` and
  `voice_compatible: true`; `tts.use_gateway: false` (with `true`, speech silently goes to a cloud gateway).

## Writing text for speech
- Put `+` before the stressed vowel in every ambiguous or rare word: homographs (зам+ок / з+амок, мук+а / м+ука,
  в ср+еду, на двер+и), names, terms. Silero honors `+`; its own auto-stress misses homographs.
- Permanent fixes go to `~/.hermes/tools/golos/udareniya.txt` (`слово=сл+ово`). Add a word whenever the user
  says it was misread.
- `silero_say.py` turns dates (`23.11`) into words (dative after «к»), times (`10:00`) into «десять ноль-ноль» and
  other numbers into words. Numbers are not inflected for case, so write tricky numerals in words yourself.
- No tables, links, paths or markdown in speech. Short plain sentences. Write Latin words in Cyrillic.

## Procedure
1. Write the spoken text by the rules above.
2. Call `text_to_speech` and use its `media_tag` as returned.
3. If the tool fails, run the wrapper yourself, check the file is nonempty
   (`ffprobe -v error -show_entries format=duration -of json <file.ogg>`), and attach it with
   `[[audio_as_voice]]` above `MEDIA:/absolute/path`.

## Choosing a voice
Record one fixed text with homographs, a name, a date, a time and a sum on each candidate, send each as its own
labelled voice message, and let the user choose by ear.
