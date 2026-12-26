#!/usr/bin/env bash
# usage: import-gsettings
set -euo pipefail
config="${XDG_CONFIG_HOME:-$HOME/.config}/gtk-3.0/settings.ini"
if [ ! -f "$config" ]; then exit 1; fi
command -v gsettings >/dev/null 2>&1 || exit 0

gnome_schema="org.gnome.desktop.interface"
gtk_theme="$(grep '^gtk-theme-name' "$config" | sed 's/.*\s*=\s*//')"
icon_theme="$(grep '^gtk-icon-theme-name' "$config" | sed 's/.*\s*=\s*//')"
cursor_theme="$(grep '^gtk-cursor-theme-name' "$config" | sed 's/.*\s*=\s*//')"
font_name="$(grep '^gtk-font-name' "$config" | sed 's/.*\s*=\s*//')"
prefer_dark="$(grep '^gtk-application-prefer-dark-theme' "$config" | sed 's/.*\s*=\s*//' || true)"

gsettings set "$gnome_schema" gtk-theme "$gtk_theme"
gsettings set "$gnome_schema" icon-theme "$icon_theme"
gsettings set "$gnome_schema" cursor-theme "$cursor_theme"
gsettings set "$gnome_schema" font-name "$font_name"
gsettings set "$gnome_schema" monospace-font-name "JetBrainsMono Nerd Font 10"
if [ "$prefer_dark" = "true" ] || [ "$prefer_dark" = "1" ]; then
  gsettings set "$gnome_schema" color-scheme "prefer-dark"
else
  gsettings set "$gnome_schema" color-scheme "default"
fi
gsettings set org.gnome.desktop.wm.preferences button-layout ":"
