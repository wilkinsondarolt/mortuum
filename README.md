# Mortuum

*Mortuum* (Jason Kapalka, 1995) is a freeware Klik & Play game for Windows 3.1. This project
reverse engineers it so it can be played in a modern browser, in two ways:

- **`web/player/`** runs the original game file as is. It is a Klik & Play runtime written in
  JavaScript that reads the frames, objects and events of `MORT10.GAM`.
- **`web/remake/`** is a hand-written version. It uses the same art, sounds and level layouts,
  but the rules are reimplemented directly from the decoded event lists. It adds pause, a help
  screen, a saved high score, a level select and a skippable intro.

`web/index.html` lets you choose between the two.

## Running it

You need the original game first (see below). Then:

    npm install
    npm run export      # writes web/data/ (game.json, image atlas, sounds)
    npm run serve       # http://localhost:8642

To play the original in DOSBox-X instead (`brew install dosbox-x`), run
`tools/play-original.sh`.

## An AI that learns to play

`npm run evolve` evolves a small neural network that plays the remake. Each brain sees the
nearest enemies, missiles, souls and gateways relative to where it is facing, plus walls,
its sword, health, souls and spell. It answers with the keys: drive, turn, swing, cast and
next spell. Every generation, each brain plays the same few games headless in Chromium,
hundreds of times faster than real time. The best brains carry over, and the rest are
replaced by mixed and mutated copies of good ones.

- `web/ai/brain.js`: senses, network and controls, shared by training and watching
- `web/ai/train.html`: the worker page the trainer drives
- `tools/evolve.mjs`: the genetic algorithm. Options: `--gens`, `--pop`, `--seeds`,
  `--workers`, `--minutes`, `--fresh`. It resumes from `web/ai/best.json` unless you
  pass `--fresh`.
- Watch the best brain so far at `remake/index.html?ai` (add `&level=N` to start further in).

## Getting the original

Download it from https://www.old-games.com/download/10419/mortuum ("Easy Setup", 19.1 MB) into
`original/download/`, then:

    7zz x -ooriginal/extracted "original/download/Mortuum (1995).exe"
    cp -R "original/extracted/Mortuum (1995)/games/Mortuum" original/drive_c
    # Windows is set to 640x480; the game wants 800x600:
    perl -pi -e 's/^screen-size=640/screen-size=800/' original/drive_c/WINDOWS/SYSTEM.INI
    python3 tools/extract.py original/drive_c/MORTUUM original/assets

`original/` and `web/data/` are git-ignored. The game's files are not part of this repository.

## Layout

- `tools/knp.py`: readers for the Klik & Play formats (`.GAM`, `.IMG`, `.SND`, `.MTF`), the
  frames and the events.
- `tools/knp_names.py`: the meanings of the conditions, actions and expressions.
- `tools/listing.py`: prints a frame's objects and events; the output is in `docs/events/`.
- `tools/export.py`: turns the game into `web/data/` for the browser.
- `tools/extract.py`: dumps the banks as PNG and WAV files.
- `tools/shot.mjs`: takes a headless screenshot of a page, and can press keys and evaluate
  expressions.
- `docs/FORMAT.md`: the file format.
