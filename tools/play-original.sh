#!/bin/sh
# Launch the original 1995 game in DOSBox-X. Run from anywhere; add -fullscreen for full screen.
cd "$(dirname "$0")/.." || exit 1
[ -d original/drive_c ] || { echo "original/drive_c missing: see README"; exit 1; }

# Full screen on a MacBook with a notch, DOSBox-X sizes the picture for the whole screen but only
# gets the part below the notch, so 4:3 comes out too wide. Ask for a narrower shape to make up
# for it: 4:3 times (height below the notch / full height). Screens without a notch need nothing.
case " $* " in *" -fullscreen "*|*" -fs "*)
	ratio=$(osascript -l JavaScript -e 'ObjC.import("AppKit"); const s = $.NSScreen.screens.objectAtIndex(0),
		h = s.frame.size.height, n = s.safeAreaInsets.top; n > 0 ? Math.round(4 * (h - n - 1)) + ":" + Math.round(3 * h) : ""' 2>/dev/null)
	[ -n "$ratio" ] && set -- -set "render aspect_ratio=$ratio" "$@" ;;
esac
exec dosbox-x -conf tools/dosbox-x.conf "$@"
