#!/usr/bin/env bash

set -uo pipefail

PORT="${ADB_PORT:-5555}"
MAX_RETRIES="${ADB_MAX_RETRIES:-5}"
RETRY_DELAY="${ADB_RETRY_DELAY:-2}"
CONNECT_TIMEOUT="${ADB_CONNECT_TIMEOUT:-10}"

usage() {
    cat <<USAGE
Usage: $(basename "$0") [-p PORT] [-r RETRIES] [-d DELAY] [-h]

Switch USB-connected Android devices to ADB over Wi-Fi (TCP/IP).

Options:
  -p PORT     TCP port for ADB (default: 5555, or \$ADB_PORT)
  -r RETRIES  Max connection attempts per device (default: 5)
  -d DELAY    Seconds to wait between retries (default: 2)
  -h          Show this help message
USAGE
}

info()  { printf '[INFO]  %s\n' "$*"; }
warn()  { printf '[WARN]  %s\n' "$*" >&2; }
error() { printf '[ERROR] %s\n' "$*" >&2; }

command_exists() {
    command -v "$1" >/dev/null 2>&1
}

run_with_timeout() {
    local seconds="$1"
    shift
    if command_exists timeout; then
        timeout "$seconds" "$@"
    else
        "$@"
    fi
}

is_positive_int() {
    [[ "$1" =~ ^[0-9]+$ ]] && (( 10#$1 > 0 ))
}

is_valid_ipv4() {
    local ip="$1"
    local o1 o2 o3 o4
    [[ "$ip" =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    o1="${BASH_REMATCH[1]}"
    o2="${BASH_REMATCH[2]}"
    o3="${BASH_REMATCH[3]}"
    o4="${BASH_REMATCH[4]}"
    (( 10#$o1 <= 255 && 10#$o2 <= 255 && 10#$o3 <= 255 && 10#$o4 <= 255 )) || return 1
    # Reject unspecified, loopback, and link-local addresses
    (( 10#$o1 == 0 || 10#$o1 == 127 )) && return 1
    (( 10#$o1 == 169 && 10#$o2 == 254 )) && return 1
    return 0
}

array_contains() {
    local needle="$1"
    shift
    local item
    for item in "$@"; do
        if [[ "$item" == "$needle" ]]; then
            return 0
        fi
    done
    return 1
}

get_device_ip() {
    local device="$1"
    local ip=""

    # 1. Try standard wlan0 interface first
    ip=$(adb -s "$device" shell ip -f inet addr show wlan0 </dev/null 2>/dev/null \
        | tr -d '\r' \
        | awk '/inet / { split($2, a, "/"); print a[1]; exit }')
    if is_valid_ipv4 "$ip"; then
        printf '%s\n' "$ip"
        return 0
    fi

    # 2. Fallback: inspect routing table for wlan* or eth* interfaces
    ip=$(adb -s "$device" shell ip route </dev/null 2>/dev/null \
        | tr -d '\r' \
        | awk '/dev (wlan|eth)[0-9]*/ {
            for (i = 1; i < NF; i++) {
                if ($i == "src") { print $(i + 1); exit }
            }
        }')
    if is_valid_ipv4 "$ip"; then
        printf '%s\n' "$ip"
        return 0
    fi

    # 3. Fallback: scan all wlan*/eth* interfaces
    ip=$(adb -s "$device" shell ip -f inet addr show </dev/null 2>/dev/null \
        | tr -d '\r' \
        | awk '
            /^[0-9]+: (wlan|eth)[0-9]*[:@]/ { in_iface = 1; next }
            /^[0-9]+: / { in_iface = 0; next }
            in_iface && /inet / { split($2, a, "/"); print a[1]; exit }
        ')
    if is_valid_ipv4 "$ip"; then
        printf '%s\n' "$ip"
        return 0
    fi

    return 1
}

is_device_online() {
    local target="$1"
    adb devices </dev/null 2>/dev/null \
        | tr -d '\r' \
        | awk -v t="$target" '$1 == t && $2 == "device" { found = 1; exit } END { exit !found }'
}

# Parse CLI options
while getopts ":p:r:d:h" opt; do
    case "$opt" in
        p) PORT="$OPTARG" ;;
        r) MAX_RETRIES="$OPTARG" ;;
        d) RETRY_DELAY="$OPTARG" ;;
        h) usage; exit 0 ;;
        :) error "Option -$OPTARG requires an argument."; usage >&2; exit 2 ;;
        *) error "Unknown option: -$OPTARG"; usage >&2; exit 2 ;;
    esac
done

if ! is_positive_int "$PORT" || (( 10#$PORT > 65535 )); then
    error "Invalid port: '$PORT'. Must be an integer between 1 and 65535."
    exit 2
fi

if ! is_positive_int "$MAX_RETRIES"; then
    error "Invalid retry count: '$MAX_RETRIES'. Must be a positive integer."
    exit 2
fi

if ! is_positive_int "$RETRY_DELAY"; then
    error "Invalid retry delay: '$RETRY_DELAY'. Must be a positive integer."
    exit 2
fi

if ! is_positive_int "$CONNECT_TIMEOUT"; then
    error "Invalid timeout: '$CONNECT_TIMEOUT'. Must be a positive integer."
    exit 2
fi

# Verify dependencies
for dep in adb awk; do
    if ! command_exists "$dep"; then
        error "Required command '$dep' is not installed or not in your PATH."
        exit 1
    fi
done

# Ensure ADB daemon is running so startup logs don't pollute `adb devices`
if ! adb start-server >/dev/null 2>&1; then
    error "Failed to start ADB server."
    exit 1
fi

# Parse all attached devices in a single pass
usb_devices=()
wifi_online=()
wifi_offline=()
unauthorized_devices=()
offline_usb_devices=()

if ! raw_devices=$(adb devices </dev/null 2>/dev/null | tr -d '\r'); then
    error "Failed to query attached ADB devices."
    exit 1
fi

while IFS=$' \t' read -r serial state _; do
    [[ -z "$serial" || "$serial" == "List" ]] && continue
    [[ "$serial" == emulator-* ]] && continue

    if [[ "$serial" =~ :[0-9]+$ || "$serial" =~ \._adb-.*_tcp\.?$ ]]; then
        case "$state" in
            device)  wifi_online+=("$serial") ;;
            offline) wifi_offline+=("$serial") ;;
        esac
    else
        case "$state" in
            device)       usb_devices+=("$serial") ;;
            unauthorized) unauthorized_devices+=("$serial") ;;
            offline)      offline_usb_devices+=("$serial") ;;
        esac
    fi
done <<< "$raw_devices"

for dev in ${unauthorized_devices[@]+"${unauthorized_devices[@]}"}; do
    warn "USB device '$dev' is unauthorized. Accept the USB debugging prompt on the device."
done

for dev in ${offline_usb_devices[@]+"${offline_usb_devices[@]}"}; do
    warn "USB device '$dev' is offline. Try reconnecting the USB cable."
done

if (( ${#usb_devices[@]} == 0 )); then
    error "No authorized USB-connected devices found."
    exit 1
fi

connected_count=0
skipped_count=0
failed_count=0

for device in "${usb_devices[@]}"; do
    info "Processing USB device: $device"

    if ! ip_address=$(get_device_ip "$device"); then
        error "Could not retrieve a valid Wi-Fi/LAN IPv4 address for '$device'. Ensure Wi-Fi is enabled and connected."
        (( ++failed_count ))
        continue
    fi

    target="${ip_address}:${PORT}"
    info "Detected IP for '$device': $ip_address"

    if array_contains "$target" ${wifi_online[@]+"${wifi_online[@]}"}; then
        info "Device '$device' is already connected over Wi-Fi at $target."
        (( ++skipped_count ))
        continue
    fi

    # Clear stale offline entry for the same target if present
    if array_contains "$target" ${wifi_offline[@]+"${wifi_offline[@]}"}; then
        warn "Removing stale offline connection for $target..."
        adb disconnect "$target" </dev/null >/dev/null 2>&1 || true
    fi

    info "Enabling ADB over TCP/IP on port $PORT for '$device'..."
    if ! tcpip_output=$(adb -s "$device" tcpip "$PORT" </dev/null 2>&1 | tr -d '\r'); then
        error "Failed to switch '$device' to TCP/IP mode: $tcpip_output"
        (( ++failed_count ))
        continue
    fi

    # Wait for adbd to restart on the device and retry connection
    connected=false
    last_output=""
    for (( attempt = 1; attempt <= MAX_RETRIES; attempt++ )); do
        sleep "$RETRY_DELAY"
        last_output=$(run_with_timeout "$CONNECT_TIMEOUT" adb connect "$target" </dev/null 2>&1 | tr -d '\r')

        if grep -Eqi '^(already )?connected to ' <<< "$last_output" \
            && is_device_online "$target"; then
            connected=true
            break
        fi

        if (( attempt < MAX_RETRIES )); then
            warn "Attempt $attempt/$MAX_RETRIES to connect to $target failed (${last_output:-timed out}). Retrying..."
        fi
    done

    if [[ "$connected" == true ]]; then
        info "Successfully connected to '$device' at $target. You may now unplug USB."
        wifi_online+=("$target")
        (( ++connected_count ))
    else
        error "Failed to connect to '$device' at $target after $MAX_RETRIES attempts (${last_output:-timed out})."
        error "Verify both host and device are on the same network and not blocked by AP isolation/firewall."
        (( ++failed_count ))
    fi
done

info "Done. Connected: $connected_count, Already connected: $skipped_count, Failed: $failed_count."
(( failed_count == 0 ))
