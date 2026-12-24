#!/usr/bin/env bash
set -euo pipefail

# Picks the power profile from the supply state: performance on AC, balanced
# on battery, power-saver at or below LOW_PERCENT. It only switches when that
# state changes, so a profile picked by hand holds until the next change.
# Usage: power_profile_auto.sh [-h|--help]

readonly LOW_PERCENT=20
readonly STATE_FILE="/run/power-profile-auto"

function on_ac() {
    local supply
    for supply in /sys/class/power_supply/*; do
        [[ "$(cat "${supply}/type" 2>/dev/null)" == "Mains" ]] || continue
        [[ "$(cat "${supply}/online" 2>/dev/null)" == "1" ]] && return 0
    done
    return 1
}

# Average capacity across batteries (the T480 and some others have two)
function battery_percent() {
    local battery total=0 count=0
    for battery in /sys/class/power_supply/BAT*; do
        [[ -r "${battery}/capacity" ]] || continue
        total=$((total + $(cat "${battery}/capacity")))
        count=$((count + 1))
    done
    [[ "${count}" -gt 0 ]] || return 1
    printf '%s' "$((total / count))"
}

function main() {
    case "${1:-}" in
        -h|--help) printf 'Usage: %s\nSets the power profile for the current supply state.\n' "${0##*/}"; return 0 ;;
    esac

    local wanted last percent
    if on_ac; then
        wanted="performance"
    elif percent="$(battery_percent)" && [[ "${percent}" -le "${LOW_PERCENT}" ]]; then
        wanted="power-saver"
    else
        wanted="balanced"
    fi

    last="$(cat "${STATE_FILE}" 2>/dev/null || true)"
    [[ "${wanted}" == "${last}" ]] && return 0

    powerprofilesctl set "${wanted}"
    printf '%s\n' "${wanted}" > "${STATE_FILE}"
}

main "$@"
