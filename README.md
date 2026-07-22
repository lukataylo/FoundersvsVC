# PitchWingman

A native macOS live pitch wingman — built for the Antler "Founders vs VCs" hackathon (Challenge 02: *The Difficult Conversation*).

A founder screen-shares a deck rendered by the app while pitching a sceptical investor. PitchWingman listens to the call, and **silently patches the slides you haven't reached yet** — it never touches the slide on screen. Plus a founder-only **Coach HUD** that reads the investor's vocal arousal in real time (labeled as arousal/conviction, never lie detection).

## How it works

- **Deck + live patching** — slides are data (`Resources/deck.json`); `DeckStore.apply()` is the single guardrail that only ever edits slides *ahead* of the current one.
- **Local capture (no Recall)** — ScreenCaptureKit for the investor's system audio, AVAudioEngine for your mic, on-device Apple Speech (`SpeechTranscriber`) for transcription. No bot, no ngrok.
- **The brain** — transcript → gap detection (Anthropic Haiku) → small grounded patch (Sonnet). Falls back to deterministic **on-rails trigger phrases** (say "forecast", "churn", "moat"…) that need no API key.
- **Coach HUD** — investor audio → Hume prosody → arousal cards in a floating panel excluded from the screen-share.

## Run

```bash
bash scripts/run.sh        # builds, wraps into PitchWingman.app (mic/screen entitlements), launches
```

First launch prompts for Microphone + Screen Recording. Screen Recording needs a relaunch.

## Config

Secrets are read from `~/.pitchwingman.env` (never committed):

```
ANTHROPIC_API_KEY=
HUME_API_KEY=
HUME_SECRET_KEY=
EXA_API_KEY=
```

Without an Anthropic key, the on-rails trigger phrases still drive the demo.
