#!/usr/bin/env bash
# Waybar custom module: GPU usage, temperature, VRAM (and power on NVIDIA).
# Prints one JSON line for waybar ("return-type": "json").
#
# Works across machines:
#   NVIDIA      -> nvidia-smi
#   AMD         -> kernel sysfs (amdgpu exposes gpu_busy_percent)
#   anything else (Intel, no GPU) -> empty text, which makes waybar hide the module

json() {  # text tooltip class percentage
    printf '{"text":"%s","tooltip":"%s","class":"%s","percentage":%s}\n' "$1" "$2" "$3" "${4:-0}"
}

class_for() {  # util temp
    if   (( $2 >= 80 )); then echo hot
    elif (( $1 >= 90 )); then echo busy
    else echo normal
    fi
}

gib() { awk -v u="$1" -v t="$2" -v d="$3" 'BEGIN { printf "%.1f/%.0f GiB", u/d, t/d }'; }

# --- NVIDIA ---------------------------------------------------------------
if command -v nvidia-smi >/dev/null 2>&1; then
    if ! out=$(nvidia-smi --query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw,name \
                 --format=csv,noheader,nounits 2>&1); then
        # e.g. "Driver/library version mismatch" after a driver update (reboot fixes it)
        json "GPU N/A" "$(printf '%s' "$out" | head -1 | tr -d '"\\')" error
        exit 0
    fi
    IFS=',' read -r util temp mem_used mem_total power name <<< "$(head -1 <<< "$out")"
    util=${util// /}; temp=${temp// /}; mem_used=${mem_used// /}; mem_total=${mem_total// /}
    util=${util%%.*}; temp=${temp%%.*}   # newer drivers report decimals; bash math needs integers
    power=$(printf '%.0f' "${power// /}" 2>/dev/null || echo "?"); name=${name# }
    json "${util}% 󰢮" \
         "${name}\\nUsage: ${util}%\\nTemp: ${temp}°C\\nVRAM: $(gib "$mem_used" "$mem_total" 1024)\\nPower: ${power} W" \
         "$(class_for "$util" "$temp")" "$util"
    exit 0
fi

# --- AMD ------------------------------------------------------------------
for dev in /sys/class/drm/card*/device; do
    [ -r "$dev/gpu_busy_percent" ] || continue
    util=$(<"$dev/gpu_busy_percent")
    temp=0
    for t in "$dev"/hwmon/hwmon*/temp1_input; do
        [ -r "$t" ] && temp=$(( $(<"$t") / 1000 )) && break
    done
    vram="?"
    [ -r "$dev/mem_info_vram_used" ] && \
        vram=$(gib "$(<"$dev/mem_info_vram_used")" "$(<"$dev/mem_info_vram_total")" 1073741824)
    json "${util}% 󰢮" "AMD GPU\\nUsage: ${util}%\\nTemp: ${temp}°C\\nVRAM: ${vram}" \
         "$(class_for "$util" "$temp")" "$util"
    exit 0
done

# --- Nothing we can read: hide the module ---------------------------------
json "" "" none
