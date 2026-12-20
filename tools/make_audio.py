"""Downloads the free sound packs and music the game uses and turns them into its files.

Sounds go to Outbreak97/Audio/Sounds/*.m4a (mono, so they can be placed in 3D), music to
Outbreak97/Audio/Music/*.m4a. Every source and its license is in CREDITS.md.

Usage: python3 tools/make_audio.py   (needs ffmpeg)
"""
import shutil
import subprocess
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / "tools/.cache"
SOUNDS = ROOT / "Outbreak97/Audio/Sounds"
MUSIC = ROOT / "Outbreak97/Audio/Music"
OGA = "https://opengameart.org/sites/default/files/"
INCOMPETECH = "https://incompetech.com/music/royalty-free/mp3-royaltyfree/"

PACKS = {
    "zombies": OGA + "zombies.zip",                       # artisticdude, CC0
    "zombienoises": OGA + "zombienoises.zip",             # ianzazz, CC0
    "undead": OGA + "undead-moans.zip",                   # antumdeluge, CC0
    "creature": OGA + "80-CC0-creature-SFX_0.zip",        # rubberduck, CC0
    "guns": OGA + "sounds.zip",                           # Vincent Sevedge (tabasco), CC BY 3.0
    "reload": OGA + "gun_reload_-_starninjas.zip",        # starninjas, CC0
    "sfx100": OGA + "100-CC0-SFX_0.zip",                  # rubberduck, CC0
    "woodmetal": OGA + "100-CC0-wood-metal-SFX.zip",      # rubberduck, CC0
    "steps": OGA + "%5Bkdd%5DDifferentSteps_0.zip",       # tinyworlds, CC0
    "heartbeat.wav": OGA + "heartbeat_slow_0.wav",        # bart, CC0
}

# Kevin MacLeod (incompetech.com), CC BY 4.0
SONGS = {
    "Darkest Child": "Darkest%20Child.mp3",
    "Gathering Darkness": "Gathering%20Darkness.mp3",
    "Night of Chaos": "Night%20of%20Chaos.mp3",
    "Volatile Reaction": "Volatile%20Reaction.mp3",
    "Dark Times": "Dark%20Times.mp3",
    "Darkness Speaks": "Darkness%20Speaks.mp3",
    "Lasting Hope": "Lasting%20Hope.mp3",
}


def fetch():
    CACHE.mkdir(parents=True, exist_ok=True)
    for name, url in PACKS.items():
        target = CACHE / name
        if target.exists():
            continue
        print("Downloading", name)
        if name.endswith(".wav"):
            urllib.request.urlretrieve(url, target)
        else:
            archive = CACHE / f"{name}.zip"
            urllib.request.urlretrieve(url, archive)
            with zipfile.ZipFile(archive) as z:
                z.extractall(target)
            archive.unlink()
    for name, file in SONGS.items():
        target = CACHE / f"{name}.mp3"
        if not target.exists():
            print("Downloading", name)
            urllib.request.urlretrieve(INCOMPETECH + file, target)


def src(path):
    pack, _, file = path.partition("/")
    if not file:
        return CACHE / pack
    matches = [m for m in (CACHE / pack).rglob(file) if "__MACOSX" not in m.parts]
    if not matches:
        raise FileNotFoundError(path)
    return matches[0]


def sound(out, path, af="", start=None, length=None, volume=1.0):
    """One mono sound effect, trimmed of silence and normalised."""
    cmd = ["ffmpeg", "-loglevel", "error", "-y"]
    if start is not None:
        cmd += ["-ss", str(start)]
    if length is not None:
        cmd += ["-t", str(length)]
    cmd += ["-i", str(src(path))]
    filters = [f for f in [af,
                           "silenceremove=start_periods=1:start_threshold=-50dB",
                           "areverse,silenceremove=start_periods=1:start_threshold=-55dB,areverse",
                           "loudnorm=I=-16:TP=-1.5:LRA=11",
                           f"volume={volume}",
                           "afade=t=out:st=0:d=0.01:curve=nofade"] if f]
    cmd += ["-af", ",".join(filters), "-ac", "1", "-ar", "44100", "-c:a", "aac", "-b:a", "96k",
            str(SOUNDS / f"{out}.m4a")]
    subprocess.run(cmd, check=True)


