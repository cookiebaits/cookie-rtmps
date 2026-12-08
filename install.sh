#!/bin/bash
# install.sh - Menu style configuration and installation for CookieRTMPS
# Ensure script is run with bash

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR" || exit 1

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Default values
YOUTUBE_URL="rtmp://a.rtmp.youtube.com/live2/"
YOUTUBE_KEY=""
FACEBOOK_URL="rtmp://127.0.0.1:19350/rtmp/"
FACEBOOK_KEY=""
INSTAGRAM_URL="rtmp://127.0.0.1:19351/rtmp/"
INSTAGRAM_KEY=""
TIKTOK_URL="rtmp://127.0.0.1:19358/s_v/"
TIKTOK_KEY=""
TIKTOK_SL_TOKEN=""
TIKTOK_TITLE=""
TIKTOK_GAME_ID=""
TWITCH_URL="rtmp://127.0.0.1:19353/app/"
TWITCH_KEY=""
KICK_URL="rtmp://127.0.0.1:19356/kick/"
KICK_KEY=""
X_URL="rtmp://127.0.0.1:19354/x/"
X_KEY=""
TROVO_URL="rtmp://livepush.trovo.live/live/"
TROVO_KEY=""
RTMP1_URL=""
RTMP1_KEY=""

# Vertical Defaults
V_YOUTUBE_URL="rtmp://a.rtmp.youtube.com/live2/"
V_YOUTUBE_KEY=""
V_TWITCH_URL="rtmp://127.0.0.1:19353/app/"
V_TWITCH_KEY=""
V_KICK_URL="rtmp://127.0.0.1:19356/kick/"
V_KICK_KEY=""
V_TIKTOK_URL="rtmp://127.0.0.1:19358/s_v/"
V_TIKTOK_KEY=""
V_FACEBOOK_URL="rtmp://127.0.0.1:19350/rtmp/"
V_FACEBOOK_KEY=""
V_INSTAGRAM_URL="rtmp://127.0.0.1:19351/rtmp/"
V_INSTAGRAM_KEY=""
V_X_URL="rtmp://127.0.0.1:19354/x/"
V_X_KEY=""
V_TROVO_URL="rtmp://livepush.trovo.live/live/"
V_TROVO_KEY=""
V_RTMP1_URL=""
V_RTMP1_KEY=""

OBS_KEY=""
APP_NAME="live"
ACCEPTED_IP=""
SERVER_DOMAIN=""
CHUNK_SIZE="4096"

# Host Port Settings
PORT_RTMP="1935"
INTERNAL_RTMP_PORT="19359"

# NOALBS & Full Headless OBS Disconnection Protection Settings (Disabled by default)
NOALBS_ENABLED="false"
FALLBACK_MODE="obs"
OBS_WS_HOST="127.0.0.1"
OBS_WS_PORT="4455"
OBS_WS_PASSWORD=""
OBS_SCENE_LIVE="main"
OBS_SCENE_BRB="brb"
LOW_BITRATE="1000"
RESTORE_BITRATE="1000"
LOW_FPS="15"
CLOUD_BRB="false"
BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
BRB_VIDEO_LOOP="true"
CLOUD_BRB_TIMEOUT="300"
OBS_BRIDGE_BITRATE="4500"
OBS_BRIDGE_PROFILE="hostinger_kvm2_1080p30"
OBS_BRIDGE_RES="1920x1080"
OBS_BRIDGE_FPS="30"
OBS_BRIDGE_PRESET="ultrafast"
OBS_BRIDGE_X264_PROFILE="baseline"
OBS_BRIDGE_THREADS="2"
AUTO_MATCH_SOURCE="false"

CONFIG_FILE="$SCRIPT_DIR/rtmp_config.env"
PERSIST_USER_DIR="$HOME/.cookie-rtmps"
PERSIST_USER_CONFIG="$PERSIST_USER_DIR/rtmp_config.env"
PERSIST_SYS_DIR="/etc/cookie-rtmps"
PERSIST_SYS_CONFIG="$PERSIST_SYS_DIR/rtmp_config.env"

CONFIG_VARS=(
    YOUTUBE_URL YOUTUBE_KEY FACEBOOK_URL FACEBOOK_KEY INSTAGRAM_URL INSTAGRAM_KEY
    TIKTOK_URL TIKTOK_KEY TIKTOK_SL_TOKEN TIKTOK_TITLE TIKTOK_GAME_ID
    TWITCH_URL TWITCH_KEY KICK_URL KICK_KEY X_URL X_KEY TROVO_URL TROVO_KEY
    RTMP1_URL RTMP1_KEY V_YOUTUBE_URL V_YOUTUBE_KEY V_TWITCH_URL V_TWITCH_KEY
    V_KICK_URL V_KICK_KEY V_TIKTOK_URL V_TIKTOK_KEY V_FACEBOOK_URL V_FACEBOOK_KEY
    V_INSTAGRAM_URL V_INSTAGRAM_KEY V_X_URL V_X_KEY V_TROVO_URL V_TROVO_KEY
    V_RTMP1_URL V_RTMP1_KEY OBS_KEY APP_NAME ACCEPTED_IP SERVER_DOMAIN CHUNK_SIZE
    NOALBS_ENABLED FALLBACK_MODE OBS_WS_HOST OBS_WS_PORT OBS_WS_PASSWORD
    OBS_SCENE_LIVE OBS_SCENE_BRB LOW_BITRATE RESTORE_BITRATE LOW_FPS CLOUD_BRB
    BRB_VIDEO_URL BRB_VIDEO_LOOP CLOUD_BRB_TIMEOUT OBS_BRIDGE_BITRATE
    OBS_BRIDGE_PROFILE OBS_BRIDGE_RES OBS_BRIDGE_FPS OBS_BRIDGE_PRESET
    OBS_BRIDGE_X264_PROFILE OBS_BRIDGE_THREADS AUTO_MATCH_SOURCE PORT_RTMP
)

get_sudo() {
    if [ "$EUID" -ne 0 ] && command -v sudo &> /dev/null; then
        echo "sudo"
    fi
}

get_server_ip() {
    if [ -z "$CACHED_SERVER_IP" ]; then
        CACHED_SERVER_IP=$(curl -4 -s --connect-timeout 2 --max-time 3 ifconfig.me 2>/dev/null || true)
        if [ -z "$CACHED_SERVER_IP" ]; then
            CACHED_SERVER_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
        fi
        [ -z "$CACHED_SERVER_IP" ] && CACHED_SERVER_IP="<your_server_ip>"
    fi
    echo "$CACHED_SERVER_IP"
}

get_obs_profile_label() {
    case "${1:-$OBS_BRIDGE_PROFILE}" in
        hostinger_kvm2_1080p30)         echo "Hostinger KVM 2 1080p30 (4500k)" ;;
        hostinger_kvm2_720p60_4500)     echo "Hostinger KVM 2 720p60 (4500k)" ;;
        hostinger_kvm2_1080p60_manual)  echo "Hostinger KVM 2 1080p60 (4500k)" ;;
        vps_1core_720p60)               echo "VPS 1-Core 720p60 (4500k)" ;;
        vps_1core_720p30)               echo "VPS 1-Core Ultra-Light 720p30" ;;
        vps_4core_1080p30)              echo "Hostinger KVM 4+ 1080p30 (4500k)" ;;
        vps_4core_1080p60_manual)       echo "Hostinger KVM 4+ 1080p60 (6000k)" ;;
        *)                              echo "Custom" ;;
    esac
}

apply_auto_obs_profile() {
    local cores
    cores=$(nproc 2>/dev/null || echo "2")
    if [ "$cores" -ge 4 ]; then
        OBS_BRIDGE_PROFILE="vps_4core_1080p30"
        OBS_BRIDGE_RES="1920x1080"
        OBS_BRIDGE_FPS="30"
        OBS_BRIDGE_PRESET="superfast"
        OBS_BRIDGE_X264_PROFILE="main"
        OBS_BRIDGE_THREADS="4"
        OBS_BRIDGE_BITRATE="4500"
        AUTO_MATCH_SOURCE="false"
    else
        OBS_BRIDGE_PROFILE="hostinger_kvm2_1080p30"
        OBS_BRIDGE_RES="1920x1080"
        OBS_BRIDGE_FPS="30"
        OBS_BRIDGE_PRESET="ultrafast"
        OBS_BRIDGE_X264_PROFILE="baseline"
        OBS_BRIDGE_THREADS="2"
        OBS_BRIDGE_BITRATE="4500"
        AUTO_MATCH_SOURCE="false"
    fi
}

write_config_to_path() {
    local target_file="$1"
    mkdir -p "$(dirname "$target_file")" 2>/dev/null || true
    : > "$target_file" 2>/dev/null || return 1
    for var in "${CONFIG_VARS[@]}"; do
        printf '%s="%s"\n' "$var" "${!var}" >> "$target_file"
    done
}

recover_config_from_container() {
    command -v docker &> /dev/null || return 1
    local cid
    cid=$(docker ps -a --format '{{.ID}} {{.Names}}' 2>/dev/null | grep -iE 'cookie-rtmps|rtmp' | head -n 1 | awk '{print $1}')
    [ -z "$cid" ] && return 1

    local env_lines recovered=0
    env_lines=$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$cid" 2>/dev/null || true)
    [ -z "$env_lines" ] && return 1

    while IFS='=' read -r k v; do
        for allowed in "${CONFIG_VARS[@]}"; do
            if [ "$k" == "$allowed" ] && [ -n "$v" ] && [ "$k" != "NOALBS_ENABLED" ] && [ "$k" != "CLOUD_BRB" ]; then
                printf -v "$k" "%s" "$v"
                recovered=1
                break
            fi
        done
    done <<< "$env_lines"

    [ "$recovered" -eq 1 ]
}

