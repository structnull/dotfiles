#!/usr/bin/env bash
wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
if wpctl get-volume @DEFAULT_AUDIO_SOURCE@ | grep -q "\[MUTED\]"; then
    notify-send "Internal Microphone Muted"
else
    notify-send "Internal Microphone Unmuted"
fi
