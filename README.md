# Mortuum

Reverse engineering *Mortuum* (Jason Kapalka, 1995), a freeware Klik & Play game for Windows 3.1,
to make it playable today.

## Layout

- `original/` (git-ignored): the downloaded package, its extraction, a working DOSBox drive
  (`original/drive_c`) and assets extracted from the game data.
- `tools/knp.py`: readers for the Klik & Play file formats (`.GAM`, `.IMG`, `.SND`, `.MTF`).
- `tools/extract.py`: dumps images (PNG), sounds (WAV) and fonts (JSON).
- `tools/play-original.sh`: runs the original game in DOSBox-X (`brew install dosbox-x`).

## Getting the original

From https://www.old-games.com/download/10419/mortuum ("Easy Setup", 19.1 MB), then:

    7zz x -ooriginal/extracted "original/download/Mortuum (1995).exe"
    cp -R "original/extracted/Mortuum (1995)/games/Mortuum" original/drive_c
    # Windows is set to 640x480; the game wants 800x600:
    perl -pi -e 's/^screen-size=640/screen-size=800/' original/drive_c/WINDOWS/SYSTEM.INI
    python3 tools/extract.py original/drive_c/MORTUUM original/assets

## File formats (so far)

See the docstrings in `tools/knp.py`.
