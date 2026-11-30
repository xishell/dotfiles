#!/bin/bash

# aerospace fires this from exec-on-workspace-change (.aerospace.toml)
sketchybar --add event aerospace_workspace_change

FOCUSED=$(aerospace list-workspaces --focused 2>/dev/null)

for ws in $(aerospace list-workspaces --all 2>/dev/null); do
    if [ "$ws" = "$FOCUSED" ]; then
        COLOR=$SPACE_ACTIVE
        BG_COLOR=$BACKGROUND_1
    else
        COLOR=$SPACE_INACTIVE
        BG_COLOR=$TRANSPARENT
    fi

    sketchybar --add item "space.$ws" left \
        --set "space.$ws" \
        icon="$ws" \
        icon.color="$COLOR" \
        icon.font="$FONT:Medium:14.0" \
        icon.padding_left=8 \
        icon.padding_right=8 \
        label.drawing=off \
        background.color="$BG_COLOR" \
        background.corner_radius=8 \
        background.height=28 \
        script="$PLUGIN_DIR/aerospace.sh $ws" \
        click_script="aerospace workspace $ws" \
        --subscribe "space.$ws" aerospace_workspace_change
done
