#!/usr/bin/env bash
# Fast local OCR helper invoked by Quickshell ScreenshotService.
# Usage: qs-ocr.sh <src_ppm> [crop_geom_WxH+X+Y | full] <capture_id>
set -uo pipefail

src="${1:-}"
geom="${2:-full}"
id="${3:-0}"

if [[ -z "$src" || ! -f "$src" ]]; then
  exit 1
fi

tmp_crop="/dev/shm/qs-ocr-${id}-$$.png"
cleanup() {
  rm -f "$tmp_crop" "$src" /dev/shm/qs-shot-"${id}"-*.ppm
}
trap cleanup EXIT

crop_args=()
if [[ -n "$geom" && "$geom" != "full" ]]; then
  crop_args=(-crop "$geom" +repage)
  dims="${geom%%+*}"
  cw="${dims%%x*}"
  ch="${dims##*x}"
else
  dims="$(magick identify -format '%w %h' "$src" 2>/dev/null || echo '0 0')"
  cw="${dims%% *}"
  ch="${dims##* }"
fi

text=""
engine=""

if command -v ocrs >/dev/null 2>&1; then
  engine="ocrs"

  # Probe corner background color + dark-mode luminance in a single magick call
  probe="$(magick "$src" "${crop_args[@]}" -format '%[pixel:p{0,0}] %[fx:mean<0.5?1:0]' info: 2>/dev/null || echo 'black 0')"
  bg="${probe%% *}"
  is_dark="${probe##* }"

  neg_args=()
  [[ "$is_dark" == "1" ]] && neg_args=(-negate)

  # Adaptive 2x upscale for small/medium UI & code crops; skip on huge full-screen crops
  resize_args=()
  if (( cw > 0 && ch > 0 && cw < 1000 && ch < 600 )); then
    resize_args=(-filter Catrom -resize 200%)
  fi

  # Pad with edge background before inverting, then pipe uncompressed PNG straight into ocrs stdin
  text="$(magick "$src" "${crop_args[@]}" \
    -bordercolor "$bg" -border 12 \
    "${neg_args[@]}" \
    "${resize_args[@]}" \
    -define png:compression-level=0 png:- 2>/dev/null \
    | ocrs 2>/dev/null || true)"
else
  engine="tesseract"
  is_dark="$(magick "$src" "${crop_args[@]}" -colorspace Gray -format '%[fx:mean<0.5?1:0]' info: 2>/dev/null || echo 0)"
  neg_args=()
  [[ "$is_dark" == "1" ]] && neg_args=(-negate)

  if ! magick "$src" "${crop_args[@]}" \
    -colorspace Gray "${neg_args[@]}" \
    -filter Lanczos -resize '300%' -resize '3200x3200>' \
    -bordercolor white -border 24 \
    -define png:compression-level=0 "$tmp_crop" 2>/dev/null; then
    exit 1
  fi

  text="$(tesseract "$tmp_crop" stdout -l eng --psm 6 --oem 1 2>/dev/null || true)"
  if [[ -z "${text//[[:space:]]/}" ]]; then
    text="$(tesseract "$tmp_crop" stdout -l eng --psm 3 --oem 1 2>/dev/null || true)"
  fi
fi

# Trim leading/trailing blank lines and trailing spaces per line
text="$(printf '%s' "$text" | sed -e 's/[[:space:]]*$//' -e '/./,$!d' | sed -e :a -e '/^\n*$/{$d;N;ba' -e '}')"

if [[ -n "$text" ]]; then
  printf '%s' "$text" | wl-copy --type text/plain >/dev/null 2>&1 || true
  preview="$(printf '%s' "$text" | tr '\n' ' ' | sed -E 's/[[:space:]]+/ /g')"
  if (( ${#preview} > 120 )); then
    preview="${preview:0:117}..."
  fi
  if [[ "${QS_INTERNAL_NOTIFY:-0}" == "1" ]]; then
    printf 'OCR_OK\t%s\t%s\n' "$engine" "$preview"
  else
    notify-send -t 2500 -a Quickshell "OCR Copied (${engine})" "$preview" >/dev/null 2>&1 || true
  fi
else
  if [[ "${QS_INTERNAL_NOTIFY:-0}" == "1" ]]; then
    printf 'OCR_EMPTY\t%s\n' "$engine"
  else
    notify-send -t 2000 -a Quickshell "OCR (${engine})" "No text detected" >/dev/null 2>&1 || true
  fi
fi