sync_and_preserve_installation() {
    local SUDO
    SUDO=$(get_sudo)
    local found_config="" newest_mtime=0
    local script_real_dir
    script_real_dir="$(pwd -P)"

    local candidate_configs=(
        "$CONFIG_FILE"
        "$PERSIST_USER_CONFIG"
        "$PERSIST_SYS_CONFIG"
        "$(dirname "$SCRIPT_DIR")/rtmp_config.env"
        "$HOME/cookie-rtmps/rtmp_config.env"
        "/root/cookie-rtmps/rtmp_config.env"
        "/opt/cookie-rtmps/rtmp_config.env"
        "/srv/cookie-rtmps/rtmp_config.env"
    )

    for home_cfg in /home/*/cookie-rtmps/rtmp_config.env; do
        [ -f "$home_cfg" ] && candidate_configs+=("$home_cfg")
    done

    for cfg in "${candidate_configs[@]}"; do
        if [ -f "$cfg" ] && [ -s "$cfg" ]; then
            local mtime
            mtime=$(stat -c %Y "$cfg" 2>/dev/null || stat -f %m "$cfg" 2>/dev/null || echo "1")
            if [ "$mtime" -ge "$newest_mtime" ]; then
                newest_mtime="$mtime"
                found_config="$cfg"
            fi
        fi
    done

    OBS_BRIDGE_PROFILE=""

    if [ -n "$found_config" ]; then
        [ "$found_config" != "$CONFIG_FILE" ] && cp -f "$found_config" "$CONFIG_FILE" 2>/dev/null || true
        sed -i 's/\r$//' "$CONFIG_FILE" 2>/dev/null || true
        # shellcheck disable=SC1090
        source "$CONFIG_FILE" 2>/dev/null || true
        unset CHAT_TWITCH CHAT_YOUTUBE CHAT_KICK CHAT_TIKTOK STREAM_BASE_TITLE TWITCH_CLIENT_ID TWITCH_OAUTH_TOKEN TWITCH_BROADCASTER_ID PORT_HTTP PORT_STATS
    elif recover_config_from_container; then
        write_config_to_path "$CONFIG_FILE"
        found_config="$CONFIG_FILE"
    fi

    # Normalize defaults / migrate prior 60fps default profiles to locked 1920x1080 @ 30fps (Auto-Match off)
    [ -z "$OBS_SCENE_LIVE" ] && OBS_SCENE_LIVE="main"
    [ -z "$OBS_SCENE_BRB" ] && OBS_SCENE_BRB="brb"
    [ -z "$LOW_BITRATE" ] && LOW_BITRATE="1000"
    [ -z "$RESTORE_BITRATE" ] && RESTORE_BITRATE="$LOW_BITRATE"
    [ -z "$LOW_FPS" ] && LOW_FPS="15"
    [ -z "$BRB_VIDEO_URL" ] && BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
    [ -z "$BRB_VIDEO_LOOP" ] && BRB_VIDEO_LOOP="true"
    [ -z "$CLOUD_BRB_TIMEOUT" ] && CLOUD_BRB_TIMEOUT="300"

    if [ -z "$OBS_BRIDGE_PROFILE" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "epyc_1core_1080p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "vps_2core_1080p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "vps_1core_1080p30" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "hostinger_kvm2_720p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "hostinger_kvm2_1080p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "hostinger_kvm2_1080p60_4500" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "vps_4core_1080p60" ]; then
        apply_auto_obs_profile
    fi
    [ -z "$AUTO_MATCH_SOURCE" ] && AUTO_MATCH_SOURCE="false"
    [ -z "$OBS_BRIDGE_BITRATE" ] && OBS_BRIDGE_BITRATE="4500"
    [ -z "$OBS_BRIDGE_RES" ] && OBS_BRIDGE_RES="1920x1080"
    [ -z "$OBS_BRIDGE_FPS" ] && OBS_BRIDGE_FPS="30"
    [ -z "$OBS_BRIDGE_PRESET" ] && OBS_BRIDGE_PRESET="ultrafast"
    [ -z "$OBS_BRIDGE_X264_PROFILE" ] && OBS_BRIDGE_X264_PROFILE="baseline"
    [ -z "$OBS_BRIDGE_THREADS" ] && OBS_BRIDGE_THREADS="2"
    [ -z "$CHUNK_SIZE" ] && CHUNK_SIZE="4096"

    local old_install_dirs=(
        "$(dirname "$SCRIPT_DIR")"
        "$HOME/cookie-rtmps"
        "/root/cookie-rtmps"
        "/opt/cookie-rtmps"
        "/srv/cookie-rtmps"
    )

    for old_dir in "${old_install_dirs[@]}"; do
        if [ -d "$old_dir" ] && [ -f "$old_dir/install.sh" ]; then
            local old_real_dir
            old_real_dir="$(cd "$old_dir" 2>/dev/null && pwd -P)"
            if [ -n "$old_real_dir" ] && [ "$old_real_dir" != "$script_real_dir" ]; then
                [ -f "$SCRIPT_DIR/install.sh" ] && cp -f "$SCRIPT_DIR/install.sh" "$old_dir/install.sh" 2>/dev/null || true
                chmod +x "$old_dir/install.sh" 2>/dev/null || true
                for repo_item in Dockerfile docker-entrypoint.sh integration_test.sh stream_validator.py update_titles.py tiktok_pusher.py test_noalbs.py chat.html; do
                    [ -f "$SCRIPT_DIR/$repo_item" ] && cp -f "$SCRIPT_DIR/$repo_item" "$old_dir/$repo_item" 2>/dev/null || true
                done
                for repo_dir in nginx stunnel cookie-nginx-rtmp noalbs; do
                    if [ -d "$SCRIPT_DIR/$repo_dir" ]; then
                        rm -rf "$old_dir/$repo_dir" 2>/dev/null || true
                        cp -rf "$SCRIPT_DIR/$repo_dir" "$old_dir/$repo_dir" 2>/dev/null || true
                    fi
                done
                [ -f "$CONFIG_FILE" ] && cp -f "$CONFIG_FILE" "$old_dir/rtmp_config.env" 2>/dev/null || true
            fi
        fi
    done

    if [ -n "$found_config" ] || [ -f "$CONFIG_FILE" ]; then
        write_config_to_path "$CONFIG_FILE"
        write_config_to_path "$PERSIST_USER_CONFIG"
        if [ "$EUID" -eq 0 ]; then
            write_config_to_path "$PERSIST_SYS_CONFIG"
        elif [ -n "$SUDO" ]; then
            $SUDO -n mkdir -p "$PERSIST_SYS_DIR" 2>/dev/null && $SUDO -n cp -f "$CONFIG_FILE" "$PERSIST_SYS_CONFIG" 2>/dev/null || true
        fi
    fi
}

sync_and_preserve_installation

save_config() {
    local SUDO
    SUDO=$(get_sudo)
    write_config_to_path "$CONFIG_FILE"
    write_config_to_path "$PERSIST_USER_CONFIG"
    if [ "$EUID" -eq 0 ]; then
        write_config_to_path "$PERSIST_SYS_CONFIG"
    elif [ -n "$SUDO" ]; then
        $SUDO -n mkdir -p "$PERSIST_SYS_DIR" 2>/dev/null && $SUDO -n cp -f "$CONFIG_FILE" "$PERSIST_SYS_CONFIG" 2>/dev/null || true
    fi
    echo -e "${GREEN}Configuration saved to $CONFIG_FILE${NC}"
}

prompt_for_key() {
    local platform=$1
    local var_name=$2
    local current_value=${!var_name}

    echo -e "Enter Stream Key for ${YELLOW}$platform${NC} (Type 'disable' to remove key, or leave blank to keep current: ${current_value:-None}): "
    read -r input

    if [ "$input" == "disable" ] || [ "$input" == "DISABLE" ]; then
        printf -v "$var_name" "%s" ""
        save_config
        echo -e "${GREEN}Disabled stream to $platform.${NC}"
        sleep 1
    elif [ -n "$input" ]; then
        printf -v "$var_name" "%s" "$input"
        save_config
    fi
}

get_alternative_url() {
    local platform=$1
    local current_url=$2

    case $platform in
        "youtube")
            if [[ "$current_url" == *"x.rtmp.youtube.com"* ]] || [[ "$current_url" == *"a.rtmp.youtube.com"* ]] || [[ "$current_url" == *"127.0.0.1:19355"* ]]; then
                if [[ "$current_url" == *"127.0.0.1"* ]]; then
                    echo "rtmp://127.0.0.1:19357/live2?backup=1"
                else
                    echo "rtmp://b.rtmp.youtube.com/live2?backup=1"
                fi
            else
                if [[ "$current_url" == *"127.0.0.1"* ]]; then
                    echo "rtmp://127.0.0.1:19355/live2/"
                else
                    echo "rtmp://a.rtmp.youtube.com/live2/"
                fi
            fi
            ;;
        "twitch")
            if [[ "$current_url" == *"ingest.global"* ]]; then
                echo "rtmp://use10.contribute.live-video.net/app/"
            else
                echo "rtmp://ingest.global-contribute.live-video.net/app/"
            fi
            ;;
        "kick")
            if [[ "$current_url" == *"live.kick.com"* ]] || [[ "$current_url" == *"127.0.0.1:19356"* ]]; then
                echo "rtmp://kick.cisp.co.za/live"
            else
                echo "rtmp://127.0.0.1:19356/kick/"
            fi
            ;;
        *)
            echo "$current_url"
            ;;
    esac
}

select_twitch_server() {
    local url_var=$1
    local current_url=${!url_var}
    echo -e "Select Twitch Server:"
    echo "  1) Global (rtmp://ingest.global-contribute.live-video.net/app/)"
    echo "  2) Secure Global (rtmps://ingest.global-contribute.live-video.net:443 -> Stunnel)"
    echo "  3) US East: Ashburn (rtmp://use10.contribute.live-video.net/app/)"
    echo "  4) US East: Ohio (rtmp://use20.contribute.live-video.net/app/)"
    echo "  5) US West: Oregon (rtmp://usw20.contribute.live-video.net/app/)"
    echo "  6) EU: Ireland (rtmp://euw10.contribute.live-video.net/app/)"
    echo "  7) EU: Frankfurt (rtmp://euc10.contribute.live-video.net/app/)"
    echo "  8) EU: Paris (rtmp://euw30.contribute.live-video.net/app/)"
    echo "  9) EU: Stockholm (rtmp://eun10.contribute.live-video.net/app/)"
    echo "  10) Asia: Tokyo (rtmp://apn10.contribute.live-video.net/app/)"
    echo "  11) Asia: Seoul (rtmp://apn20.contribute.live-video.net/app/)"
    echo "  12) Asia: Singapore (rtmp://aps10.contribute.live-video.net/app/)"
    echo "  13) Asia: Sydney (rtmp://aps20.contribute.live-video.net/app/)"
    echo "  14) Asia: Mumbai (rtmp://aps30.contribute.live-video.net/app/)"
    echo "  15) South America: Brazil (rtmp://sae10.contribute.live-video.net/app/)"
    echo "  16) Custom URL"
    echo -e "Option (Current URL: $current_url): \c"
    read -r t_opt
    case $t_opt in
        1) printf -v "$url_var" "%s" "rtmp://ingest.global-contribute.live-video.net/app/" ;;
        2) printf -v "$url_var" "%s" "rtmp://127.0.0.1:19353/app/" ;;
        3) printf -v "$url_var" "%s" "rtmp://use10.contribute.live-video.net/app/" ;;
        4) printf -v "$url_var" "%s" "rtmp://use20.contribute.live-video.net/app/" ;;
        5) printf -v "$url_var" "%s" "rtmp://usw20.contribute.live-video.net/app/" ;;
        6) printf -v "$url_var" "%s" "rtmp://euw10.contribute.live-video.net/app/" ;;
        7) printf -v "$url_var" "%s" "rtmp://euc10.contribute.live-video.net/app/" ;;
        8) printf -v "$url_var" "%s" "rtmp://euw30.contribute.live-video.net/app/" ;;
        9) printf -v "$url_var" "%s" "rtmp://eun10.contribute.live-video.net/app/" ;;
        10) printf -v "$url_var" "%s" "rtmp://apn10.contribute.live-video.net/app/" ;;
        11) printf -v "$url_var" "%s" "rtmp://apn20.contribute.live-video.net/app/" ;;
        12) printf -v "$url_var" "%s" "rtmp://aps10.contribute.live-video.net/app/" ;;
        13) printf -v "$url_var" "%s" "rtmp://aps20.contribute.live-video.net/app/" ;;
        14) printf -v "$url_var" "%s" "rtmp://aps30.contribute.live-video.net/app/" ;;
        15) printf -v "$url_var" "%s" "rtmp://sae10.contribute.live-video.net/app/" ;;
        16)
            echo -e "Enter Custom Twitch Server URL: "
            read -r t_url
            [ -n "$t_url" ] && printf -v "$url_var" "%s" "$t_url"
            ;;
    esac
}

select_kick_server() {
    local url_var=$1
    local current_url=${!url_var}
    echo -e "Select Kick Server:"
    echo "  1) Standard (rtmp://live.kick.com/app/)"
    echo "  2) Secure (rtmps://fa723fc1b171.global-contribute.live-video.net:443 -> via Stunnel)"
    echo "  3) South Africa Relay (rtmp://kick.cisp.co.za/live)"
    echo "  4) Custom URL"
    echo -e "Option (Current URL: $current_url): \c"
    read -r k_opt
    case $k_opt in
        1) printf -v "$url_var" "%s" "rtmp://live.kick.com/app/" ;;
        2) printf -v "$url_var" "%s" "rtmp://127.0.0.1:19356/kick/" ;;
        3) printf -v "$url_var" "%s" "rtmp://kick.cisp.co.za/live" ;;
        4)
            echo -e "Enter Custom Kick Server URL: "
            read -r k_url
            [ -n "$k_url" ] && printf -v "$url_var" "%s" "$k_url"
            ;;
    esac
}

select_tiktok_server() {
    local url_var=$1
    local current_url=${!url_var}
    echo -e "Select TikTok Server:"
    echo "  1) Secure (rtmps://push.tiktok.com:443 -> via Stunnel)"
    echo "  2) Custom URL"
    echo "  3) Streamlabs Auto-Pusher (Bypass TikTok Studio)"
    echo -e "Option (Current URL: $current_url): \c"
    read -r tt_opt
    case $tt_opt in
        1) printf -v "$url_var" "%s" "rtmp://127.0.0.1:19358/s_v/" ;;
        2)
            echo -e "Enter Custom TikTok Server URL: "
            read -r tt_url
            [ -n "$tt_url" ] && printf -v "$url_var" "%s" "$tt_url"
            ;;
        3)
            printf -v "$url_var" "%s" "auto"
            echo -e "Enter Streamlabs Token: \c"
            read -r TIKTOK_SL_TOKEN
            echo -e "Enter Stream Title: \c"
            read -r TIKTOK_TITLE
            echo -e "Enter Game ID (Optional): \c"
            read -r TIKTOK_GAME_ID
            ;;
    esac
}

select_basic_server() {
    local label=$1
    local opt1_label=$2
    local opt1_url=$3
    local url_var=$4
    local current_url=${!url_var}
    echo -e "Select $label Server:"
    echo "  1) $opt1_label"
    echo "  2) Custom URL"
    echo -e "Option (Current URL: $current_url): \c"
    read -r s_opt
    case $s_opt in
        1) printf -v "$url_var" "%s" "$opt1_url" ;;
        2)
            echo -e "Enter Custom $label Server URL: "
            read -r s_url
            [ -n "$s_url" ] && printf -v "$url_var" "%s" "$s_url"
            ;;
    esac
}

configure_keys() {
    while true; do
        clear 2>/dev/null || true
        echo -e "${GREEN}=== Configure Horizontal Stream Keys ===${NC}"
        echo "1) YouTube (Current: ${YOUTUBE_KEY:-None})"
        echo "2) Twitch (Current: ${TWITCH_KEY:-None})"
        echo "3) Kick (Current: ${KICK_KEY:-None})"
        echo "4) TikTok (Current: ${TIKTOK_KEY:-None})"
        echo "5) Facebook (Current: ${FACEBOOK_KEY:-None})"
        echo "6) Instagram (Current: ${INSTAGRAM_KEY:-None})"
        echo "7) X (Twitter) (Current: ${X_KEY:-None})"
        echo "8) Trovo (Current: ${TROVO_KEY:-None})"
        echo "9) Custom RTMP (Current URL: ${RTMP1_URL:-None})"
        echo "10) Back to Main Menu"
        echo -e "Select an option: \c"
        read -r choice

        case $choice in
            1)
               prompt_for_key "YouTube Key" "YOUTUBE_KEY"
               echo -e "Select YouTube Server:"
               echo "  1) Primary (rtmp://a.rtmp.youtube.com/live2/)"
               echo "  2) Backup (rtmp://b.rtmp.youtube.com/live2?backup=1)"
               echo "  3) Secure Primary (rtmps://a.rtmps.youtube.com/live2/ -> via Stunnel)"
               echo "  4) Secure Backup (rtmps://b.rtmps.youtube.com/live2?backup=1 -> via Stunnel)"
               echo "  5) Custom URL"
               echo -e "Option (Current URL: $YOUTUBE_URL): \c"
               read -r y_opt
               case $y_opt in
                   1) YOUTUBE_URL="rtmp://a.rtmp.youtube.com/live2/" ;;
                   2) YOUTUBE_URL="rtmp://b.rtmp.youtube.com/live2?backup=1" ;;
                   3) YOUTUBE_URL="rtmp://127.0.0.1:19355/live2/" ;;
                   4) YOUTUBE_URL="rtmp://127.0.0.1:19357/live2?backup=1" ;;
                   5)
                      echo -e "Enter Custom YouTube Server URL: "
                      read -r y_url
                      [ -n "$y_url" ] && YOUTUBE_URL="$y_url"
                      ;;
               esac
               save_config
               ;;
            2)
               prompt_for_key "Twitch Key" "TWITCH_KEY"
               select_twitch_server "TWITCH_URL"
               save_config
               ;;
            3)
               prompt_for_key "Kick" "KICK_KEY"
               select_kick_server "KICK_URL"
               save_config
               ;;
            4)
               prompt_for_key "TikTok" "TIKTOK_KEY"
               select_tiktok_server "TIKTOK_URL"
               save_config
               ;;
            5)
               prompt_for_key "Facebook" "FACEBOOK_KEY"
               select_basic_server "Facebook" "Secure (rtmps://live-api-s.facebook.com:443 -> via Stunnel)" "rtmp://127.0.0.1:19350/rtmp/" "FACEBOOK_URL"
               save_config
               ;;
            6)
               prompt_for_key "Instagram" "INSTAGRAM_KEY"
               select_basic_server "Instagram" "Secure (rtmps://live-upload.instagram.com:443 -> via Stunnel)" "rtmp://127.0.0.1:19351/rtmp/" "INSTAGRAM_URL"
               save_config
               ;;
            7)
               prompt_for_key "X (Twitter)" "X_KEY"
               select_basic_server "X" "Secure (rtmps://va.pscp.tv:443 -> via Stunnel)" "rtmp://127.0.0.1:19354/x/" "X_URL"
               save_config
               ;;
            8)
               prompt_for_key "Trovo" "TROVO_KEY"
               select_basic_server "Trovo" "Primary (rtmp://livepush.trovo.live/live/)" "rtmp://livepush.trovo.live/live/" "TROVO_URL"
               save_config
               ;;
            9)
               echo -e "Enter Custom RTMP Server URL (Current: $RTMP1_URL): "
               read -r c_url
               if [ -n "$c_url" ]; then
                   RTMP1_URL="$c_url"
                   save_config
               fi
               prompt_for_key "Custom RTMP Key" "RTMP1_KEY"
               ;;
            10) break ;;
            *) echo -e "${RED}Invalid option${NC}" ; sleep 1 ;;
        esac
    done
}

configure_vertical_keys() {
    while true; do
        clear 2>/dev/null || true
        echo -e "${GREEN}=== Configure Vertical Stream Keys ===${NC}"
        echo -e "${YELLOW}Note: Vertical is officially supported on: YouTube, Twitch and TikTok.${NC}"
        echo "1) YouTube (Current: ${V_YOUTUBE_KEY:-None})"
        echo "2) Twitch (Current: ${V_TWITCH_KEY:-None})"
        echo "3) Kick (Current: ${V_KICK_KEY:-None})"
        echo "4) TikTok (Current: ${V_TIKTOK_KEY:-None})"
        echo "5) Facebook (Current: ${V_FACEBOOK_KEY:-None})"
        echo "6) Instagram (Current: ${V_INSTAGRAM_KEY:-None})"
        echo "7) X (Twitter) (Current: ${V_X_KEY:-None})"
        echo "8) Trovo (Current: ${V_TROVO_KEY:-None})"
        echo "9) Custom RTMP (Current URL: ${V_RTMP1_URL:-None})"
        echo "10) Mirror Horizontal Keys (Auto-fill from Horizontal)"
        echo "11) Back to Main Menu"
        echo -e "Select an option: \c"
        read -r choice

        case $choice in
            1)
               prompt_for_key "YouTube Vertical Key" "V_YOUTUBE_KEY"
               echo -e "Select YouTube Server:"
               echo "  1) Primary (rtmp://a.rtmp.youtube.com/live2/)"
               echo "  2) Secure Primary (rtmps://a.rtmps.youtube.com/live2/ -> via Stunnel)"
               echo "  3) Custom URL"
               echo -e "Option (Current URL: $V_YOUTUBE_URL): \c"
               read -r y_opt
               case $y_opt in
                   1) V_YOUTUBE_URL="rtmp://a.rtmp.youtube.com/live2/" ;;
                   2) V_YOUTUBE_URL="rtmp://127.0.0.1:19355/live2/" ;;
                   3)
                      echo -e "Enter Custom YouTube Server URL: "
                      read -r y_url
                      [ -n "$y_url" ] && V_YOUTUBE_URL="$y_url"
                      ;;
               esac
               if [ "$V_YOUTUBE_URL" == "$YOUTUBE_URL" ]; then
                   echo -e "${YELLOW}Warning: Same ingest server as Horizontal. Switching to alternative...${NC}"
                   V_YOUTUBE_URL=$(get_alternative_url "youtube" "$V_YOUTUBE_URL")
                   echo -e "New Vertical URL: $V_YOUTUBE_URL"
                   sleep 1
               fi
               save_config
               ;;
            2)
               prompt_for_key "Twitch Vertical Key" "V_TWITCH_KEY"
               select_twitch_server "V_TWITCH_URL"
               if [ "$V_TWITCH_URL" == "$TWITCH_URL" ]; then
                   echo -e "${YELLOW}Warning: Same ingest server as Horizontal. Switching to alternative...${NC}"
                   V_TWITCH_URL=$(get_alternative_url "twitch" "$V_TWITCH_URL")
                   echo -e "New Vertical URL: $V_TWITCH_URL"
                   sleep 1
               fi
               save_config
               ;;
            3)
               prompt_for_key "Kick Vertical Key" "V_KICK_KEY"
               select_kick_server "V_KICK_URL"
               if [ "$V_KICK_URL" == "$KICK_URL" ]; then
                   echo -e "${YELLOW}Warning: Same ingest server as Horizontal. Switching to alternative...${NC}"
                   V_KICK_URL=$(get_alternative_url "kick" "$V_KICK_URL")
                   echo -e "New Vertical URL: $V_KICK_URL"
                   sleep 1
               fi
               save_config
               ;;
            4)
               prompt_for_key "TikTok Vertical Key" "V_TIKTOK_KEY"
               select_tiktok_server "V_TIKTOK_URL"
               save_config
               ;;
            5)
               prompt_for_key "Facebook Vertical Key" "V_FACEBOOK_KEY"
               select_basic_server "Facebook" "Secure (rtmps://live-api-s.facebook.com:443 -> via Stunnel)" "rtmp://127.0.0.1:19350/rtmp/" "V_FACEBOOK_URL"
               save_config
               ;;
            6)
               prompt_for_key "Instagram Vertical Key" "V_INSTAGRAM_KEY"
               select_basic_server "Instagram" "Secure (rtmps://live-upload.instagram.com:443 -> via Stunnel)" "rtmp://127.0.0.1:19351/rtmp/" "V_INSTAGRAM_URL"
               save_config
               ;;
            7)
               prompt_for_key "X Vertical Key" "V_X_KEY"
               select_basic_server "X" "Secure (rtmps://va.pscp.tv:443 -> via Stunnel)" "rtmp://127.0.0.1:19354/x/" "V_X_URL"
               save_config
               ;;
            8)
               prompt_for_key "Trovo Vertical Key" "V_TROVO_KEY"
               select_basic_server "Trovo" "Primary (rtmp://livepush.trovo.live/live/)" "rtmp://livepush.trovo.live/live/" "V_TROVO_URL"
               save_config
               ;;
            9)
               echo -e "Enter Custom RTMP Vertical Server URL (Current: $V_RTMP1_URL): "
               read -r c_url
               if [ -n "$c_url" ]; then
                   V_RTMP1_URL="$c_url"
                   save_config
               fi
               prompt_for_key "Custom RTMP Vertical Key" "V_RTMP1_KEY"
               ;;
            10)
               echo -e "${YELLOW}Mirroring Horizontal keys with alternative ingest servers...${NC}"
               V_YOUTUBE_KEY="$YOUTUBE_KEY"
               V_YOUTUBE_URL=$(get_alternative_url "youtube" "$YOUTUBE_URL")
               V_TWITCH_KEY="$TWITCH_KEY"
               V_TWITCH_URL=$(get_alternative_url "twitch" "$TWITCH_URL")
               V_TIKTOK_KEY="$TIKTOK_KEY"
               V_TIKTOK_URL="$TIKTOK_URL"
               V_KICK_KEY="$KICK_KEY"
               V_KICK_URL=$(get_alternative_url "kick" "$KICK_URL")
               V_FACEBOOK_KEY="$FACEBOOK_KEY"
               V_FACEBOOK_URL="$FACEBOOK_URL"
               V_INSTAGRAM_KEY="$INSTAGRAM_KEY"
               V_INSTAGRAM_URL="$INSTAGRAM_URL"
               V_X_KEY="$X_KEY"
               V_X_URL="$X_URL"
               V_TROVO_KEY="$TROVO_KEY"
               V_TROVO_URL="$TROVO_URL"
               V_RTMP1_KEY="$RTMP1_KEY"
               V_RTMP1_URL="$RTMP1_URL"
               save_config
               echo -e "${GREEN}Mirrored with diversified ingest servers.${NC}"
               sleep 1
               ;;
            11) break ;;
            *) echo -e "${RED}Invalid option${NC}" ; sleep 1 ;;
        esac
    done
}

configure_obs() {
    clear 2>/dev/null || true
    echo -e "${GREEN}=== OBS / IRL Pro Configuration ===${NC}"
    local DISPLAY_HOST=${SERVER_DOMAIN:-$(get_server_ip)}

    echo -e "To stream to this server from OBS, IRL Pro, or another H.264 RTMP encoder:"
    echo -e "  ${YELLOW}Horizontal URL:${NC} rtmp://${DISPLAY_HOST}:${PORT_RTMP}/${APP_NAME}"
    echo -e "  ${YELLOW}Vertical URL:${NC}   rtmp://${DISPLAY_HOST}:${PORT_RTMP}/vertical"
    echo ""
    echo -e "--- Security Key ---"
    echo -e "CookieRTMPS requires a matching stream key to accept your stream."
    echo -e "Current Custom OBS Key: ${OBS_KEY:-None}"
    echo -e "Enter new Custom OBS Key (Type 'disable' to remove, or press Enter to keep current): "
    read -r obs_input
    if [ "$obs_input" == "disable" ] || [ "$obs_input" == "DISABLE" ]; then
        OBS_KEY=""
        echo -e "${GREEN}Custom OBS Key removed.${NC}"
    elif [ -n "$obs_input" ]; then
        OBS_KEY="$obs_input"
        echo -e "${GREEN}Custom OBS Key updated.${NC}"
    fi

    echo ""
    echo -e "--- Custom Application Name ---"
    echo -e "Current Path: /${APP_NAME}"
    echo -e "Enter new RTMP Path/Application name (e.g. cookies):"
    echo -e "(Leave blank to keep current):"
    read -r app_input
    if [ -n "$app_input" ]; then
        app_input=$(echo "$app_input" | sed 's/[^a-zA-Z0-9]//g')
        if [ -n "$app_input" ]; then
            APP_NAME="$app_input"
            echo -e "${GREEN}Application name updated to: $APP_NAME${NC}"
        else
            echo -e "${RED}Invalid application name. Keeping current: $APP_NAME${NC}"
        fi
    fi

    save_config
    sleep 1
}

configure_domain() {
    clear 2>/dev/null || true
    echo -e "${GREEN}=== Domain / Reverse Proxy Configuration ===${NC}"
    echo -e "Current Domain: ${SERVER_DOMAIN:-None (Using IP)}"
    echo -e "Enter your domain or Cloudflare reverse proxy (e.g. stream.yourdomain.com):"
    echo -e "(Leave blank to keep current, type 'disable' to use IP)"
    read -r dom_input
    if [ "$dom_input" == "disable" ] || [ "$dom_input" == "DISABLE" ]; then
        SERVER_DOMAIN=""
        echo -e "${GREEN}Domain disabled, using IP.${NC}"
    elif [ -n "$dom_input" ]; then
        dom_input=$(echo "$dom_input" | sed 's/[^a-zA-Z0-9.-]//g')
        if [ -n "$dom_input" ]; then
            SERVER_DOMAIN="$dom_input"
            echo -e "${GREEN}Domain updated to: $SERVER_DOMAIN${NC}"
            echo -e "${YELLOW}Note: If using Cloudflare, ensure the record is 'DNS Only' (Grey Cloud).${NC}"
        else
            echo -e "${RED}Invalid domain name. Keeping current.${NC}"
        fi
    fi
    save_config
    sleep 1
}

detect_wireguard_ips() {
    local SUDO
    SUDO=$(get_sudo)
    local raw_entries=()

    # 1. Active WireGuard network interfaces (wg0, wg1, etc.)
    if command -v ip &> /dev/null; then
        while IFS= read -r cidr; do
            [ -n "$cidr" ] && raw_entries+=("$cidr")
        done < <(ip -4 -o addr show 2>/dev/null | awk '$2 ~ /^wg/ {print $4}')

        while IFS= read -r route_cidr; do
            [ -n "$route_cidr" ] && [ "$route_cidr" != "default" ] && raw_entries+=("$route_cidr")
        done < <(ip -4 route show 2>/dev/null | awk '/dev wg/ {print $1}')
    fi

    # 2. Active WireGuard peer allowed-ips via wg CLI
    if command -v wg &> /dev/null; then
        while IFS= read -r allowed_cidr; do
            [ -n "$allowed_cidr" ] && raw_entries+=("$allowed_cidr")
        done < <($SUDO wg show all allowed-ips 2>/dev/null | tr '\t ' '\n' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$' | grep -v '^0\.0\.0\.0/0$' || true)
    fi

    # 3. /etc/wireguard/*.conf fallback (Address and AllowedIPs)
    if [ -d "/etc/wireguard" ] || $SUDO test -d "/etc/wireguard" 2>/dev/null; then
        while IFS= read -r conf_cidr; do
            [ -n "$conf_cidr" ] && raw_entries+=("$conf_cidr")
        done < <($SUDO grep -hE '^\s*(Address|AllowedIPs)\s*=' /etc/wireguard/*.conf 2>/dev/null \
            | sed 's/^[^=]*=//' \
            | tr ',' '\n' \
            | tr -d ' \t\r' \
            | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$' \
            | grep -v '^0\.0\.0\.0/0$' || true)
    fi

    [ ${#raw_entries[@]} -eq 0 ] && return 0

    if command -v python3 &> /dev/null; then
        python3 - "${raw_entries[@]}" << 'PY_WG_EOF'
import ipaddress
import sys

networks = []
hosts = []
for token in sys.argv[1:]:
    token = token.strip()
    if not token:
        continue
    try:
        if "/" in token:
            iface = ipaddress.ip_interface(token)
            if iface.version != 4 or iface.network.prefixlen == 0:
                continue
            if iface.network.prefixlen == 32:
                hosts.append(str(iface.ip))
            else:
                networks.append(iface.network)
        else:
            addr = ipaddress.ip_address(token)
            if addr.version == 4:
                hosts.append(str(addr))
    except ValueError:
        continue

unique_nets = []
for net in sorted(set(networks), key=lambda n: n.prefixlen):
    if not any(net.subnet_of(existing) for existing in unique_nets):
        unique_nets.append(net)

result = [str(net) for net in unique_nets]
for h in dict.fromkeys(hosts):
    ip_obj = ipaddress.ip_address(h)
    if not any(ip_obj in net for net in unique_nets):
        result.append(h)

print(" ".join(result))
PY_WG_EOF
    else
        printf '%s\n' "${raw_entries[@]}" | sed 's|/32$||' | awk '!seen[$0]++' | tr '\n' ' ' | sed 's/[[:space:]]*$//'
    fi
}

append_unique_whitelist_entries() {
    local current="${1//,/ }"
    local additions="${2//,/ }"
    local combined=()
    for item in $current $additions; do
        [ -z "$item" ] && continue
        local exists=0
        for existing in "${combined[@]}"; do
            if [ "$existing" == "$item" ]; then
                exists=1
                break
            fi
        done
        [ "$exists" -eq 0 ] && combined+=("$item")
    done
    echo "${combined[*]}"
}

configure_whitelist() {
    while true; do
        clear 2>/dev/null || true
        echo -e "${GREEN}=== IP Whitelist Configuration ===${NC}"
        echo -e "Current Accepted IP(s): ${YELLOW}${ACCEPTED_IP:-None (Allow All)}${NC}"
        echo ""
        echo "1) Server Public IP + WireGuard VPN IPs/Subnets (Auto-Detect)"
        echo "2) Add Manual IP Address or CIDR Subnet (e.g. 10.66.66.0/24)"
        echo "3) Clear IP Whitelist (Allow All)"
        echo "4) Back to Main Menu"
        echo -e "Select an option: \c"
        read -r wl_opt

        case $wl_opt in
            1)
                local SERVER_IP_FETCH WG_IPS NEW_WHITELIST=""
                SERVER_IP_FETCH=$(curl -4 -s --connect-timeout 2 --max-time 3 ifconfig.me 2>/dev/null || ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -n 1)
                if [ -n "$SERVER_IP_FETCH" ]; then
                    CACHED_SERVER_IP="$SERVER_IP_FETCH"
                    NEW_WHITELIST=$(append_unique_whitelist_entries "$NEW_WHITELIST" "$SERVER_IP_FETCH")
                    echo -e "${GREEN}Detected Server Public IP: $SERVER_IP_FETCH${NC}"
                else
                    echo -e "${YELLOW}Warning: Could not fetch server public IP.${NC}"
                fi

                WG_IPS=$(detect_wireguard_ips)
                if [ -n "$WG_IPS" ]; then
                    NEW_WHITELIST=$(append_unique_whitelist_entries "$NEW_WHITELIST" "$WG_IPS")
                    echo -e "${GREEN}Detected WireGuard IP(s)/Subnet(s): $WG_IPS${NC}"
                else
                    echo -e "${YELLOW}No active WireGuard interface or /etc/wireguard/*.conf detected.${NC}"
                    echo -e "Enter custom WireGuard subnet/IP to include (e.g. 10.66.66.0/24, or press Enter to skip): \c"
                    read -r custom_wg
                    if [ -n "$custom_wg" ]; then
                        NEW_WHITELIST=$(append_unique_whitelist_entries "$NEW_WHITELIST" "$custom_wg")
                    fi
                fi

                if [ -n "$NEW_WHITELIST" ]; then
                    ACCEPTED_IP="$NEW_WHITELIST"
                    echo -e "${GREEN}IP Whitelist updated to: $ACCEPTED_IP${NC}"
                    save_config
                else
                    echo -e "${RED}No IPs detected to add.${NC}"
                fi
                sleep 1
                ;;
            2)
                echo -e "Enter IP address or CIDR subnet to add (space or comma-separated supported): \c"
                read -r ip_input
                if [ -n "$ip_input" ]; then
                    ACCEPTED_IP=$(append_unique_whitelist_entries "$ACCEPTED_IP" "$ip_input")
                    echo -e "${GREEN}IP Whitelist updated to: $ACCEPTED_IP${NC}"
                    save_config
                fi
                sleep 1
                ;;
            3)
                ACCEPTED_IP=""
                echo -e "${GREEN}IP Whitelist disabled. All IPs allowed.${NC}"
                save_config
                sleep 1
                ;;
            4|"") break ;;
            *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
        esac
    done
}

select_obs_performance_profile() {
    local HOST_CORES HOST_CPU
    HOST_CORES=$(nproc 2>/dev/null || echo "2")
    HOST_CPU=$(grep -m1 "model name" /proc/cpuinfo 2>/dev/null | cut -d: -f2 | xargs || echo "Unknown CPU")

    clear 2>/dev/null || true
    echo -e "${GREEN}=== OBS VPS Performance Profiles (Hostinger KVM Tuned) ===${NC}"
    echo -e "Detected Host CPU: ${CYAN}${HOST_CPU} (${HOST_CORES} vCPU)${NC}"
    echo -e "Active Profile:    ${YELLOW}$(get_obs_profile_label) [${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps | ${OBS_BRIDGE_PRESET} | ${OBS_BRIDGE_X264_PROFILE} | ${OBS_BRIDGE_THREADS}T | ${OBS_BRIDGE_BITRATE}kbps]${NC}"
    echo -e "Auto-Match Feed:   ${CYAN}${AUTO_MATCH_SOURCE}${NC} (keep 'false' to lock server output at 1920x1080 @ 30fps)"
    echo ""
    echo "  1) Hostinger KVM 2 Smooth 1080p30 (Default) - 1920x1080 @ 30fps | ultrafast | baseline | 2T | 4500 kbps"
    echo "  2) Hostinger KVM 2 Smooth 720p60            - 1280x720  @ 60fps | ultrafast | baseline | 2T | 4500 kbps"
    echo "  3) Hostinger KVM 2 1080p60 (High CPU)       - 1920x1080 @ 60fps | ultrafast | baseline | 2T | 4500 kbps"
    echo "  4) VPS 1-Core 720p60                        - 1280x720  @ 60fps | ultrafast | baseline | 1T | 4500 kbps"
    echo "  5) VPS 1-Core Ultra-Light 720p30            - 1280x720  @ 30fps | ultrafast | baseline | 1T | 3500 kbps"
    echo "  6) Hostinger KVM 4+ HQ 1080p30              - 1920x1080 @ 30fps | superfast | main     | 4T | 4500 kbps"
    echo "  7) Hostinger KVM 4+ HQ 1080p60              - 1920x1080 @ 60fps | superfast | high     | 4T | 6000 kbps"
    echo "  8) Custom Profile (Manual Resolution / FPS / Preset / Threads)"
    echo "  9) Back"
    echo -e "Select a profile [1-9]: \c"
    read -r prof_opt

    case $prof_opt in
        1)
            OBS_BRIDGE_PROFILE="hostinger_kvm2_1080p30"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="30"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="baseline"
            OBS_BRIDGE_THREADS="2"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 2 Smooth 1080p30 (4500 kbps, Auto-Match off) profile.${NC}"
            sleep 1
            ;;
        2)
            OBS_BRIDGE_PROFILE="hostinger_kvm2_720p60_4500"
            OBS_BRIDGE_RES="1280x720"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="baseline"
            OBS_BRIDGE_THREADS="2"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 2 Smooth 720p60 (4500 kbps) profile.${NC}"
            sleep 1
            ;;
        3)
            OBS_BRIDGE_PROFILE="hostinger_kvm2_1080p60_manual"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="baseline"
            OBS_BRIDGE_THREADS="2"
            OBS_BRIDGE_BITRATE="4500"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 2 1080p60 (4500 kbps) profile.${NC}"
            sleep 1
            ;;
        4)
            OBS_BRIDGE_PROFILE="vps_1core_720p60"
            OBS_BRIDGE_RES="1280x720"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="baseline"
            OBS_BRIDGE_THREADS="1"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied VPS 1-Core 720p60 (4500 kbps) profile.${NC}"
            sleep 1
            ;;
        5)
            OBS_BRIDGE_PROFILE="vps_1core_720p30"
            OBS_BRIDGE_RES="1280x720"
            OBS_BRIDGE_FPS="30"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="baseline"
            OBS_BRIDGE_THREADS="1"
            OBS_BRIDGE_BITRATE="3500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied VPS 1-Core Ultra-Light 720p30 profile.${NC}"
            sleep 1
            ;;
        6)
            OBS_BRIDGE_PROFILE="vps_4core_1080p30"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="30"
            OBS_BRIDGE_PRESET="superfast"
            OBS_BRIDGE_X264_PROFILE="main"
            OBS_BRIDGE_THREADS="4"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 4+ HQ 1080p30 profile.${NC}"
            sleep 1
            ;;
        7)
            OBS_BRIDGE_PROFILE="vps_4core_1080p60_manual"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="superfast"
            OBS_BRIDGE_X264_PROFILE="high"
            OBS_BRIDGE_THREADS="4"
            OBS_BRIDGE_BITRATE="6000"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 4+ HQ 1080p60 profile.${NC}"
            sleep 1
            ;;
        8)
            OBS_BRIDGE_PROFILE="custom"
            echo -e "Select Resolution (Current: ${OBS_BRIDGE_RES}):"
            echo "  1) 1920x1080"
            echo "  2) 1600x900"
            echo "  3) 1280x720"
            echo -e "Option: \c"
            read -r res_opt
            case $res_opt in
                1) OBS_BRIDGE_RES="1920x1080" ;;
                2) OBS_BRIDGE_RES="1600x900" ;;
                3) OBS_BRIDGE_RES="1280x720" ;;
            esac

            echo -e "Select FPS (Current: ${OBS_BRIDGE_FPS}):"
            echo "  1) 30 FPS (Recommended for smooth VPS output)"
            echo "  2) 60 FPS"
            echo -e "Option: \c"
            read -r fps_opt
            case $fps_opt in
                1) OBS_BRIDGE_FPS="30" ;;
                2) OBS_BRIDGE_FPS="60" ;;
            esac

            echo -e "Select x264 CPU Preset (Current: ${OBS_BRIDGE_PRESET}):"
            echo "  1) ultrafast (Lowest CPU)"
            echo "  2) superfast (Moderate CPU)"
            echo "  3) veryfast (High CPU)"
            echo -e "Option: \c"
            read -r pre_opt
            case $pre_opt in
                1) OBS_BRIDGE_PRESET="ultrafast" ;;
                2) OBS_BRIDGE_PRESET="superfast" ;;
                3) OBS_BRIDGE_PRESET="veryfast" ;;
            esac

            echo -e "Select H.264 Profile (Current: ${OBS_BRIDGE_X264_PROFILE}):"
            echo "  1) baseline (Fastest on KVM 2 - disables CABAC)"
            echo "  2) main (Balanced)"
            echo "  3) high (Best quality for 4+ cores)"
            echo -e "Option: \c"
            read -r h264_opt
            case $h264_opt in
                1) OBS_BRIDGE_X264_PROFILE="baseline" ;;
                2) OBS_BRIDGE_X264_PROFILE="main" ;;
                3) OBS_BRIDGE_X264_PROFILE="high" ;;
            esac

            echo -e "Enter x264 Encoder Threads (2 recommended for KVM 2, Current: ${OBS_BRIDGE_THREADS}): \c"
            read -r thr_in
            if [[ "$thr_in" =~ ^[0-9]+$ ]] && [ "$thr_in" -ge 1 ]; then
                OBS_BRIDGE_THREADS="$thr_in"
            fi
            save_config
            sleep 1
            ;;
        9|"") return ;;
        *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
    esac
}

configure_noalbs() {
    while true; do
        clear 2>/dev/null || true
        echo -e "${GREEN}=== Disconnection Protection & Full Headless OBS (NOALBS) ===${NC}"
        if [ "$NOALBS_ENABLED" == "true" ]; then
            echo -e "Status: ${GREEN}ENABLED (Full OBS Studio + NOALBS Protection Active)${NC}"
            echo -e "${CYAN}Flow: Standby ('${OBS_SCENE_LIVE}') -> Ingest RTMP/RTMPS -> Live ('${OBS_SCENE_LIVE}') <-> Drop/Disconnect ('${OBS_SCENE_BRB}') -> Timeout -> Offline Standby${NC}"
        else
            echo -e "Status: ${RED}DISABLED (Pure RTMP/RTMPS Mode — OBS & NOALBS Will NOT Be Installed)${NC}"
        fi
        echo ""
        echo "1) Toggle Disconnection Protection (Currently: $NOALBS_ENABLED)"
        echo "2) BRB Video MP4 URL [OBS Media Source] (Current: ${BRB_VIDEO_URL:-(None)})"
        echo "3) Loop BRB Video While Disconnected (Currently: $BRB_VIDEO_LOOP)"
        echo "4) Disconnect Stream Timeout After BRB Starts (Current: ${CLOUD_BRB_TIMEOUT} seconds)"
        echo "5) Low Bitrate Threshold -> Switch to '${OBS_SCENE_BRB}' (Current: <= $LOW_BITRATE kbps)"
        echo "6) Restore Bitrate Threshold -> Switch to '${OBS_SCENE_LIVE}' (Current: > $RESTORE_BITRATE kbps)"
        echo "7) Low Frame Rate Threshold -> Switch to '${OBS_SCENE_BRB}' (Current: <= ${LOW_FPS} fps [0 = off])"
        echo "8) Main/Live Scene Name (Current: $OBS_SCENE_LIVE)"
        echo "9) BRB Scene Name (Current: $OBS_SCENE_BRB)"
        echo "10) OBS Output Bitrate (Current: ${OBS_BRIDGE_BITRATE} kbps)"
        echo "11) OBS Performance Profile ($(get_obs_profile_label) | Res: ${OBS_BRIDGE_RES}, FPS: ${OBS_BRIDGE_FPS}, Preset: ${OBS_BRIDGE_PRESET}, ${OBS_BRIDGE_THREADS}T)"
        echo "12) Auto-Match Resolution & FPS to Incoming Feed (Currently: $AUTO_MATCH_SOURCE)"
        echo "13) OBS WebSocket Port (Current: $OBS_WS_PORT)"
        echo "14) OBS WebSocket Password (Current: ${OBS_WS_PASSWORD:-(Disabled/Local Only)})"
        echo "15) Back to Main Menu"
        echo -e "Select an option: \c"
        read -r noalbs_opt

        case $noalbs_opt in
            1)
                if [ "$NOALBS_ENABLED" == "true" ]; then
                    NOALBS_ENABLED="false"
                    CLOUD_BRB="false"
                else
                    NOALBS_ENABLED="true"
                    CLOUD_BRB="true"
                    FALLBACK_MODE="obs"
                fi
                save_config
                ;;
            2)
                echo -e "Enter Direct .mp4 URL for OBS Media Source (or type 'default' / 'clear'):"
                read -r input
                if [ "$input" == "clear" ] || [ "$input" == "CLEAR" ]; then
                    BRB_VIDEO_URL=""
                    save_config
                    echo -e "${GREEN}Cleared BRB Video URL.${NC}"
                    sleep 1
                elif [ "$input" == "default" ] || [ "$input" == "DEFAULT" ]; then
                    BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
                    save_config
                    echo -e "${GREEN}BRB Video URL set to default MP4 (zero-transcode direct source).${NC}"
                    sleep 1
                elif [ -n "$input" ]; then
                    BRB_VIDEO_URL="$input"
                    save_config
                    echo -e "${GREEN}BRB Video URL updated (zero-transcode direct source).${NC}"
                    sleep 1
                fi
                ;;
            3)
                [ "$BRB_VIDEO_LOOP" == "true" ] && BRB_VIDEO_LOOP="false" || BRB_VIDEO_LOOP="true"
                echo -e "${GREEN}BRB Video Loop set to: $BRB_VIDEO_LOOP${NC}"
                save_config
                sleep 1
                ;;
            4)
                echo -e "Enter seconds to loop BRB video before disconnecting stream & entering standby (Default: 300):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]] && [ "$input" -gt 0 ]; then
                    CLOUD_BRB_TIMEOUT="$input"
                    save_config
                    echo -e "${GREEN}Stream disconnect timeout updated to $CLOUD_BRB_TIMEOUT seconds.${NC}"
                    sleep 1
                elif [ -n "$input" ]; then
                    echo -e "${RED}Please enter a valid positive number of seconds.${NC}"
                    sleep 1
                fi
                ;;
            5)
                echo -e "Enter Low Bitrate Threshold in kbps (switches to '${OBS_SCENE_BRB}' at or below this; 1000 desktop / 500-700 IRL):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]]; then
                    LOW_BITRATE="$input"
                    if [ "$RESTORE_BITRATE" -lt "$LOW_BITRATE" ]; then
                        RESTORE_BITRATE="$LOW_BITRATE"
                    fi
                    save_config
                fi
                ;;
            6)
                echo -e "Enter Restore Bitrate Threshold in kbps (switches back to '${OBS_SCENE_LIVE}' above this, default 1000):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]]; then
                    RESTORE_BITRATE="$input"
                    save_config
                fi
                ;;
            7)
                echo -e "Enter Low Frame Rate Threshold in FPS (switches to '${OBS_SCENE_BRB}' at or below this; 0 to disable, default 15):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]]; then
                    LOW_FPS="$input"
                    save_config
                    echo -e "${GREEN}Low Frame Rate Threshold updated to ${LOW_FPS} fps.${NC}"
                    sleep 1
                fi
                ;;
            8)
                echo -e "Enter Main/Live Scene Name (Default: main):"
                read -r input
                [ -n "$input" ] && { OBS_SCENE_LIVE="$input"; save_config; }
                ;;
            9)
                echo -e "Enter BRB Scene Name (Default: brb):"
                read -r input
                [ -n "$input" ] && { OBS_SCENE_BRB="$input"; save_config; }
                ;;
            10)
                echo -e "Enter OBS Output Video Bitrate in kbps (Default: 4500):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]] && [ "$input" -ge 500 ]; then
                    OBS_BRIDGE_BITRATE="$input"
                    save_config
                fi
                ;;
            11)
                select_obs_performance_profile
                ;;
            12)
                [ "$AUTO_MATCH_SOURCE" == "true" ] && AUTO_MATCH_SOURCE="false" || AUTO_MATCH_SOURCE="true"
                echo -e "${GREEN}Auto-Match Resolution & FPS set to: $AUTO_MATCH_SOURCE${NC}"
                save_config
                sleep 1
                ;;
            13)
                echo -e "Enter OBS WebSocket Port (Default: 4455):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]]; then
                    OBS_WS_PORT="$input"
                    save_config
                fi
                ;;
            14)
                echo -e "Enter OBS WebSocket Password (leave blank to disable auth on local loopback):"
                read -r input
                OBS_WS_PASSWORD="$input"
                save_config
                ;;
            15) break ;;
            *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
        esac
    done
}

generate_fast_relay_dockerfile() {
    local src_df="$SCRIPT_DIR/Dockerfile"
    local out_df="$1"

    if [ ! -f "$src_df" ]; then
        return 1
    fi

    if ! command -v python3 &> /dev/null; then
        cp -f "$src_df" "$out_df"
        return 0
    fi

    python3 - "$src_df" "$out_df" << 'FAST_DF_EOF'
import pathlib
import re
import sys

src_path = pathlib.Path(sys.argv[1])
out_path = pathlib.Path(sys.argv[2])
raw_lines = src_path.read_text(encoding="utf-8", errors="ignore").splitlines()

blocks = []
buf = []
for line in raw_lines:
    buf.append(line)
    if line.rstrip().endswith("\\") and not line.lstrip().startswith("#"):
        continue
    blocks.append(buf)
    buf = []
if buf:
    blocks.append(buf)

speedup_lines = [
    "ENV DEBIAN_FRONTEND=noninteractive",
    "RUN if [ -d /etc/dpkg/dpkg.cfg.d ]; then echo 'force-unsafe-io' > /etc/dpkg/dpkg.cfg.d/02apt-speedup; fi \\",
    "    && if [ -d /etc/apt/apt.conf.d ]; then printf 'Acquire::ForceIPv4 \"true\";\\nAcquire::Languages \"none\";\\nAcquire::http::Timeout \"15\";\\nAcquire::Retries \"2\";\\n' > /etc/apt/apt.conf.d/99fast; fi",
]

upgrade_re = re.compile(r"\bapt(?:-get)?\s+(?:-[a-zA-Z0-9-]+\s+)*(?:dist-|full-)?upgrade\b")
install_re = re.compile(r"\binstall\b")
strip_chained_upgrade_re = re.compile(
    r"&&\s*apt(?:-get)?\s+(?:-[a-zA-Z0-9-]+\s+)*(?:dist-|full-)?upgrade(?:\s+-[a-zA-Z0-9-]+)*"
)

out_lines = []
injected_speedup = False

for block in blocks:
    joined = " ".join(part.strip().rstrip("\\").strip() for part in block)
    upper_joined = joined.upper()

    if upper_joined.startswith("RUN ") and upgrade_re.search(joined):
        if not install_re.search(joined):
            out_lines.append("# [CookieRTMPS Fast Build] Skipped slow full-image apt-get upgrade layer")
            continue
        else:
            cleaned = strip_chained_upgrade_re.sub("", joined)
            out_lines.append(cleaned)
            continue

    out_lines.extend(block)
    if not injected_speedup and upper_joined.startswith("FROM "):
        out_lines.extend(speedup_lines)
        injected_speedup = True

out_path.write_text("\n".join(out_lines) + "\n", encoding="utf-8")
FAST_DF_EOF
}

compute_build_hash() {
    if ! command -v python3 &> /dev/null; then
        echo ""
        return 0
    fi
    python3 - "$@" << 'HASH_PY_EOF'
import hashlib
import os
import pathlib
import sys

h = hashlib.sha256()
for target in sys.argv[1:]:
    p = pathlib.Path(target)
    if p.is_file():
        h.update(str(p.name).encode("utf-8"))
        h.update(b"\x00")
        h.update(p.read_bytes())
        h.update(b"\x00")
    elif p.is_dir():
        for root, dirs, files in os.walk(p):
            dirs.sort()
            for fname in sorted(files):
                fp = pathlib.Path(root) / fname
                if fp.is_file():
                    rel = fp.relative_to(p)
                    h.update(f"{p.name}/{rel}".encode("utf-8"))
                    h.update(b"\x00")
                    h.update(fp.read_bytes())
                    h.update(b"\x00")
print(h.hexdigest()[:24])
HASH_PY_EOF
}

generate_lightweight_obs_bridge() {
    local BRIDGE_DIR="$SCRIPT_DIR/obs-bridge"
    mkdir -p "$BRIDGE_DIR"

    cat << 'DOCKERFILE_EOF' > "$BRIDGE_DIR/Dockerfile"
FROM ubuntu:24.04

ENV DEBIAN_FRONTEND=noninteractive
ENV DISPLAY=:99
ENV LIBGL_ALWAYS_SOFTWARE=1
ENV GALLIUM_DRIVER=llvmpipe
ENV MESA_GL_VERSION_OVERRIDE=3.3
ENV MESA_GLSL_VERSION_OVERRIDE=330
ENV MESA_NO_ERROR=1
ENV QT_QPA_PLATFORM=xcb

RUN echo 'force-unsafe-io' > /etc/dpkg/dpkg.cfg.d/02apt-speedup \
    && printf 'Acquire::ForceIPv4 "true";\nAcquire::Languages "none";\nAcquire::http::Timeout "15";\nAcquire::Retries "2";\n' > /etc/apt/apt.conf.d/99fast \
    && printf 'deb http://mirrors.edge.kernel.org/ubuntu/ noble main universe\ndeb http://mirrors.edge.kernel.org/ubuntu/ noble-updates main universe\ndeb http://mirrors.edge.kernel.org/ubuntu/ noble-security main universe\n' > /etc/apt/sources.list \
    && printf 'deb [trusted=yes] http://ppa.launchpadcontent.net/obsproject/obs-studio/ubuntu noble main\n' > /etc/apt/sources.list.d/obs-studio.list \
    && (apt-get update || (rm -f /etc/apt/sources.list.d/obs-studio.list && apt-get update)) \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        libegl-mesa0 \
        libgbm1 \
        libgl1-mesa-dri \
        libgles2 \
        libglx-mesa0 \
        libnginx-mod-rtmp \
        nginx-light \
        obs-studio \
        pulseaudio \
        python3 \
        python3-websockets \
        xvfb \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && command -v obs >/dev/null \
    && find /usr/lib -name "obs-websocket.so" | grep -q .

WORKDIR /opt/obs-bridge
COPY setup_obs.py noalbs_controller.py test_obs_ws.py brb.html entrypoint.sh /opt/obs-bridge/
RUN chmod +x /opt/obs-bridge/entrypoint.sh /opt/obs-bridge/setup_obs.py /opt/obs-bridge/noalbs_controller.py /opt/obs-bridge/test_obs_ws.py

EXPOSE 1935
ENTRYPOINT ["/opt/obs-bridge/entrypoint.sh"]
DOCKERFILE_EOF

    cat << 'HTML_EOF' > "$BRIDGE_DIR/brb.html"
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<title>BRB Stream Protection</title>
<style>
  html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
  video { width: 100vw; height: 100vh; object-fit: cover; display: block; background: #000; }
</style>
</head>
<body>
  <video id="brbVideo" autoplay loop playsinline src="/brb_media.mp4"></video>
</body>
</html>
HTML_EOF

    cat << 'SETUP_PY_EOF' > "$BRIDGE_DIR/setup_obs.py"
#!/usr/bin/env python3
import configparser
import json
import os

PORT_RTMP = os.environ.get("PORT_RTMP", "1935")
APP_NAME = os.environ.get("APP_NAME", "live")
OBS_KEY = os.environ.get("OBS_KEY", "")
OBS_WS_PORT = int(os.environ.get("OBS_WS_PORT", "4455"))
OBS_WS_PASSWORD = os.environ.get("OBS_WS_PASSWORD", "")
OBS_SCENE_LIVE = os.environ.get("OBS_SCENE_LIVE", "main")
OBS_SCENE_BRB = os.environ.get("OBS_SCENE_BRB", "brb")
BRB_VIDEO_URL = os.environ.get("BRB_VIDEO_URL", "https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4")
BRB_VIDEO_LOOP = os.environ.get("BRB_VIDEO_LOOP", "true")
OBS_BRIDGE_BITRATE = int(os.environ.get("OBS_BRIDGE_BITRATE", "4500"))
OBS_BRIDGE_RES = os.environ.get("OBS_BRIDGE_RES", "1920x1080")
OBS_BRIDGE_FPS = int(os.environ.get("OBS_BRIDGE_FPS", "30"))
OBS_BRIDGE_PRESET = os.environ.get("OBS_BRIDGE_PRESET", "ultrafast")
OBS_BRIDGE_X264_PROFILE = os.environ.get("OBS_BRIDGE_X264_PROFILE", "baseline")
OBS_BRIDGE_THREADS = max(1, int(os.environ.get("OBS_BRIDGE_THREADS", "2")))
INTERNAL_RTMP_PORT = os.environ.get("INTERNAL_RTMP_PORT", "19359")
CHUNK_SIZE = os.environ.get("CHUNK_SIZE", "4096")
ACCEPTED_IP = os.environ.get("ACCEPTED_IP", "").strip()
RELAY_HOST = os.environ.get("RELAY_HOST", "127.0.0.1")
BRB_CACHE_PATH = "/tmp/brb_media.mp4"

try:
    res_w, res_h = [int(x) for x in OBS_BRIDGE_RES.lower().split("x", 1)]
    if res_w < 320 or res_h < 240:
        raise ValueError
except Exception:
    res_w, res_h = 1920, 1080


def is_valid_cached_mp4(path):
    try:
        if not os.path.isfile(path) or os.path.getsize(path) < 16384:
            return False
        with open(path, "rb") as f:
            head = f.read(64)
        return any(marker in head for marker in (b"ftyp", b"moov", b"mdat"))
    except OSError:
        return False


obs_root = "/root/.config/obs-studio"
profile_dir = os.path.join(obs_root, "basic", "profiles", "CookieRTMPS")
scenes_dir = os.path.join(obs_root, "basic", "scenes")
ws_plugin_dir = os.path.join(obs_root, "plugin_config", "obs-websocket")
os.makedirs(profile_dir, exist_ok=True)
os.makedirs(scenes_dir, exist_ok=True)
os.makedirs(ws_plugin_dir, exist_ok=True)

# 0. OBS WebSocket v5 plugin config
ws_config = {
    "alerts_enabled": False,
    "auth_required": bool(OBS_WS_PASSWORD),
    "first_load": False,
    "server_enabled": True,
    "server_password": OBS_WS_PASSWORD,
    "server_port": OBS_WS_PORT,
}
with open(os.path.join(ws_plugin_dir, "config.json"), "w", encoding="utf-8") as f:
    json.dump(ws_config, f, indent=2)

# 1. Global / User INI (PreviewEnabled=false removes GUI OpenGL overhead)
for ini_name in ("global.ini", "user.ini"):
    cfg = configparser.ConfigParser()
    cfg.optionxform = str
    cfg["General"] = {
        "FirstRun": "true",
        "Pre19Defaults": "false",
        "Pre21Defaults": "false",
        "Pre23Defaults": "false",
        "Pre24.1Defaults": "false",
        "EnableAutoUpdates": "false",
        "ConfirmOnExit": "false",
    }
    cfg["Basic"] = {
        "Profile": "CookieRTMPS",
        "ProfileDir": "CookieRTMPS",
        "SceneCollection": "CookieRTMPS",
        "SceneCollectionFile": "CookieRTMPS",
    }
    cfg["BasicWindow"] = {
        "Migrated": "true",
        "PreviewEnabled": "false",
        "PreviewProgramMode": "false",
        "ShowStatusBar": "false",
        "ShowListboxToolbars": "false",
    }
    cfg["OBSWebSocket"] = {
        "FirstLoad": "false",
        "ServerEnabled": "true",
        "ServerPort": str(OBS_WS_PORT),
        "AuthRequired": "true" if OBS_WS_PASSWORD else "false",
        "ServerPassword": OBS_WS_PASSWORD,
        "AlertsEnabled": "false",
    }
    with open(os.path.join(obs_root, ini_name), "w", encoding="utf-8") as f:
        cfg.write(f, space_around_delimiters=False)

# 2. OBS Encoding Profile (Locked 1920x1080 @ 30fps default for smooth VPS output)
audio_bitrate = "128" if OBS_BRIDGE_THREADS <= 1 else "160"

basic_ini = configparser.ConfigParser()
basic_ini.optionxform = str
basic_ini["General"] = {"Name": "CookieRTMPS"}
basic_ini["Video"] = {
    "BaseCX": str(res_w),
    "BaseCY": str(res_h),
    "OutputCX": str(res_w),
    "OutputCY": str(res_h),
    "FPSType": "0",
    "FPSCommon": str(OBS_BRIDGE_FPS),
    "FPSInt": str(OBS_BRIDGE_FPS),
    "FPSNum": str(OBS_BRIDGE_FPS),
    "FPSDen": "1",
    "ScaleType": "bilinear",
    "ColorFormat": "NV12",
    "ColorSpace": "709",
    "ColorRange": "Partial",
}
basic_ini["Output"] = {
    "Mode": "Advanced",
    "Reconnect": "true",
    "RetryDelay": "2",
    "MaxRetries": "25",
    "NewSocketLoopEnable": "true",
    "LowLatencyEnable": "false",
}
basic_ini["AdvOut"] = {
    "ApplyServiceSettings": "false",
    "TrackIndex": "1",
    "Encoder": "obs_x264",
    "AudioEncoder": "ffmpeg_aac",
    "Rescale": "false",
    "Track1Bitrate": audio_bitrate,
    "Track1Name": "Track1",
}
basic_ini["Audio"] = {
    "SampleRate": "48000",
    "ChannelSetup": "Stereo",
}
with open(os.path.join(profile_dir, "basic.ini"), "w", encoding="utf-8") as f:
    basic_ini.write(f, space_around_delimiters=False)

# Hostinger shared AMD EPYC x264 tuning (lowest CPU path for smooth 1080p30 @ 4500 kbps CBR)
host_cores = os.cpu_count() or 2
if host_cores <= 1:
    effective_x264_threads = 1
elif host_cores == 2:
    effective_x264_threads = min(OBS_BRIDGE_THREADS, 2)
elif host_cores <= 4:
    effective_x264_threads = min(OBS_BRIDGE_THREADS, 3)
else:
    effective_x264_threads = min(OBS_BRIDGE_THREADS, max(host_cores - 2, 4), 6)

x264_opts = [
    f"threads={effective_x264_threads}",
    "sliced-threads=0",
    "sync-lookahead=0",
    "rc-lookahead=0",
    "bframes=0",
    "scenecut=0",
    "aq-mode=0",
    "mbtree=0",
    "weightp=0",
    "ref=1",
]

if host_cores <= 2:
    x264_opts.extend(["subme=0", "me=dia", "trellis=0", "partitions=none", "8x8dct=0", "psy=0"])

if OBS_BRIDGE_X264_PROFILE == "baseline":
    x264_opts.append("cabac=0")

stream_encoder_json = {
    "bitrate": OBS_BRIDGE_BITRATE,
    "buffer_size": OBS_BRIDGE_BITRATE,
    "keyint_sec": 2,
    "preset": OBS_BRIDGE_PRESET,
    "profile": OBS_BRIDGE_X264_PROFILE,
    "rate_control": "CBR",
    "tune": "",
    "use_bufsize": True,
    "x264opts": " ".join(x264_opts),
}
with open(os.path.join(profile_dir, "streamEncoder.json"), "w", encoding="utf-8") as f:
    json.dump(stream_encoder_json, f, indent=2)

# 3. OBS Output Target -> CookieRTMPS internal relay
relay_stream_key = OBS_KEY if OBS_KEY else "cookiertmps"
service_json = {
    "type": "rtmp_custom",
    "settings": {
        "server": f"rtmp://{RELAY_HOST}:{INTERNAL_RTMP_PORT}/{APP_NAME}",
        "key": relay_stream_key,
        "use_auth": False,
    },
}
with open(os.path.join(profile_dir, "service.json"), "w", encoding="utf-8") as f:
    json.dump(service_json, f, indent=2)

# 4. OBS Scene Collection: 'main' (Universal RTMP feed for NVENC/x264/IRL Pro) + 'brb' (Native FFmpeg Media Source)
ingest_url = f"rtmp://127.0.0.1:{PORT_RTMP}/{APP_NAME}"
if OBS_KEY:
    ingest_url = f"{ingest_url}/{OBS_KEY}"

should_loop = BRB_VIDEO_LOOP.lower() == "true"
if is_valid_cached_mp4(BRB_CACHE_PATH):
    brb_settings = {
        "is_local_file": True,
        "local_file": BRB_CACHE_PATH,
        "looping": should_loop,
        "restart_on_activate": True,
        "clear_on_media_end": False,
        "close_when_inactive": True,
        "hw_decode": False,
    }
else:
    brb_settings = {
        "is_local_file": False,
        "input": BRB_VIDEO_URL,
        "buffering_mb": 2,
        "reconnect_delay_sec": 1,
        "restart_on_activate": True,
        "clear_on_media_end": False,
        "close_when_inactive": True,
        "hw_decode": False,
    }

brb_source_def = {
    "prev_ver": 503316480,
    "name": "BRB_Media_Source",
    "uuid": "44444444-4444-4444-8444-444444444444",
    "id": "ffmpeg_source",
    "versioned_id": "ffmpeg_source",
    "settings": brb_settings,
    "mixers": 255,
    "sync": 0,
    "flags": 0,
    "volume": 1.0,
    "balance": 0.5,
    "enabled": True,
    "muted": False,
    "push-to-mute": False,
    "push-to-mute-delay": 0,
    "push-to-talk": False,
    "push-to-talk-delay": 0,
    "hotkeys": {},
    "deinterlace_mode": 0,
    "deinterlace_field_order": 0,
    "monitoring_type": 0,
    "private_settings": {},
}

def make_scene_item(item_id, name, source_uuid):
    return {
        "name": name,
        "source_uuid": source_uuid,
        "visible": True,
        "locked": False,
        "rot": 0.0,
        "pos": {"x": 0.0, "y": 0.0},
        "scale": {"x": 1.0, "y": 1.0},
        "align": 5,
        "bounds_type": 2,
        "bounds_align": 0,
        "bounds": {"x": float(res_w), "y": float(res_h)},
        "crop_left": 0,
        "crop_top": 0,
        "crop_right": 0,
        "crop_bottom": 0,
        "id": item_id,
        "group_item_backup": False,
        "scale_filter": "disable",
        "blend_method": "default",
        "blend_type": "normal",
        "show_transition": {"duration": 0},
        "hide_transition": {"duration": 0},
        "private_settings": {},
    }

scene_collection = {
    "current_scene": OBS_SCENE_LIVE,
    "current_program_scene": OBS_SCENE_LIVE,
    "scene_order": [
        {"name": OBS_SCENE_LIVE},
        {"name": OBS_SCENE_BRB},
    ],
    "name": "CookieRTMPS",
    "sources": [
        {
            "prev_ver": 503316480,
            "name": OBS_SCENE_LIVE,
            "uuid": "11111111-1111-4111-8111-111111111111",
            "id": "scene",
            "versioned_id": "scene",
            "settings": {
                "id_counter": 1,
                "custom_size": False,
                "items": [
                    make_scene_item(1, "RTMP_Ingest_Source", "22222222-2222-4222-8222-222222222222")
                ],
            },
            "mixers": 0,
            "sync": 0,
            "flags": 0,
            "volume": 1.0,
            "balance": 0.5,
            "enabled": True,
            "muted": False,
            "push-to-mute": False,
            "push-to-mute-delay": 0,
            "push-to-talk": False,
            "push-to-talk-delay": 0,
            "hotkeys": {},
            "deinterlace_mode": 0,
            "deinterlace_field_order": 0,
            "monitoring_type": 0,
            "private_settings": {},
        },
        {
            "prev_ver": 503316480,
            "name": "RTMP_Ingest_Source",
            "uuid": "22222222-2222-4222-8222-222222222222",
            "id": "ffmpeg_source",
            "versioned_id": "ffmpeg_source",
            "settings": {
                "is_local_file": False,
                "input": ingest_url,
                "input_format": "",
                "ffmpeg_options": "rtmp_live=live rtmp_buffer=1000 fflags=genpts+discardcorrupt analyzeduration=1500000 probesize=1500000",
                "buffering_mb": 2,
                "speed_percent": 100,
                "reconnect_delay_sec": 1,
                "restart_on_activate": True,
                "close_when_inactive": True,
                "clear_on_media_end": False,
                "hw_decode": False,
                "linear_alpha": False,
            },
            "mixers": 255,
            "sync": 0,
            "flags": 0,
            "volume": 1.0,
            "balance": 0.5,
            "enabled": True,
            "muted": False,
            "push-to-mute": False,
            "push-to-mute-delay": 0,
            "push-to-talk": False,
            "push-to-talk-delay": 0,
            "hotkeys": {},
            "deinterlace_mode": 0,
            "deinterlace_field_order": 0,
            "monitoring_type": 0,
            "private_settings": {},
        },
        {
            "prev_ver": 503316480,
            "name": OBS_SCENE_BRB,
            "uuid": "33333333-3333-4333-8333-333333333333",
            "id": "scene",
            "versioned_id": "scene",
            "settings": {
                "id_counter": 1,
                "custom_size": False,
                "items": [
                    make_scene_item(1, "BRB_Media_Source", "44444444-4444-4444-8444-444444444444")
                ],
            },
            "mixers": 0,
            "sync": 0,
            "flags": 0,
            "volume": 1.0,
            "balance": 0.5,
            "enabled": True,
            "muted": False,
            "push-to-mute": False,
            "push-to-mute-delay": 0,
            "push-to-talk": False,
            "push-to-talk-delay": 0,
            "hotkeys": {},
            "deinterlace_mode": 0,
            "deinterlace_field_order": 0,
            "monitoring_type": 0,
            "private_settings": {},
        },
        brb_source_def,
    ],
}
with open(os.path.join(scenes_dir, "CookieRTMPS.json"), "w", encoding="utf-8") as f:
    json.dump(scene_collection, f, indent=2)

# 5. Local Nginx-RTMP Ingest Receiver (universal passthrough for NVENC H.264, x264, QSV, AMF, IRL Pro)
allow_rules = "            allow publish 127.0.0.1;\n"
ip_entries = []
for raw_ip in ACCEPTED_IP.replace(",", " ").split():
    clean_ip = raw_ip.strip()
    if clean_ip and clean_ip != "127.0.0.1" and clean_ip not in ip_entries:
        ip_entries.append(clean_ip)

if ip_entries or "127.0.0.1" in ACCEPTED_IP.replace(",", " ").split():
    if RELAY_HOST != "127.0.0.1":
        allow_rules += "            allow publish 172.16.0.0/12;\n"
    for ip_entry in ip_entries:
        allow_rules += f"            allow publish {ip_entry};\n"
    allow_rules += "            deny publish all;\n"
else:
    allow_rules += "            allow publish all;\n"

escaped_obs_key = OBS_KEY.replace("\\", "\\\\").replace('"', '\\"')
on_publish_directive = ""
if OBS_KEY:
    on_publish_directive = (
        "            notify_method get;\n"
        "            on_publish http://127.0.0.1:8090/auth;\n"
    )

nginx_conf = f"""load_module modules/ngx_rtmp_module.so;
worker_processes 1;
events {{
    worker_connections 1024;
}}

rtmp {{
    server {{
        listen {PORT_RTMP};
        chunk_size {CHUNK_SIZE};
        buflen 1s;
        timeout 15s;
        ping 5s;
        ping_timeout 5s;

        application {APP_NAME} {{
            live on;
            record off;
            meta copy;
            interleave off;
            wait_key on;
            wait_video off;
            drop_idle_publisher 10s;
{allow_rules}{on_publish_directive}            allow play 127.0.0.1;
            deny play all;
        }}

        application vertical {{
            live on;
            record off;
            meta copy;
            interleave off;
            wait_key on;
            wait_