def generated(out, lavfi, af="", seconds=10, stereo=False):
    """A sound made from noise, for ambiences."""
    cmd = ["ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-t", str(seconds), "-i", lavfi]
    if af:
        cmd += ["-af", af]
    cmd += ["-ac", "2" if stereo else "1", "-ar", "44100", "-c:a", "aac", "-b:a", "96k", str(SOUNDS / f"{out}.m4a")]
    subprocess.run(cmd, check=True)


def song(out, name, af="", start=0, length=None):
    cmd = ["ffmpeg", "-loglevel", "error", "-y", "-ss", str(start)]
    if length:
        cmd += ["-t", str(length)]
    cmd += ["-i", str(CACHE / f"{name}.mp3")]
    filters = [f for f in [af, "aformat=channel_layouts=stereo"] if f]
    cmd += ["-vn", "-af", ",".join(filters), "-c:a", "aac", "-b:a", "128k", str(MUSIC / f"{out}.m4a")]
    subprocess.run(cmd, check=True)


# The menu song is meant to sound wrecked: slowed down, crushed to a few bits, wobbling like a chewed-up tape.
DESTROYED = ("asetrate=44100*0.88,aresample=44100,acrusher=bits=6:mode=log:aa=0.6:samples=3:mix=0.85,"
             "vibrato=f=0.6:d=0.25,aeval='tanh(4*val(0))|tanh(4*val(1))':c=stereo,highpass=f=90,lowpass=f=4500,"
             "volume=0.6,alimiter=limit=0.9")

LOW = "asetrate=44100*0.8,aresample=44100"
LOWER = "asetrate=44100*0.68,aresample=44100"
HIGH = "asetrate=44100*1.2,aresample=44100"


