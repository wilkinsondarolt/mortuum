# Mortuum

*Mortuum* (Jason Kapalka, 1995) is a freeware Klik & Play game for Windows 3.1. This project
reverse engineers it so it can be played today, in three ways:

- **`web/player/`** runs the original game file as is, in the browser. It is a Klik & Play
  runtime written in JavaScript that reads the frames, objects and events of `MORT10.GAM`.
- **`godot/`** is a hand-written remake in Godot 4. It uses the original's sounds, level layouts and
  art, and the rules are reimplemented directly from the decoded event lists. It adds pause, a help screen, a saved high score and a skippable intro.
- **`godot3d/`** reimagines the remake in 3D: a third-person skull in low-poly arenas built from
  each level's wall layout, with jump, dash and a weapon you can swap between hands. Spearmen
  poke, crossbowmen shoot, magicians blink and cast, as in the original, and its title,
  hourglass, gateway banner and game-over screen are the original's too.

Both remakes come in two looks: **the skeleton king** of our concept art (a crowned skull with one
pale eye, a fur mantle and a gold-hemmed cape; in 3D, a snowy night) and **the 1995 look** (the
red-hooded skull). Press **V** to switch, at any moment; the choice is remembered. `--classic`
or `--king` pick one for a single run. Only the look changes, never the rules. In 2D every
image of the king's look is new: the player; his enemies (a winter army of spearmen, crossbowmen
and magicians, and a white-winged angel); the spells, souls, potions, doors, sparks and blood; the
HUD, panel, logo and title; the game-over screen's snow and numbers; and every arena, turned to a
snowy night. The texts take his colours. The original's images still do the colliding.
`tools/skin2d.py` draws the sprites and `tools/arena2d.py` the backgrounds. In 3D the king's look
dresses everything too: his enemies in winter cloth with fur collars, a gold-armoured angel, souls
of soul-light, gold-ringed potions, soul-lit portcullis doors, the 2D winter arenas on the floor
and walls of dark slate with snow lying on them; the HUD, menus and screens turn to slate,
gold and soul-light, with the 2D king's sprites on the title and the game-over screen. Both
remakes also hear the king's look: `tools/sound_king.py` remakes every sound from the original's
into a frozen night (his own voice deeper and hollow, his foes' breath frosting in a cold yard,
blows cracking like ice, swings as gusts, spells ringing with bells, a great bell tolling as a game
starts). Being made from the original's recordings, they live in `web/data/sounds_king/` beside
the export, not in the repository.

## Running it

