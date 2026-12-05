#!/bin/bash

# ### Select sound device
SelDevice
{
if [ ! $(aplay -L | grep ':') ]; then
    dialog --title "ArchQ $1 $2" --msgbox "No Sound Device" 7 30
else
    devs='hw:0,0 　 '
    while read line; do
        devs+=${line}' 　 '
    done <<< $(aplay -L | grep ':')

    device=$(dialog --stdout \
            --title "ArchQ $1 $2" \
            --menu "Ouput device" 7 0 0 ${devs}) || exit 1; clear
fi
}
# Write a config entry; if val is empty, comment it out
cfg_set() {
    local key=$1 flag=$2 val=$3 line escaped
    local pattern="^[[:space:]]*#?[[:space:]]*${1}="
    if [[ -z "$val" ]]; then
        line="#${key}=\"${flag} \""
    else
        line="${key}=\"${flag} ${val}\""
    fi
    if grep -Eq "$pattern" "$CONFIG"; then
        escaped=${line//\\/\\\\}
        escaped=${escaped//&/\\&}
        escaped=${escaped//|/\\|}
        sed -i -E "s|${pattern}.*|${escaped}|" "$CONFIG"
    else
        printf '%s\n' "$line" >> "$CONFIG"
    fi
}
# Read a config value; strips -X flag prefix; returns "" if commented/absent
cfg_get() {
    local key=$1 line val
    line=$(grep -E "^${key}=" "$CONFIG" | tail -1) || return
    val="${line#*=\"}"  # strip KEY="
    val="${val%\"}"     # strip trailing "
    val="${val#-? }"    # strip -X flag prefix (e.g. "-n ")
    echo "$val"
}

set_mimalloc() {
    awk '/^HugePages_Total:/ {exit !($2 >= 512)}' /proc/meminfo && {
        sed -i \
            -e '/^\[Service\]$/a Environment="MIMALLOC_ALLOW_LARGE_OS_PAGES=1"\nEnvironment="MIMALLOC_EAGER_COMMIT_DELAY=0"' \
            -e 's|^ExecStart=/usr/bin/pagecache-management\.sh |ExecStart=|' \
            -e 's|^ExecStart=|ExecStart=/usr/bin/env LD_PRELOAD=/usr/lib/libmimalloc.so.3.5 |' \
            "$1"
        [[ "$1" =~ lyrionmusicserver ]] || sed -i 's/^User=.*/User=root/' "$1"
    }
}

case $1 in
Squeezelite)
    CONFIG='/etc/squeezelite.conf'
    ver=$(pacman -Q squeezelite | awk -F ' ' '{print $2}')

    PKG_VER='1.9.8.1317'
    PKGS=("${PKG_VER}-61" "${PKG_VER}-62")
    LABELS=("PCM" "DSD")

    die() { echo "Error: $*" >&2; exit 1; }

    #--- Version selection ---
    ver=$(pacman -Q squeezelite 2>/dev/null | awk '{print $2}') \
        || die "squeezelite not installed"

    case "${ver##*-}" in
        61) current_label="${LABELS[0]}" ;;
        62) current_label="${LABELS[1]}" ;;
        *)  current_label="$ver" ;;
    esac
    TITLE="ArchQ Squeezelite $2"
    option=$(dialog --stdout --title "$TITLE" \
        --menu "Current: ${current_label}" 7 0 0 \
        0 "${LABELS[0]}" 1 "${LABELS[1]}") || exit 1
    clear

    target="${PKGS[$option]}"
    ver_label="${LABELS[$option]}"
    if [[ "$ver" != "$target" ]]; then
        pkg_file="/tmp/squeezelite-${target}-x86_64.pkg.tar.zst"
        wget -P /tmp "https://raw.githubusercontent.com/sam0402/ArchQ/main/pkg/squeezelite-${target}-x86_64.pkg.tar.zst"
        pacman -U --noconfirm "$pkg_file"
        set_mimalloc /usr/lib/systemd/system/squeezelite.service
        ver=$(pacman -Q squeezelite | awk '{print $2}')
    fi

    #--- Device selection ---
    SelDevice
    cfg_set AUDIO_DEV -o "$device"

    #--- Load current settings ---
    NAME=$(cfg_get NAME)
    ALSA_PARAMS=$(cfg_get ALSA_PARAMS)
    ALSA_PARAMS=${ALSA_PARAMS:-60:4::1}
    BUFFER=$(cfg_get BUFFER)
    BUFFER=${BUFFER:-20000:500000}
    CODEC=$(cfg_get CODEC)
    CODEC=${CODEC:-pcm}
    PRIORITY=$(cfg_get PRIORITY)
    PRIORITY=${PRIORITY:-95:80:65:50}
    MAX_RATE=$(cfg_get MAX_RATE)
    UPSAMPLE=$(cfg_get UPSAMPLE)
    MAC=$(cfg_get MAC)
    SERVER_IP=$(cfg_get SERVER_IP)
    SERVER_IP=${SERVER_IP:-127.0.0.1}
    DOP=$(cfg_get DOP)
    DOP=${DOP:-0:u32be}
    VOLUME=$(cfg_get VOLUME)

    #--- DSD adjustments ---
    INFO=''
    if [[ "$ver_label" == *DSD* ]]; then
        [[ "$CODEC" != *dsd* ]] && CODEC="${CODEC:+${CODEC},}dsd"
        INFO='\nDSD format: dop, u8, u16le, u16be, u32le, u32be'
    else
        DOP=''
        CODEC="${CODEC%,dsd}"
    fi

    #--- Settings form ---
    mapfile -t opts < <(dialog --stdout \
        --title "Squeezelite ${ver_label}" --ok-label "Ok" \
        --form "Modify settings  (leave blank to disable)${INFO}" 0 60 0 \
        "Name of Player"      1 1  "$NAME"        1 25 60 0 \
        "ALSA setting"        2 1  "$ALSA_PARAMS" 2 25 60 0 \
        "Buffer Size"         3 1  "$BUFFER"      3 25 60 0 \
        "Restrict codec"      4 1  "$CODEC"       4 25 60 0 \
        "Priority"            5 1  "$PRIORITY"    5 25 60 0 \
        "Max Sample rate"     6 1  "$MAX_RATE"    6 25 60 0 \
        "Upsampling"          7 1  "$UPSAMPLE"    7 25 60 0 \
        "MAC address"         8 1  "$MAC"         8 25 60 0 \
        "LMS/Slim server IP"  9 1  "$SERVER_IP"   9 25 60 0 \
        "DSD/DoP format"     10 1  "$DOP"        10 25 60 0 \
        "ALSA volume control" 11 1  "$VOLUME"    11 25 60 0) || exit 1
    clear

    #--- Save settings ---
    cfg_set NAME        -n "${opts[0]}"
    cfg_set ALSA_PARAMS -a "${opts[1]}"
    cfg_set BUFFER      -b "${opts[2]}"
    cfg_set CODEC       -c "${opts[3]}"
    cfg_set PRIORITY    -p "${opts[4]}"
    cfg_set MAX_RATE    -r "${opts[5]}"
    cfg_set UPSAMPLE    -R "${opts[6]}"
    cfg_set MAC         -m "${opts[7]}"
    cfg_set SERVER_IP   -s "${opts[8]}"
    cfg_set DOP         -D "${opts[9]}"
    cfg_set VOLUME      -V "${opts[10]}"

    echo "$CONFIG updated."
    systemctl restart squeezelite
    echo "Squeezelite restarted."
    ;;
