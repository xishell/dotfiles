#!/bin/bash

if [ -n "$CONFIG_DIR" ] && [ -f "$CONFIG_DIR/colors.sh" ]; then
    . "$CONFIG_DIR/colors.sh"
fi

# event carries FOCUSED_WORKSPACE, a forced update does not
ACTIVE="${FOCUSED_WORKSPACE:-$(aerospace list-workspaces --focused 2>/dev/null)}"

if [ "$1" = "$ACTIVE" ]; then
    sketchybar --set "$NAME" icon.color="${SPACE_ACTIVE:-0xff8aadf4}" background.color="${BACKGROUND_1:-0x903c3e4f}"
else
    sketchybar --set "$NAME" icon.color="${SPACE_INACTIVE:-0xff939ab7}" background.color="${TRANSPARENT:-0x00000000}"
fi