You need the [original game](#getting-the-original) first. Then:

    npm install
    npm run export      # writes web/data/ (game.json, image atlas, sounds), which every version reads,
                        # and the king's sounds made from them (npm run sounds remakes only those)

The original, in the browser:

    npm run serve       # http://localhost:8642

The remake needs [Godot 4](https://godotengine.org/) (tested with 4.7) as `godot` on your PATH:

    godot --headless --path godot --import     # once after cloning; the same for godot3d
    godot --path godot              # add -- --level N to start further in; V switches the look
    godot --headless --path godot --script res://tests/smoke.gd    # quick checks of the rules

The 3D version:

    godot --path godot3d            # mouse turns and swings, WASD moves, Space jumps,
                                    # Shift dashes, F swaps hands, Q/E spells, 1-3 or wheel weapons,
                                    # V the look
    godot --path godot3d -- --demo --level 1     # watch a simple bot play
    # headless checks: combat, title menu, animation, game over, the bot...
    godot --headless --path godot3d --fixed-fps 60 -- --selftest

You can also open `godot/` in the Godot editor. The remake reads `web/data/` from next to the
project; `--data DIR` or `MORTUUM_DATA` point it elsewhere.

To play the original in DOSBox-X instead (`brew install dosbox-x`), run
`tools/play-original.sh`. It needs the [download with Windows 3.1](#with-windows-31-for-dosbox-x).

## An AI that learns to play

`npm run evolve` evolves an AI that plays the remake. It is a hand-written strategy with 24
knobs (how close to fight, when to swing, when to fetch souls, when to cast Gate...), and
evolution tunes the knobs. Every generation, each brain plays the same few games in headless
Godot workers, about a hundred times faster than real time. The best brains carry over, and the
rest are replaced by mixed and mutated copies of good ones.

- `godot/ai/brain.gd`: the strategy and its genes, shared by training and watching
- `tools/evolve.mjs`: the genetic algorithm. Options: `--gens`, `--pop`, `--seeds`,
  `--workers`, `--minutes`, `--fresh`. It resumes from `godot/ai/best.json` unless you
  pass `--fresh`.
- Watch the best brain so far with `godot --path godot -- --ai` (add `--level N` to start further
  in, or `--seed N` to replay a game the trainer saw).

## Getting the original

The game is on the Internet Archive: https://archive.org/details/MORTUUM (1.1 MB). This is all
you need for the browser player and both remakes:

    mkdir -p original/download original/drive_c
    curl -L -o original/download/MORTUUM.zip https://archive.org/download/MORTUUM/MORTUUM.zip
    unzip original/download/MORTUUM.zip -d original/drive_c

That puts `MORT10.GAM` and the rest in `original/drive_c/MORTUUM`, where `npm run export` looks
for them. To also dump the art and sounds as PNG and WAV files:

    python3 tools/extract.py original/drive_c/MORTUUM original/assets

### With Windows 3.1, for DOSBox-X

`tools/play-original.sh` also needs Windows 3.1, which the archive.org copy does not include.
For that, download https://www.old-games.com/download/10419/mortuum ("Easy Setup", 19.1 MB) into
`original/download/`. It has the same game files, so it can replace the download above:

    7zz x -ooriginal/extracted "original/download/Mortuum (1995).exe"
    mkdir -p original/drive_c
    cp -R "original/extracted/Mortuum (1995)/games/Mortuum/." original/drive_c
    # Windows is set to 640x480; the game wants 800x600:
    perl -pi -e 's/^screen-size=640/screen-size=800/' original/drive_c/WINDOWS/SYSTEM.INI

`original/` and `web/data/` are git-ignored. The game's files are not part of this repository.

## Layout

- `tools/knp.py`: readers for the Klik & Play formats (`.GAM`, `.IMG`, `.SND`, `.MTF`), the
  frames and the events.
- `tools/knp_names.py`: the meanings of the conditions, actions and expressions.
- `tools/listing.py`: prints a frame's objects and events; the output is in `docs/events/`.
- `tools/export.py`: turns the game into `web/data/` for the player and the remake.
- `tools/extract.py`: dumps the banks as PNG and WAV files.
- `tools/shot.mjs`: takes a headless screenshot of a page, and can press keys and evaluate
  expressions.
- `docs/FORMAT.md`: the file format.
- `godot/game/`: the remake. `mortuum.gd` is the rules and draws nothing, so the AI trainer can
  run it without a window; `view.gd` draws it, plays the sounds and reads the keyboard;
  `data.gd` loads `web/data/` and packs the collision masks; `levels.gd` lists what
  changes from level to level (arrivals, toughness, weapons found, the wizards' spells), taken
  from each level's events. The 3D version has the same file.
- `godot3d/game/`: the 3D version. `arena.gd` turns a level's obstacles into walls,
  `models.gd` builds every model from primitives, `world.gd` holds the rules, `stage.gd` the
  title and game-over screens, `hud.gd` the status panels and pause menu, `ui.gd` the look they
  share, `player.gd` and `enemy.gd` the bodies, `rig.gd` the limbs, gait and cloth they
  share, `skull_rig.gd` and `enemy_rig.gd` the player's and the enemies' animation, `bot.gd` plays the `--demo`.

## Licence

This project's own code and documentation are under the [MIT licence](LICENSE). It does not cover
*Mortuum* itself: the game, its art, sounds, text and design belong to Jason Kapalka, and the
Klik & Play runtime and stock art to their own owners. That includes anything the tools extract
from the game, and the game's text and logic decoded in `docs/events/`.
