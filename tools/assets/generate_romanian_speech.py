"""Bake Romanian word recordings for offline gameplay. Requires edge-tts==7.4.2 and FFmpeg.
Run from the project root: python tools/assets/generate_romanian_speech.py --ffmpeg <path>
Only Romanian dictionary text is sent to the speech service; no player data.
The game itself never makes speech-service requests.
"""
import argparse
import asyncio
import json
from pathlib import Path
import shutil
import subprocess
import unicodedata

ROOT = Path(__file__).resolve().parents[2]
VOICE = "ro-RO-AlinaNeural"
RATE = "-20%"

def entries():
    lines = (ROOT / "data/words/romanian_bank.gd").read_text(encoding="utf-8").splitlines()
    records = [json.loads(line.strip().rstrip(",")) for line in lines if line.strip().startswith("{")]
    return [record for record in records if "answer" in record]

async def main():
    import edge_tts
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", default=shutil.which("ffmpeg"))
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    if not args.ffmpeg:
        parser.error("FFmpeg is required; supply --ffmpeg.")
    output = ROOT / "assets/audio/speech/ro"
    cache = ROOT / ".godot/verification/romanian-raw"
    output.mkdir(parents=True, exist_ok=True)
    cache.mkdir(parents=True, exist_ok=True)
    semaphore = asyncio.Semaphore(2)
    async def bake(entry):
        final = output / (entry["id"] + ".ogg")
        if final.exists() and not args.force:
            print("Kept " + entry["id"], flush=True)
            return
        async with semaphore:
            raw = cache / (entry["id"] + ".mp3")
            text = unicodedata.normalize("NFC", entry["answer"].lower())
            for attempt in range(3):
                try:
                    await edge_tts.Communicate(text, VOICE, rate=RATE, pitch="-1Hz").save(str(raw))
                    break
                except Exception:
                    if attempt == 2:
                        raise
                    await asyncio.sleep(1 + attempt)
            temporary = cache / (entry["id"] + ".ogg")
            subprocess.run([args.ffmpeg, "-hide_banner", "-loglevel", "error", "-y",
                            "-i", str(raw), "-af", "loudnorm=I=-19:TP=-3:LRA=7",
                            "-ar", "24000", "-ac", "1", "-c:a", "libvorbis",
                            "-q:a", "4", str(temporary)], check=True)
            temporary.replace(final)
            print("Baked " + entry["id"], flush=True)
    catalog = entries()
    assert len({entry["id"] for entry in catalog}) == len(catalog), "Duplicate speech IDs."
    await asyncio.gather(*(bake(entry) for entry in catalog))
    # Regenerate the preloads too, so a dictionary addition cannot be silent in-game.
    bank = 'extends RefCounted\n## Offline Romanian recordings: AlinaNeural, rate -20%, 24 kHz mono Vorbis.\nconst CLIPS := {\n'
    for entry in catalog:
        key = json.dumps(entry["id"])
        source = json.dumps("res://assets/audio/speech/ro/" + entry["id"] + ".ogg")
        bank += "\t" + key + ": preload(" + source + "),\n"
    bank += "}\n"
    (ROOT / "scripts/audio/speech_bank.gd").write_bytes(bank.encode("utf-8"))
    print("Romanian speech bank complete.", flush=True)

if __name__ == "__main__":
    asyncio.run(main())
