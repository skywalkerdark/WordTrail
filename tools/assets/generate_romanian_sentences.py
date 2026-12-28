"""Bake full Romanian bonus sentences with the established offline Alina voice.
Uses the same edge-tts==7.4.2 and FFmpeg workflow as individual words.
Only authored course sentences are sent; the app never contacts a speech service.
"""
import argparse
import asyncio
import json
from pathlib import Path
import re
import shutil
import subprocess
import sys
import unicodedata
from generate_romanian_speech import entries, VOICE, RATE, ROOT


def sentences():
    words = {item["id"]: item["answer"].lower() for item in entries()}
    result = {}
    for line in (ROOT / "data/words/romanian_sentences.gd").read_text(encoding="utf-8").splitlines():
        match = re.match(r'^\s*"(ro_[^"]+)": (.*),$', line)
        if match:
            item = json.loads(match[2])
            assert item["ro"].count("{word}") == 1
            result[match[1]] = unicodedata.normalize("NFC", item["ro"].replace("{word}",words[match[1]]))
    assert set(result) == set(words), "Every course word needs a complete sentence."
    return result


async def main():
    sys.stdout.reconfigure(encoding="utf-8")
    import edge_tts
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--ffmpeg", default=shutil.which("ffmpeg"))
    parser.add_argument("--only", nargs="*")
    parser.add_argument("--force", action="store_true")
    args = parser.parse_args()
    if not args.ffmpeg:
        import imageio_ffmpeg
        args.ffmpeg = imageio_ffmpeg.get_ffmpeg_exe()
    output = ROOT / "assets/audio/speech/ro_sentences"
    cache = ROOT / ".godot/verification/romanian-sentences-raw"
    output.mkdir(parents=True,exist_ok=True)
    cache.mkdir(parents=True,exist_ok=True)
    manifest_path = output / "manifest.json"
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {}
    catalog = sentences()
    selected = catalog if args.only is None else {key:catalog[key] for key in args.only}
    semaphore = asyncio.Semaphore(2)
    async def bake(key,text):
        final = output / (key+".ogg")
        metadata = {"text":text,"voice":VOICE,"rate":RATE,"pitch":"-1Hz"}
        if final.exists() and manifest.get(key) == metadata and not args.force:
            print("Kept "+key,flush=True)
            return
        async with semaphore:
            raw = cache / (key+".mp3")
            for attempt in range(3):
                try:
                    await edge_tts.Communicate(text,VOICE,rate=RATE,pitch="-1Hz").save(str(raw))
                    break
                except Exception:
                    if attempt == 2: raise
                    await asyncio.sleep(1+attempt)
            temporary = cache / (key+".ogg")
            subprocess.run([args.ffmpeg,"-hide_banner","-loglevel","error","-y","-i",str(raw),
                            "-af","loudnorm=I=-19:TP=-3:LRA=7","-ar","24000","-ac","1",
                            "-c:a","libvorbis","-q:a","4",str(temporary)],check=True)
            temporary.replace(final)
            manifest[key] = metadata
            # No await between writes: retain each completed clip across retries.
            manifest_path.write_bytes((json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode("utf-8"))
            print("Baked "+key+": "+text,flush=True)
    await asyncio.gather(*(bake(key,text) for key,text in selected.items()))
    if all((output/(key+".ogg")).is_file() and manifest.get(key,{}).get("text") == text for key,text in catalog.items()):
        bank = 'extends RefCounted\n## Full offline Romanian sentences: AlinaNeural, -20%, 24 kHz mono Vorbis.\nconst CLIPS := {\n'
        for key in catalog:
            bank += '\t'+json.dumps(key)+': preload('+json.dumps('res://assets/audio/speech/ro_sentences/'+key+'.ogg')+'),\n'
        bank += '}\n'
        (ROOT/"scripts/audio/sentence_speech_bank.gd").write_bytes(bank.encode("utf-8"))
        print("ROMANIAN SENTENCE SPEECH: 100 complete recordings",flush=True)
    else:
        print("Selected clips ready; run without --only to finish the bank.",flush=True)


if __name__ == "__main__": asyncio.run(main())