Pcmrecv)
    CONFIG='/etc/pcmrecv.conf'
    #--- Device selection ---
    SelDevice
    cfg_set AUDIO_DEV -o "$device"

    #--- Load current settings ---

    ALSA_PARAMS=$(cfg_get ALSA_PARAMS)
    ALSA_PARAMS=${ALSA_PARAMS:-:4::1}
    BUFFER=$(cfg_get BUFFER)
    BUFFER=${BUFFER:-64:64}
    PRIORITY=$(cfg_get PRIORITY)
    PRIORITY=${PRIORITY:-95}
    SERVER_IP=$(cfg_get SERVER_IP)
    [[ "$SERVER_IP" != "127.0.0.1" ]] && SERVER_IP="0.0.0.0"

    #--- Settings form ---
    mapfile -t opts < <(dialog --stdout \
        --title "ArchQ Pcmrecv" --ok-label "Ok" \
        --form "Modify setting (Server|0.0.0.0)" 0 40 0 \
        "ALSA setting"  1 1  "$ALSA_PARAMS" 1 15 40 0 \
        "Buffer Size"   2 1  "$BUFFER"      2 15 40 0 \
        "Server IP"     3 1  "$SERVER_IP"   3 15 40 0 \
        "Priority"      4 1  "$PRIORITY"    4 15 40 0 \
        ) || exit 1
    clear

    #--- Save settings ---
    [[ "${opts[2]}" != "127.0.0.1" ]] && opts[2]="0.0.0.0"
    cfg_set ALSA_PARAMS -a "${opts[0]}"
    cfg_set BUFFER      -b "${opts[1]}"
    cfg_set SERVER_IP   -s "${opts[2]}"
    cfg_set PRIORITY    -p "${opts[3]}"

    echo "$CONFIG updated."
    systemctl restart pcmrecv
    echo "Pcmrecv restarted."
    ;;
esac