def build():
    for d in (SOUNDS, MUSIC):
        shutil.rmtree(d, ignore_errors=True)
        d.mkdir(parents=True)

    # Walkers: slow moans.
    for i, f in enumerate([1, 2, 3, 4, 8, 9, 10, 12], 1):
        sound(f"walker_groan_{i}", f"zombies/zombie-{f}.wav")
    for i in range(1, 5):
        sound(f"walker_groan_{8 + i}", f"undead/undead-{i}.ogg")
    # Runners: short, angry, sped up.
    sound("runner_groan_1", "zombienoises/fastzombie1.ogg")
    for i, f in enumerate([5, 6, 11, 24], 2):
        sound(f"runner_groan_{i}", f"zombies/zombie-{f}.wav", af=HIGH)
    for i in range(1, 4):
        sound(f"runner_groan_{5 + i}", f"creature/grunt_0{i}.ogg", af=HIGH)
    # Crawlers: wet and quiet.
    for i in range(1, 4):
        sound(f"crawler_groan_{i}", f"zombienoises/zombienoise{i}.ogg", af=LOW, volume=0.6)
    for i in range(1, 4):
        sound(f"crawler_groan_{3 + i}", f"creature/eat_0{i}.ogg", af=LOW, volume=0.6)
    # Brutes: deep roars.
    for i in range(1, 4):
        sound(f"brute_groan_{i}", f"creature/roar_0{i}.ogg", af=LOWER)
    for i in range(1, 3):
        sound(f"brute_groan_{3 + i}", f"creature/monster_0{i}.ogg", af=LOWER)
    # Screamers: high shrieks, and the big scream.
    for i, f in enumerate([13, 14, 15, 7], 1):
        sound(f"screamer_groan_{i}", f"zombies/zombie-{f}.wav", af="asetrate=44100*1.35,aresample=44100")
    sound("screamer_scream", "creature/scream_01.ogg")
    sound("screamer_scream_2", "creature/scream_02.ogg")
    # Dying.
    for i in range(1, 6):
        sound(f"zombie_die_{i}", f"creature/hurt_0{i}.ogg", af=LOW)

    # Footsteps of each kind.
    sound("step_walker_1", "steps/gravel.ogg", af="asetrate=44100*0.75,aresample=44100", length=0.5, volume=0.7)
    sound("step_walker_2", "steps/leaves01.ogg", af="asetrate=44100*0.75,aresample=44100", length=0.5, volume=0.7)
    sound("step_runner_1", "steps/gravel.ogg", af=HIGH, length=0.35)
    sound("step_runner_2", "steps/stone01.ogg", af=HIGH, length=0.35)
    sound("step_crawler_1", "steps/leaves02.ogg", af="asetrate=44100*0.55,aresample=44100", volume=0.5)
    sound("step_crawler_2", "steps/mud02.ogg", af="asetrate=44100*0.55,aresample=44100", volume=0.5)
    sound("step_brute_1", "steps/wood01.ogg", af="asetrate=44100*0.5,aresample=44100,bass=g=8")
    sound("step_brute_2", "steps/wood02.ogg", af="asetrate=44100*0.5,aresample=44100,bass=g=8")
    sound("step_player_1", "steps/wood01.ogg", volume=0.6)
    sound("step_player_2", "steps/wood02.ogg", volume=0.6)
    sound("step_player_3", "steps/wood03.ogg", volume=0.6)

    # Weapons.
    sound("pistol_shot", "guns/cz.wav", start=0.18, length=1.3)
    sound("shotgun_shot", "guns/shotty.wav")
    sound("reload_pistol", "reload/gun_reload.1.ogg")
    sound("reload_shotgun", "reload/gun_reload.2.ogg")
    sound("empty_click", "sfx100/switch_02.ogg")
    sound("switch_weapon", "woodmetal/metal_spring_01.ogg", volume=0.7)
    sound("swing", "woodmetal/metal_hit_02.ogg")
    sound("hit_1", "sfx100/hit_01.ogg", volume=0.8)
    sound("hit_2", "sfx100/hit_03.ogg", volume=0.8)

    # Barricades.
    for i, f in enumerate([1, 3, 5, 7], 1):
        sound(f"barricade_hit_{i}", f"woodmetal/wood_hit_0{f}.ogg")
    sound("barricade_break", "woodmetal/wood_breaking_01.ogg")
    sound("barricade_break_2", "woodmetal/wood_breaking_02.ogg")
    for i in range(1, 4):
        sound(f"hammer_{i}", f"woodmetal/hammer_0{i}.ogg")

    # You.
    sound("heartbeat", "heartbeat.wav")
    sound("hurt_1", "sfx100/hit_01.ogg", af="asetrate=44100*0.7,aresample=44100,bass=g=6")
    sound("hurt_2", "creature/breath.ogg", volume=0.8)

    # Scavenging.
    sound("door_open", "woodmetal/door_open_01.ogg")
    sound("search_1", "sfx100/paper_01.ogg")
    sound("search_2", "woodmetal/tools_04.ogg")
    sound("search_3", "woodmetal/misc_03.ogg")
    sound("search_fast_1", "woodmetal/metal_falling_01.ogg")
    sound("search_fast_2", "woodmetal/wood_falling_02.ogg")
    sound("pickup", "woodmetal/keys_02.ogg", volume=0.7)
    sound("radio", "sfx100/noise_01.ogg", length=0.6, volume=0.6)

    # Ambiences, made from filtered noise.
    generated("amb_night", "anoisesrc=color=brown:amplitude=0.4:seed=7",
              af="lowpass=f=500,tremolo=f=0.15:d=0.6,volume=0.5", seconds=20, stereo=True)
    generated("amb_store", "anoisesrc=color=pink:amplitude=0.15:seed=3",
              af="lowpass=f=900,highpass=f=60,volume=0.35", seconds=15, stereo=True)
    generated("amb_building", "anoisesrc=color=brown:amplitude=0.3:seed=5",
              af="lowpass=f=300,tremolo=f=0.1:d=0.5,volume=0.5", seconds=20, stereo=True)
    generated("amb_church", "anoisesrc=color=brown:amplitude=0.25:seed=9",
              af="lowpass=f=400,aecho=0.8:0.8:900:0.4,volume=0.5", seconds=20, stereo=True)

    # Music.
    song("menu", "Darkest Child", af=DESTROYED)
    song("chase", "Volatile Reaction")
    song("day", "Dark Times", af="volume=0.7")
    song("dead", "Darkness Speaks")
    song("rescued", "Lasting Hope")


if __name__ == "__main__":
    fetch()
    build()
    print("Sounds:", len(list(SOUNDS.glob("*.m4a"))), "Music:", len(list(MUSIC.glob("*.m4a"))))
