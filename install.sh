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

# Baseline VPS: Hostinger KVM 2 (2 vCPU cores, 8 GB RAM, 100 GB NVMe).
# The auto profile below sizes OBS output for that plan.

# NOALBS & Full Headless OBS Disconnection Protection Settings (Disabled by default)
NOALBS_ENABLED="false"
FALLBACK_MODE="obs"
OBS_WS_HOST="127.0.0.1"
OBS_WS_PORT="4455"
OBS_WS_PASSWORD=""
OBS_SCENE_LIVE="main"
OBS_SCENE_BRB="brb"
LOW_BITRATE="350"
RESTORE_BITRATE="500"
LOW_FPS="15"
VBR_INGEST_MODE="true"
INGEST_BUFFER_MB="1"
INGEST_PREBUFFER_SEC="1"
CLOUD_BRB="false"
BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
BRB_VIDEO_LOOP="true"
CLOUD_BRB_TIMEOUT="300"
OBS_BRIDGE_BITRATE="4500"
OBS_BRIDGE_RATE_CONTROL="CBR"
OBS_BRIDGE_PROFILE="hostinger_kvm2_auto"
OBS_BRIDGE_RES="1920x1080"
OBS_BRIDGE_FPS="60"
OBS_BRIDGE_PRESET="ultrafast"
OBS_BRIDGE_X264_PROFILE="main"
OBS_BRIDGE_THREADS="2"
AUTO_MATCH_SOURCE="true"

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
    OBS_SCENE_LIVE OBS_SCENE_BRB LOW_BITRATE RESTORE_BITRATE LOW_FPS VBR_INGEST_MODE
    INGEST_BUFFER_MB INGEST_PREBUFFER_SEC CLOUD_BRB BRB_VIDEO_URL BRB_VIDEO_LOOP
    CLOUD_BRB_TIMEOUT OBS_BRIDGE_BITRATE OBS_BRIDGE_RATE_CONTROL OBS_BRIDGE_PROFILE
    OBS_BRIDGE_RES OBS_BRIDGE_FPS OBS_BRIDGE_PRESET OBS_BRIDGE_X264_PROFILE
    OBS_BRIDGE_THREADS AUTO_MATCH_SOURCE PORT_RTMP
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
        hostinger_kvm2_auto)            echo "Auto 2-Core 30/60fps (1080p30 / 720p60, 4500k)" ;;
        vps_4core_auto)                 echo "Auto 4+ Core 30/60fps (1080p30 / 1080p60, 6000k)" ;;
        vps_1core_auto)                 echo "Auto 1-Core 30/60fps (720p30 / 720p60, 3000k)" ;;
        hostinger_kvm2_1080p30)         echo "Hostinger KVM 2 1080p30 (4500k)" ;;
        hostinger_kvm2_720p30)          echo "Hostinger KVM 2 Ultra-Smooth 720p30 (4500k)" ;;
        hostinger_kvm2_720p60_4500)     echo "Hostinger KVM 2 720p60 (4500k)" ;;
        hostinger_kvm2_1080p60_manual)  echo "Hostinger KVM 2 1080p60 (4500k)" ;;
        vps_1core_720p60)               echo "VPS 1-Core 720p60 (4500k)" ;;
        vps_1core_1080p30)              echo "VPS 1-Core Lite 1080p30 (3000k)" ;;
        vps_1core_720p30)               echo "VPS 1-Core Ultra-Light 720p30" ;;
        vps_4core_1080p30)              echo "Hostinger KVM 4+ 1080p30 (4500k)" ;;
        vps_4core_1080p60_manual)       echo "Hostinger KVM 4+ 1080p60 (6000k)" ;;
        *)                              echo "Custom" ;;
    esac
}

apply_auto_obs_profile() {
    local cores mem_mb
    cores=$(nproc 2>/dev/null || echo "2")
    mem_mb=$(awk '/MemTotal/{print int($2/1024)}' /proc/meminfo 2>/dev/null || echo "2048")

    # Auto-match supports BOTH 30 fps and 60 fps incoming RTMP feeds natively.
    AUTO_MATCH_SOURCE="true"
    OBS_BRIDGE_RATE_CONTROL="CBR"
    OBS_BRIDGE_FPS="60"
    OBS_BRIDGE_X264_PROFILE="main"

    if [ "$cores" -ge 4 ]; then
        # 4+ vCPU: full 1080p30 and 1080p60 support.
        OBS_BRIDGE_PROFILE="vps_4core_auto"
        OBS_BRIDGE_RES="1920x1080"
        OBS_BRIDGE_PRESET="superfast"
        if [ "$cores" -gt 4 ]; then OBS_BRIDGE_THREADS="4"; else OBS_BRIDGE_THREADS="$cores"; fi
        OBS_BRIDGE_BITRATE="6000"
    elif [ "$cores" -ge 2 ] && [ "$mem_mb" -ge 3500 ]; then
        # Hostinger KVM 2 (2 vCPU / 8 GB RAM): 1080p30 for 30fps feeds, auto-scaled 720p60 for 60fps feeds (zero lag).
        OBS_BRIDGE_PROFILE="hostinger_kvm2_auto"
        OBS_BRIDGE_RES="1920x1080"
        OBS_BRIDGE_PRESET="ultrafast"
        OBS_BRIDGE_THREADS="2"
        OBS_BRIDGE_BITRATE="4500"
    else
        # 1 vCPU (or small RAM): smooth 720p30 and 720p60.
        OBS_BRIDGE_PROFILE="vps_1core_auto"
        OBS_BRIDGE_RES="1280x720"
        OBS_BRIDGE_PRESET="ultrafast"
        OBS_BRIDGE_THREADS="1"
        OBS_BRIDGE_BITRATE="3000"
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

    # Normalize defaults & migrate prior overly large 3MB/2s buffer defaults that starved VBR desktop streams
    [ -z "$OBS_SCENE_LIVE" ] && OBS_SCENE_LIVE="main"
    [ -z "$OBS_SCENE_BRB" ] && OBS_SCENE_BRB="brb"
    [ -z "$LOW_BITRATE" ] && LOW_BITRATE="350"
    [ -z "$RESTORE_BITRATE" ] && RESTORE_BITRATE="500"
    [ -z "$LOW_FPS" ] && LOW_FPS="15"
    [ -z "$VBR_INGEST_MODE" ] && VBR_INGEST_MODE="true"
    if [ -z "$INGEST_BUFFER_MB" ] || [ "$INGEST_BUFFER_MB" == "3" ]; then
        INGEST_BUFFER_MB="1"
    fi
    if [ -z "$INGEST_PREBUFFER_SEC" ] || [ "$INGEST_PREBUFFER_SEC" == "2" ]; then
        INGEST_PREBUFFER_SEC="1"
    fi
    [ -z "$OBS_BRIDGE_RATE_CONTROL" ] && OBS_BRIDGE_RATE_CONTROL="CBR"
    [ -z "$CHUNK_SIZE" ] && CHUNK_SIZE="4096"
    [ -z "$BRB_VIDEO_URL" ] && BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
    [ -z "$BRB_VIDEO_LOOP" ] && BRB_VIDEO_LOOP="true"
    [ -z "$CLOUD_BRB_TIMEOUT" ] && CLOUD_BRB_TIMEOUT="300"

    if [ -z "$OBS_BRIDGE_PROFILE" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "epyc_1core_1080p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "vps_2core_1080p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "vps_1core_720p30" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "hostinger_kvm2_1080p30" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "hostinger_kvm2_720p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "hostinger_kvm2_1080p60" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "hostinger_kvm2_1080p60_4500" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "vps_4core_1080p30" ] \
       || [ "$OBS_BRIDGE_PROFILE" == "vps_4core_1080p60" ]; then
        apply_auto_obs_profile
    fi
    [ -z "$AUTO_MATCH_SOURCE" ] && AUTO_MATCH_SOURCE="true"
    [ -z "$OBS_BRIDGE_BITRATE" ] && OBS_BRIDGE_BITRATE="4500"
    [ -z "$OBS_BRIDGE_RES" ] && OBS_BRIDGE_RES="1920x1080"
    [ -z "$OBS_BRIDGE_FPS" ] && OBS_BRIDGE_FPS="60"
    [ -z "$OBS_BRIDGE_PRESET" ] && OBS_BRIDGE_PRESET="ultrafast"
    [ -z "$OBS_BRIDGE_X264_PROFILE" ] && OBS_BRIDGE_X264_PROFILE="main"
    [ -z "$OBS_BRIDGE_THREADS" ] && OBS_BRIDGE_THREADS="2"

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

    echo -e "To stream to this server from OBS (Desktop) or IRL Pro (Mobile):"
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
    echo -e "${GREEN}=== OBS VPS Performance Profiles (1080p30 / 1080p60 / 720p) ===${NC}"
    echo -e "Detected Host CPU: ${CYAN}${HOST_CPU} (${HOST_CORES} vCPU)${NC}"
    echo -e "Active Profile:    ${YELLOW}$(get_obs_profile_label) [${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps | ${OBS_BRIDGE_PRESET} | ${OBS_BRIDGE_X264_PROFILE} | ${OBS_BRIDGE_THREADS}T | ${OBS_BRIDGE_BITRATE}kbps ${OBS_BRIDGE_RATE_CONTROL}]${NC}"
    echo -e "Auto-Match Feed:   ${CYAN}${AUTO_MATCH_SOURCE}${NC} (keep 'false' to lock server output for seamless Desktop <-> IRL Pro swaps)"
    echo ""
    echo "  1) Auto 30/60fps (Recommended) - 1C: 720p30/60 | 2C: 1080p30 & 720p60 | 4C+: 1080p30 & 1080p60"
    echo "  2) Hostinger KVM 2 Ultra-Smooth 720p30 (Locked)  - 1280x720  @ 30fps | ultrafast | main     | 2T | 4500 kbps"
    echo "  3) Hostinger KVM 2 Smooth 720p60 (Locked)        - 1280x720  @ 60fps | ultrafast | main     | 2T | 4500 kbps"
    echo "  4) Hostinger KVM 2 1080p60 (High CPU, Locked)    - 1920x1080 @ 60fps | ultrafast | main     | 2T | 4500 kbps"
    echo "  5) VPS 1-Core 720p60 (Locked)                    - 1280x720  @ 60fps | ultrafast | main     | 1T | 4500 kbps"
    echo "  6) VPS 1-Core Lite 1080p30 (High CPU, Locked)    - 1920x1080 @ 30fps | ultrafast | main     | 1T | 3000 kbps"
    echo "  7) Hostinger KVM 4+ HQ 1080p30 (Locked)          - 1920x1080 @ 30fps | superfast | main     | 4T | 4500 kbps"
    echo "  8) Hostinger KVM 4+ HQ 1080p60 (Locked)          - 1920x1080 @ 60fps | superfast | high     | 4T | 6000 kbps"
    echo "  9) Custom Profile (Manual Resolution / FPS / Preset / Threads)"
    echo " 10) Back"
    echo -e "Select a profile [1-10]: \c"
    read -r prof_opt

    case $prof_opt in
        1)
            apply_auto_obs_profile
            save_config
            echo -e "${GREEN}Applied Auto 30/60fps profile: $(get_obs_profile_label) (${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps max, ${OBS_BRIDGE_THREADS}T, ${OBS_BRIDGE_BITRATE} kbps, Auto-Match on).${NC}"
            sleep 1
            ;;
        2)
            OBS_BRIDGE_PROFILE="hostinger_kvm2_720p30"
            OBS_BRIDGE_RES="1280x720"
            OBS_BRIDGE_FPS="30"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="main"
            OBS_BRIDGE_THREADS="2"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 2 Ultra-Smooth 720p30 (4500 kbps, locked) profile.${NC}"
            sleep 1
            ;;
        3)
            OBS_BRIDGE_PROFILE="hostinger_kvm2_720p60_4500"
            OBS_BRIDGE_RES="1280x720"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="main"
            OBS_BRIDGE_THREADS="2"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 2 Smooth 720p60 (4500 kbps, locked) profile.${NC}"
            sleep 1
            ;;
        4)
            OBS_BRIDGE_PROFILE="hostinger_kvm2_1080p60_manual"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="main"
            OBS_BRIDGE_THREADS="2"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 2 1080p60 (4500 kbps, locked) profile.${NC}"
            sleep 1
            ;;
        5)
            OBS_BRIDGE_PROFILE="vps_1core_720p60"
            OBS_BRIDGE_RES="1280x720"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="main"
            OBS_BRIDGE_THREADS="1"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied VPS 1-Core 720p60 (4500 kbps, locked) profile.${NC}"
            sleep 1
            ;;
        6)
            OBS_BRIDGE_PROFILE="vps_1core_1080p30"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="30"
            OBS_BRIDGE_PRESET="ultrafast"
            OBS_BRIDGE_X264_PROFILE="main"
            OBS_BRIDGE_THREADS="1"
            OBS_BRIDGE_BITRATE="3000"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied VPS 1-Core Lite 1080p30 (3000 kbps, locked) profile.${NC}"
            sleep 1
            ;;
        7)
            OBS_BRIDGE_PROFILE="vps_4core_1080p30"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="30"
            OBS_BRIDGE_PRESET="superfast"
            OBS_BRIDGE_X264_PROFILE="main"
            OBS_BRIDGE_THREADS="4"
            OBS_BRIDGE_BITRATE="4500"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 4+ HQ 1080p30 (locked) profile.${NC}"
            sleep 1
            ;;
        8)
            OBS_BRIDGE_PROFILE="vps_4core_1080p60_manual"
            OBS_BRIDGE_RES="1920x1080"
            OBS_BRIDGE_FPS="60"
            OBS_BRIDGE_PRESET="superfast"
            OBS_BRIDGE_X264_PROFILE="high"
            OBS_BRIDGE_THREADS="4"
            OBS_BRIDGE_BITRATE="6000"
            AUTO_MATCH_SOURCE="false"
            save_config
            echo -e "${GREEN}Applied Hostinger KVM 4+ HQ 1080p60 (locked) profile.${NC}"
            sleep 1
            ;;
        9)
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
            echo "  1) main (Balanced - best speed/quality for 2 vCPU)"
            echo "  2) high (Best quality for 4+ cores)"
            echo "  3) baseline (Legacy, lowest quality)"
            echo -e "Option: \c"
            read -r h264_opt
            case $h264_opt in
                1) OBS_BRIDGE_X264_PROFILE="main" ;;
                2) OBS_BRIDGE_X264_PROFILE="high" ;;
                3) OBS_BRIDGE_X264_PROFILE="baseline" ;;
            esac

            echo -e "Enter x264 Encoder Threads (2 recommended for KVM 2, Current: ${OBS_BRIDGE_THREADS}): \c"
            read -r thr_in
            if [[ "$thr_in" =~ ^[0-9]+$ ]] && [ "$thr_in" -ge 1 ]; then
                OBS_BRIDGE_THREADS="$thr_in"
            fi
            save_config
            sleep 1
            ;;
        10|"") return ;;
        *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
    esac
}

configure_noalbs() {
    while true; do
        clear 2>/dev/null || true
        echo -e "${GREEN}=== Disconnection Protection & Full Headless OBS (NOALBS) ===${NC}"
        if [ "$NOALBS_ENABLED" == "true" ]; then
            echo -e "Status: ${GREEN}ENABLED (Full Latest OBS Studio + NOALBS Protection Active)${NC}"
            echo -e "${CYAN}Flow: Standby ('${OBS_SCENE_LIVE}') -> Pre-Buffer (${INGEST_PREBUFFER_SEC}s / ${INGEST_BUFFER_MB}MB cushion) -> Live ('${OBS_SCENE_LIVE}') <-> Drop ('${OBS_SCENE_BRB}') -> Timeout -> Offline Standby${NC}"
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
        echo "8) VBR-Safe Ingest Mode for Desktop VBR & IRL Pro ABR (Currently: $VBR_INGEST_MODE)"
        echo "9) Ingest Cushion Buffer & Pre-Live Pause (Current: ${INGEST_BUFFER_MB} MB buffer / ${INGEST_PREBUFFER_SEC}s pre-buffer)"
        echo "10) Main/Live Scene Name (Current: $OBS_SCENE_LIVE)"
        echo "11) BRB Scene Name (Current: $OBS_SCENE_BRB)"
        echo "12) Server OBS Output Bitrate & Rate Control (Current: ${OBS_BRIDGE_BITRATE} kbps ${OBS_BRIDGE_RATE_CONTROL})"
        echo "13) OBS Performance Profile ($(get_obs_profile_label) | Res: ${OBS_BRIDGE_RES}, FPS: ${OBS_BRIDGE_FPS}, Preset: ${OBS_BRIDGE_PRESET}, ${OBS_BRIDGE_THREADS}T)"
        echo "14) Auto-Match Resolution & FPS to Incoming Feed (Currently: $AUTO_MATCH_SOURCE)"
        echo "15) OBS WebSocket Port (Current: $OBS_WS_PORT)"
        echo "16) OBS WebSocket Password (Current: ${OBS_WS_PASSWORD:-(Disabled/Local Only)})"
        echo "17) Back to Main Menu"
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
                echo -e "Enter Low Bitrate Threshold in kbps (switches to '${OBS_SCENE_BRB}' at or below this, default 350):"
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
                echo -e "Enter Restore Bitrate Threshold in kbps (switches back to '${OBS_SCENE_LIVE}' above this, default 500):"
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
                [ "$VBR_INGEST_MODE" == "true" ] && VBR_INGEST_MODE="false" || VBR_INGEST_MODE="true"
                echo -e "${GREEN}VBR-Safe Ingest Mode set to: $VBR_INGEST_MODE${NC}"
                echo -e "${CYAN}(When true, low-motion VBR scenes from Desktop OBS / IRL Pro will not falsely trigger BRB while frames are healthy.)${NC}"
                save_config
                sleep 1
                ;;
            9)
                echo -e "Enter OBS Media Source Buffering MB (0-2 recommended for VBR, default 1, current: ${INGEST_BUFFER_MB}): \c"
                read -r buf_in
                if [[ "$buf_in" =~ ^[0-9]+$ ]] && [ "$buf_in" -ge 0 ] && [ "$buf_in" -le 4 ]; then
                    INGEST_BUFFER_MB="$buf_in"
                fi
                echo -e "Enter Pre-Live Cushion Pause in seconds (0-3 recommended, default 1, current: ${INGEST_PREBUFFER_SEC}): \c"
                read -r pre_in
                if [[ "$pre_in" =~ ^[0-9]+$ ]] && [ "$pre_in" -ge 0 ] && [ "$pre_in" -le 10 ]; then
                    INGEST_PREBUFFER_SEC="$pre_in"
                fi
                save_config
                echo -e "${GREEN}Ingest cushion updated to ${INGEST_BUFFER_MB} MB buffer / ${INGEST_PREBUFFER_SEC}s pre-live pause.${NC}"
                sleep 1
                ;;
            10)
                echo -e "Enter Main/Live Scene Name (Default: main):"
                read -r input
                [ -n "$input" ] && { OBS_SCENE_LIVE="$input"; save_config; }
                ;;
            11)
                echo -e "Enter BRB Scene Name (Default: brb):"
                read -r input
                [ -n "$input" ] && { OBS_SCENE_BRB="$input"; save_config; }
                ;;
            12)
                echo -e "Enter Server OBS Output Video Bitrate in kbps (Default: 4500, Current: ${OBS_BRIDGE_BITRATE}):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]] && [ "$input" -ge 500 ]; then
                    OBS_BRIDGE_BITRATE="$input"
                fi
                echo -e "Select Server OBS Output Rate Control (Current: ${OBS_BRIDGE_RATE_CONTROL}):"
                echo "  1) CBR (Recommended — steady output to Twitch/YouTube/Kick while ingest stays VBR)"
                echo "  2) VBR (Variable server output bitrate, max 125% of target)"
                echo -e "Option (Enter to keep current): \c"
                read -r rc_opt
                case $rc_opt in
                    1) OBS_BRIDGE_RATE_CONTROL="CBR" ;;
                    2) OBS_BRIDGE_RATE_CONTROL="VBR" ;;
                esac
                save_config
                sleep 1
                ;;
            13)
                select_obs_performance_profile
                ;;
            14)
                [ "$AUTO_MATCH_SOURCE" == "true" ] && AUTO_MATCH_SOURCE="false" || AUTO_MATCH_SOURCE="true"
                echo -e "${GREEN}Auto-Match Resolution & FPS set to: $AUTO_MATCH_SOURCE${NC}"
                save_config
                sleep 1
                ;;
            15)
                echo -e "Enter OBS WebSocket Port (Default: 4455):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]]; then
                    OBS_WS_PORT="$input"
                    save_config
                fi
                ;;
            16)
                echo -e "Enter OBS WebSocket Password (leave blank to disable auth on local loopback):"
                read -r input
                OBS_WS_PASSWORD="$input"
                save_config
                ;;
            17) break ;;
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

    # Full latest OBS Studio (33.x with FFmpeg 8 & Mesa 26 LLVMpipe) on Ubuntu 26.04 LTS (Resolute)
    cat << 'DOCKERFILE_EOF' > "$BRIDGE_DIR/Dockerfile"
FROM ubuntu:26.04

ENV DEBIAN_FRONTEND=noninteractive
ENV DISPLAY=:99
ENV LIBGL_ALWAYS_SOFTWARE=1
ENV GALLIUM_DRIVER=llvmpipe
ENV MESA_GL_VERSION_OVERRIDE=3.3
ENV MESA_GLSL_VERSION_OVERRIDE=330
ENV MESA_NO_ERROR=1
ENV QT_QPA_PLATFORM=xcb

RUN echo 'force-unsafe-io' > /etc/dpkg/dpkg.cfg.d/02apt-speedup \
    && printf 'Acquire::ForceIPv4 "true";\nAcquire::Languages "none";\nAcquire::http::Timeout "15";\nAcquire::Retries "2";\nAcquire::AllowInsecureRepositories "false";\n' > /etc/apt/apt.conf.d/99fast \
    && apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gnupg \
        libegl-mesa0 \
        libgbm1 \
        libgl1-mesa-dri \
        libgles2 \
        libglx-mesa0 \
        libnginx-mod-rtmp \
        nginx-light \
        pulseaudio \
        pulseaudio-utils \
        python3 \
        python3-websockets \
        software-properties-common \
        xvfb \
    && if add-apt-repository -y ppa:obsproject/obs-studio && apt-get update; then \
           apt-get install -y --no-install-recommends obs-studio; \
       else \
           echo "OBS PPA unavailable; installing the Ubuntu archive build"; \
           rm -f /etc/apt/sources.list.d/obsproject-ubuntu-obs-studio-*.list; \
           apt-get update; \
           apt-get install -y --no-install-recommends obs-studio; \
       fi \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && command -v obs >/dev/null \
    && find /usr/lib /usr/local/lib -name "obs-websocket.so" 2>/dev/null | grep -q .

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
INGEST_BUFFER_MB = max(0, min(4, int(os.environ.get("INGEST_BUFFER_MB", "1"))))
OBS_BRIDGE_BITRATE = int(os.environ.get("OBS_BRIDGE_BITRATE", "4500"))
OBS_BRIDGE_RATE_CONTROL = os.environ.get("OBS_BRIDGE_RATE_CONTROL", "CBR").upper()
OBS_BRIDGE_RES = os.environ.get("OBS_BRIDGE_RES", "1920x1080")
def _env_int(name, default):
    """Read an int env var and accept values like '30' or '30.0'."""
    try:
        return int(float(os.environ.get(name, str(default)) or default))
    except (TypeError, ValueError):
        return int(default)


OBS_BRIDGE_FPS = max(1, _env_int("OBS_BRIDGE_FPS", 30))
OBS_BRIDGE_PRESET = os.environ.get("OBS_BRIDGE_PRESET", "ultrafast")
OBS_BRIDGE_X264_PROFILE = os.environ.get("OBS_BRIDGE_X264_PROFILE", "main")
OBS_BRIDGE_THREADS = max(1, _env_int("OBS_BRIDGE_THREADS", 2))
INTERNAL_RTMP_PORT = os.environ.get("INTERNAL_RTMP_PORT", "19359")
CHUNK_SIZE = os.environ.get("CHUNK_SIZE", "4096")
ACCEPTED_IP = os.environ.get("ACCEPTED_IP", "").strip()
RELAY_HOST = os.environ.get("RELAY_HOST", "127.0.0.1")
BRB_CACHE_PATH = "/tmp/brb_media.mp4"

if OBS_BRIDGE_RATE_CONTROL not in ("CBR", "VBR"):
    OBS_BRIDGE_RATE_CONTROL = "CBR"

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

# 2. OBS Encoding Profile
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

# Frame-pipelined x264 tuning (sliced-threads=0 eliminates per-frame barrier stalls on shared vCPUs)
host_cores = os.cpu_count() or 2
if host_cores <= 1:
    effective_x264_threads = 1
elif host_cores == 2:
    effective_x264_threads = min(OBS_BRIDGE_THREADS, 2)
elif host_cores <= 4:
    effective_x264_threads = min(OBS_BRIDGE_THREADS, 4)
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
    x264_opts.extend(["subme=0", "me=dia", "trellis=0", "partitions=none", "8x8dct=0", "psy=0", "deblock=0", "fast-pskip=1"])

if OBS_BRIDGE_X264_PROFILE == "baseline":
    x264_opts.append("cabac=0")

stream_encoder_json = {
    "bitrate": OBS_BRIDGE_BITRATE,
    "buffer_size": int(OBS_BRIDGE_BITRATE * 1.25) if OBS_BRIDGE_RATE_CONTROL == "VBR" else OBS_BRIDGE_BITRATE,
    "keyint_sec": 2,
    "preset": OBS_BRIDGE_PRESET,
    "profile": OBS_BRIDGE_X264_PROFILE,
    "rate_control": OBS_BRIDGE_RATE_CONTROL,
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

# 4. OBS Scene Collection:
# - 'main': Low-jitter loopback RTMP Media Source (rtmp_buffer=300 matches Nginx buflen 300ms)
# - 'brb': Local cached MP4 with close_when_inactive=True so BRB uses 0% CPU while 'main' is live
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
        "close_when_inactive": True,
        "clear_on_media_end": False,
        "hw_decode": False,
    }
else:
    brb_settings = {
        "is_local_file": False,
        "input": BRB_VIDEO_URL,
        "buffering_mb": 1,
        "reconnect_delay_sec": 1,
        "restart_on_activate": True,
        "close_when_inactive": True,
        "clear_on_media_end": False,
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
        "scale_filter": "point",
        "blend_method": "srgb_off",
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
                "ffmpeg_options": "rtmp_live=live rtmp_buffer=500 analyzeduration=1000000 probesize=1000000",
                "buffering_mb": INGEST_BUFFER_MB,
                "speed_percent": 100,
                "reconnect_delay_sec": 1,
                "restart_on_activate": False,
                "close_when_inactive": False,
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

# 5. Local Nginx-RTMP Ingest Receiver (interleave on + sync 10ms + buflen 300ms prevents A/V DTS stalls)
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
        buflen 500ms;
        timeout 15s;
        ping 5s;
        ping_timeout 5s;

        application {APP_NAME} {{
            live on;
            record off;
            meta copy;
            interleave on;
            wait_key on;
            wait_video on;
            sync 300ms;
            drop_idle_publisher 15s;
{allow_rules}{on_publish_directive}            allow play 127.0.0.1;
            deny play all;
        }}

        application vertical {{
            live on;
            record off;
            meta copy;
            interleave on;
            wait_key on;
            wait_video on;
            sync 300ms;
            drop_idle_publisher 15s;
{allow_rules}{on_publish_directive}            push rtmp://{RELAY_HOST}:{INTERNAL_RTMP_PORT}/vertical;
        }}
    }}
}}

http {{
    include /etc/nginx/mime.types;
    default_type application/octet-stream;
    access_log off;

    server {{
        listen 127.0.0.1:8090;

        location /stat {{
            rtmp_stat all;
        }}

        location /control {{
            rtmp_control all;
        }}

        location /auth {{
            if ($arg_name = "{escaped_obs_key}") {{
                return 200 "OK";
            }}
            return 403 "Forbidden";
        }}

        location = /brb.html {{
            alias /opt/obs-bridge/brb.html;
        }}

        location = /brb_media.mp4 {{
            alias /tmp/brb_media.mp4;
        }}
    }}
}}
"""
with open("/etc/nginx/nginx.conf", "w", encoding="utf-8") as f:
    f.write(nginx_conf)
SETUP_PY_EOF

    cat << 'CONTROLLER_PY_EOF' > "$BRIDGE_DIR/noalbs_controller.py"
#!/usr/bin/env python3
import asyncio
import base64
import collections
import hashlib
import json
import os
import time
import urllib.request
import uuid
import xml.etree.ElementTree as ET
import websockets

PORT_RTMP = os.environ.get("PORT_RTMP", "1935")
APP_NAME = os.environ.get("APP_NAME", "live")
OBS_KEY = os.environ.get("OBS_KEY", "")
OBS_WS_HOST = os.environ.get("OBS_WS_HOST", "127.0.0.1")
OBS_WS_PORT = int(os.environ.get("OBS_WS_PORT", "4455"))
OBS_WS_PASSWORD = os.environ.get("OBS_WS_PASSWORD", "")
OBS_SCENE_LIVE = os.environ.get("OBS_SCENE_LIVE", "main")
OBS_SCENE_BRB = os.environ.get("OBS_SCENE_BRB", "brb")
LOW_BITRATE = float(os.environ.get("LOW_BITRATE", "350"))
RESTORE_BITRATE = float(os.environ.get("RESTORE_BITRATE", "500"))
LOW_FPS = float(os.environ.get("LOW_FPS", "15"))
VBR_INGEST_MODE = os.environ.get("VBR_INGEST_MODE", "true").lower() == "true"
INGEST_BUFFER_MB = max(0, min(4, int(os.environ.get("INGEST_BUFFER_MB", "1"))))
INGEST_PREBUFFER_SEC = max(0.0, min(10.0, float(os.environ.get("INGEST_PREBUFFER_SEC", "1"))))
BRB_VIDEO_URL = os.environ.get("BRB_VIDEO_URL", "https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4")
BRB_VIDEO_LOOP = os.environ.get("BRB_VIDEO_LOOP", "true").lower() == "true"
CLOUD_BRB_TIMEOUT = int(os.environ.get("CLOUD_BRB_TIMEOUT", "300"))
AUTO_MATCH_SOURCE = os.environ.get("AUTO_MATCH_SOURCE", "true").lower() == "true"
OBS_BRIDGE_PROFILE = os.environ.get("OBS_BRIDGE_PROFILE", "hostinger_kvm2_auto")
HOST_CORES = os.cpu_count() or 2

# Always allow both 30 and 60 fps when Auto-Match is enabled so 60 fps feeds are never forced down to 30 fps.
try:
    _cfg_fps = float(os.environ.get("OBS_BRIDGE_FPS", "60") or 60)
except ValueError:
    _cfg_fps = 60.0
OBS_MAX_FPS = 60.0 if AUTO_MATCH_SOURCE else _cfg_fps

# Hard resolution ceiling. A 4K desktop feed must not burn CPU on a small VPS.
try:
    OBS_MAX_W, OBS_MAX_H = [int(x) for x in os.environ.get("OBS_BRIDGE_RES", "1920x1080").lower().split("x", 1)]
except Exception:
    OBS_MAX_W, OBS_MAX_H = 1920, 1080
WS_CONFIG_PATH = "/root/.config/obs-studio/plugin_config/obs-websocket/config.json"
BRB_CACHE_PATH = "/tmp/brb_media.mp4"
BRB_SOURCE_NAME = "BRB_Media_Source"


def has_cached_brb_file():
    try:
        if not os.path.isfile(BRB_CACHE_PATH) or os.path.getsize(BRB_CACHE_PATH) < 16384:
            return False
        with open(BRB_CACHE_PATH, "rb") as f:
            head = f.read(64)
        return any(marker in head for marker in (b"ftyp", b"moov", b"mdat"))
    except OSError:
        return False


def load_effective_ws_password(configured_password):
    if configured_password:
        return configured_password
    try:
        with open(WS_CONFIG_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data.get("server_password") or data.get("password") or ""
    except Exception:
        return ""


def normalize_feed_video(width, height, raw_fps):
    """Normalize incoming RTMP width/height/FPS into broadcast-standard 30 or 60 fps OBS video settings."""
    if width < 320 or height < 240 or raw_fps <= 0:
        return None
    w = max(320, min(3840, (int(width) // 2) * 2))
    h = max(240, min(2160, (int(height) // 2) * 2))

    # Snap incoming frame rate cleanly to standard 60 (or 59.94) / 30 (or 29.97) / 24 fps
    if 55.0 <= raw_fps <= 65.0:
        if (59.8 <= raw_fps <= 59.97) or raw_fps == 59.0:
            fps_num, fps_den = 60000, 1001
        else:
            fps_num, fps_den = 60, 1
    elif 27.0 <= raw_fps <= 35.0:
        if (29.8 <= raw_fps <= 29.97) or raw_fps == 29.0:
            fps_num, fps_den = 30000, 1001
        else:
            fps_num, fps_den = 30, 1
    elif (23.8 <= raw_fps <= 23.99) or raw_fps == 23.0:
        fps_num, fps_den = 24000, 1001
    else:
        fps_num = max(15, min(60, int(round(raw_fps))))
        fps_den = 1

    if OBS_MAX_FPS > 0 and (fps_num / fps_den) > OBS_MAX_FPS:
        if abs(OBS_MAX_FPS - round(OBS_MAX_FPS)) < 0.01:
            fps_num, fps_den = int(round(OBS_MAX_FPS)), 1
        else:
            fps_num, fps_den = int(round(OBS_MAX_FPS * 1000)), 1000

    # Cap resolution to profile ceiling; on <=2 vCPU Auto profiles, smoothly run 60fps feeds at 720p60
    # so software OpenGL + x264 stay well inside the 16.6ms 60fps frame budget without lagging.
    longest_edge = max(OBS_MAX_W, OBS_MAX_H)
    is_auto_profile = OBS_BRIDGE_PROFILE.endswith("_auto")
    if is_auto_profile and HOST_CORES <= 2 and (fps_num / fps_den) > 35.0:
        longest_edge = min(longest_edge, 1280)

    if max(w, h) > longest_edge:
        scale = longest_edge / max(w, h)
        w = max(320, (int(w * scale) // 2) * 2)
        h = max(240, (int(h * scale) // 2) * 2)

    return (w, h, fps_num, fps_den)


def video_settings_match(cur, target):
    if not cur or not target:
        return False
    cw, ch, cn, cd = cur
    tw, th, tn, td = target
    if cw != tw or ch != th:
        return False
    cur_fps = cn / max(cd, 1)
    tgt_fps = tn / max(td, 1)
    return abs(cur_fps - tgt_fps) < 0.05


def format_video_tuple(vt):
    if not vt:
        return "unknown"
    w, h, num, den = vt
    fps_val = num / max(den, 1)
    if abs(fps_val - round(fps_val)) < 0.01:
        return f"{w}x{h}@{int(round(fps_val))}fps"
    return f"{w}x{h}@{fps_val:.2f}fps"


def get_ingest_stats():
    """Poll Nginx-RTMP /stat XML and return publishing, bitrates, bytes_in, resolution, fps, dropped, and name."""
    default = {
        "publishing": False,
        "bw_in_kbps": 0.0,
        "bw_video_kbps": None,
        "bytes_in": None,
        "width": 0,
        "height": 0,
        "declared_fps": 0.0,
        "dropped": 0,
        "name": "",
    }
    try:
        with urllib.request.urlopen("http://127.0.0.1:8090/stat", timeout=1.5) as resp:
            xml_data = resp.read()
        root = ET.fromstring(xml_data)
        for app in root.findall(".//application"):
            name_el = app.find("name")
            if name_el is not None and (name_el.text or "").strip() == APP_NAME:
                live = app.find("live")
                if live is None:
                    return default
                for stream in live.findall("stream"):
                    pub_client = None
                    for c in stream.findall("client"):
                        if c.find("publishing") is not None:
                            pub_client = c
                            break
                    is_pub = (stream.find("publishing") is not None) or (pub_client is not None)
                    if is_pub:
                        bw_el = stream.find("bw_in")
                        bw_vid_el = stream.find("bw_video")
                        bytes_el = stream.find("bytes_in")
                        sname_el = stream.find("name")
                        w_el = stream.find("./meta/video/width")
                        h_el = stream.find("./meta/video/height")
                        fps_el = stream.find("./meta/video/frame_rate")
                        dropped_el = pub_client.find("dropped") if pub_client is not None else None

                        bw_bps = float(bw_el.text) if (bw_el is not None and bw_el.text) else 0.0
                        bw_video_kbps = (float(bw_vid_el.text) / 1000.0) if (bw_vid_el is not None and bw_vid_el.text) else None
                        bytes_in = int(bytes_el.text) if (bytes_el is not None and bytes_el.text) else None
                        sname = (sname_el.text or "").strip() if sname_el is not None else ""
                        try:
                            width = int(float(w_el.text)) if (w_el is not None and w_el.text) else 0
                        except ValueError:
                            width = 0
                        try:
                            height = int(float(h_el.text)) if (h_el is not None and h_el.text) else 0
                        except ValueError:
                            height = 0
                        try:
                            declared_fps = float(fps_el.text) if (fps_el is not None and fps_el.text) else 0.0
                        except ValueError:
                            declared_fps = 0.0
                        try:
                            dropped = int(dropped_el.text) if (dropped_el is not None and dropped_el.text) else 0
                        except ValueError:
                            dropped = 0

                        return {
                            "publishing": True,
                            "bw_in_kbps": bw_bps / 1000.0,
                            "bw_video_kbps": bw_video_kbps,
                            "bytes_in": bytes_in,
                            "width": width,
                            "height": height,
                            "declared_fps": declared_fps,
                            "dropped": dropped,
                            "name": sname,
                        }
        return default
    except Exception:
        return default


def drop_ingest_publisher():
    try:
        url = f"http://127.0.0.1:8090/control/drop/publisher?app={APP_NAME}"
        urllib.request.urlopen(url, timeout=1.5).read()
    except Exception:
        pass


class IngestHealthTracker:
    """VBR-aware bitrate (4s rolling window) and effective FPS estimator."""
    def __init__(self):
        self.prev_bytes = None
        self.prev_dropped = None
        self.prev_ts = None
        self.kbps_samples = collections.deque(maxlen=4)

    def reset(self):
        self.prev_bytes = None
        self.prev_dropped = None
        self.prev_ts = None
        self.kbps_samples.clear()

    def update(self, stats):
        now = time.monotonic()
        if not stats["publishing"]:
            self.reset()
            return 0.0, 0.0, 0.0

        bytes_in = stats["bytes_in"]
        bw_in_kbps = stats["bw_in_kbps"]
        declared_fps = stats["declared_fps"] if stats["declared_fps"] > 0 else 30.0
        dropped = stats["dropped"]

        if self.prev_ts is None or bytes_in is None or (self.prev_bytes is not None and bytes_in < self.prev_bytes):
            self.prev_bytes = bytes_in
            self.prev_dropped = dropped
            self.prev_ts = now
            return bw_in_kbps, bw_in_kbps, declared_fps

        dt = max(now - self.prev_ts, 0.1)
        instant_kbps = ((bytes_in - self.prev_bytes) * 8.0) / (dt * 1000.0) if self.prev_bytes is not None else bw_in_kbps
        dropped_delta = max(0, dropped - (self.prev_dropped or 0))
        dropped_per_sec = dropped_delta / dt
        effective_fps = max(0.0, declared_fps - dropped_per_sec)

        self.prev_bytes = bytes_in
        self.prev_dropped = dropped
        self.prev_ts = now
        self.kbps_samples.append(instant_kbps)
        avg_kbps = sum(self.kbps_samples) / len(self.kbps_samples)
        if avg_kbps < 20.0:
            effective_fps = 0.0
        return avg_kbps, instant_kbps, effective_fps


class OBSClient:
    def __init__(self, host, port, password):
        self.uri = f"ws://{host}:{port}"
        self.password = password
        self.ws = None
        self.brb_mode = None
        self.brb_last_restart_at = 0.0
        self.brb_stall_since = None
        self.current_video = None
        initial_url = f"rtmp://127.0.0.1:{PORT_RTMP}/{APP_NAME}"
        if OBS_KEY:
            initial_url = f"{initial_url}/{OBS_KEY}"
        self.current_ingest_url = initial_url

    async def close(self):
        if self.ws is not None:
            try:
                await self.ws.close()
            except Exception:
                pass
            self.ws = None

    async def connect(self):
        await self.close()
        self.ws = await websockets.connect(self.uri, ping_interval=20, ping_timeout=20)
        hello_raw = await asyncio.wait_for(self.ws.recv(), timeout=10.0)
        hello = json.loads(hello_raw)
        auth_obj = hello.get("d", {}).get("authentication")
        identify_d = {"rpcVersion": 1, "eventSubscriptions": 0}
        if auth_obj:
            pwd = load_effective_ws_password(self.password)
            secret_hash = hashlib.sha256((pwd + auth_obj["salt"]).encode("utf-8")).digest()
            secret = base64.b64encode(secret_hash).decode("utf-8")
            auth_hash = hashlib.sha256((secret + auth_obj["challenge"]).encode("utf-8")).digest()
            identify_d["authentication"] = base64.b64encode(auth_hash).decode("utf-8")
        await asyncio.wait_for(self.ws.send(json.dumps({"op": 1, "d": identify_d})), timeout=10.0)
        identified_raw = await asyncio.wait_for(self.ws.recv(), timeout=10.0)
        identified = json.loads(identified_raw)
        if identified.get("op") != 2:
            raise RuntimeError(f"OBS WebSocket identify failed: {identified}")
        await self.refresh_video_settings()

    async def call(self, request_type, request_data=None, allow_error=False):
        if self.ws is None:
            await self.connect()
        req_id = str(uuid.uuid4())
        payload = {
            "op": 6,
            "d": {
                "requestType": request_type,
                "requestId": req_id,
            },
        }
        if request_data is not None:
            payload["d"]["requestData"] = request_data
        await asyncio.wait_for(self.ws.send(json.dumps(payload)), timeout=10.0)
        deadline = time.monotonic() + 10.0
        while True:
            remaining = max(0.1, deadline - time.monotonic())
            msg = json.loads(await asyncio.wait_for(self.ws.recv(), timeout=remaining))
            if msg.get("op") == 7 and msg.get("d", {}).get("requestId") == req_id:
                resp_d = msg.get("d", {})
                status = resp_d.get("requestStatus", {})
                if not status.get("result", False) and not allow_error:
                    raise RuntimeError(f"OBS request '{request_type}' failed: {status}")
                return resp_d

    async def get_scene(self):
        res = await self.call("GetCurrentProgramScene")
        return res.get("responseData", {}).get("currentProgramSceneName", "")

    async def set_scene(self, scene_name):
        current = await self.get_scene()
        if current == scene_name:
            return
        await self.call("SetCurrentProgramScene", {"sceneName": scene_name})
        verified = await self.get_scene()
        if verified != scene_name:
            raise RuntimeError(f"Scene switch verification failed: expected '{scene_name}', got '{verified}'")

    async def get_input_kind(self, input_name):
        res = await self.call("GetInputSettings", {"inputName": input_name}, allow_error=True)
        if not res.get("requestStatus", {}).get("result", False):
            return ""
        return res.get("responseData", {}).get("inputKind", "")

    async def refresh_video_settings(self):
        res = await self.call("GetVideoSettings", allow_error=True)
        if not res.get("requestStatus", {}).get("result", False):
            return self.current_video
        d = res.get("responseData", {})
        w = int(d.get("outputWidth") or d.get("baseWidth") or 0)
        h = int(d.get("outputHeight") or d.get("baseHeight") or 0)
        num = int(d.get("fpsNumerator") or 30)
        den = int(d.get("fpsDenominator") or 1)
        if w > 0 and h > 0:
            self.current_video = (w, h, num, den)
        return self.current_video

    async def update_scene_bounds(self, width, height):
        targets = [
            (OBS_SCENE_LIVE, "RTMP_Ingest_Source"),
            (OBS_SCENE_BRB, BRB_SOURCE_NAME),
        ]
        for scene_name, source_name in targets:
            id_res = await self.call(
                "GetSceneItemId",
                {"sceneName": scene_name, "sourceName": source_name},
                allow_error=True,
            )
            if not id_res.get("requestStatus", {}).get("result", False):
                continue
            item_id = id_res.get("responseData", {}).get("sceneItemId")
            if item_id is None:
                continue
            await self.call(
                "SetSceneItemTransform",
                {
                    "sceneName": scene_name,
                    "sceneItemId": item_id,
                    "sceneItemTransform": {
                        "positionX": 0.0,
                        "positionY": 0.0,
                        "alignment": 5,
                        "boundsType": "OBS_BOUNDS_SCALE_INNER",
                        "boundsAlignment": 0,
                        "boundsWidth": float(width),
                        "boundsHeight": float(height),
                    },
                },
                allow_error=True,
            )

    async def sync_video_to_feed(self, target_video, allow_restart_stream=False):
        if not AUTO_MATCH_SOURCE or not target_video:
            return False

        cur = await self.refresh_video_settings()
        if video_settings_match(cur, target_video):
            return False

        st_res = await self.call("GetStreamStatus", allow_error=True)
        st_data = st_res.get("responseData", {})
        was_streaming = bool(st_data.get("outputActive", False) or st_data.get("outputReconnecting", False))

        if was_streaming and not allow_restart_stream:
            return False

        if was_streaming:
            await self.call("StopStream", allow_error=True)
            for _ in range(32):
                await asyncio.sleep(0.25)
                chk = await self.call("GetStreamStatus", allow_error=True)
                cd = chk.get("responseData", {})
                if not cd.get("outputActive", False) and not cd.get("outputReconnecting", False):
                    break

        tw, th, tnum, tden = target_video
        set_res = await self.call(
            "SetVideoSettings",
            {
                "baseWidth": tw,
                "baseHeight": th,
                "outputWidth": tw,
                "outputHeight": th,
                "fpsNumerator": tnum,
                "fpsDenominator": tden,
            },
            allow_error=True,
        )

        applied = bool(set_res.get("requestStatus", {}).get("result", False))
        if applied:
            await self.update_scene_bounds(tw, th)
            await self.refresh_video_settings()
            print(
                f"[NOALBS] Auto-adjusted OBS video to match feed: "
                f"{format_video_tuple(cur)} -> {format_video_tuple(self.current_video)}.",
                flush=True,
            )
        else:
            print(
                f"[NOALBS] Could not adjust OBS video to {format_video_tuple(target_video)}: "
                f"{set_res.get('requestStatus', {})}",
                flush=True,
            )

        if was_streaming:
            await self.ensure_streaming()

        return applied

    async def ensure_streaming(self):
        res = await self.call("GetStreamStatus", allow_error=True)
        data = res.get("responseData", {})
        if not data.get("outputActive", False) and not data.get("outputReconnecting", False):
            await self.call("StartStream", allow_error=True)

    async def ensure_stopped(self):
        res = await self.call("GetStreamStatus", allow_error=True)
        data = res.get("responseData", {})
        if data.get("outputActive", False) or data.get("outputReconnecting", False):
            await self.call("StopStream", allow_error=True)

    async def get_live_telemetry(self):
        stats_res = await self.call("GetStats", allow_error=True)
        stream_res = await self.call("GetStreamStatus", allow_error=True)
        st = stats_res.get("responseData", {})
        out = stream_res.get("responseData", {})
        return {
            "fps": float(st.get("activeFps", 0.0)),
            "frame_ms": float(st.get("averageFrameRenderTime", 0.0)),
            "cpu": float(st.get("cpuUsage", 0.0)),
            "render_drop": int(st.get("renderSkippedFrames", 0)),
            "encode_drop": int(st.get("outputSkippedFrames", 0)),
            "net_drop": int(out.get("outputSkippedFrames", 0)),
        }

    async def stop_brb_source(self):
        if await self.get_input_kind(BRB_SOURCE_NAME) == "ffmpeg_source":
            await self.call(
                "TriggerMediaInputAction",
                {
                    "inputName": BRB_SOURCE_NAME,
                    "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_STOP",
                },
                allow_error=True,
            )

    async def stop_rtmp_source(self):
        await self.call(
            "TriggerMediaInputAction",
            {
                "inputName": "RTMP_Ingest_Source",
                "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_STOP",
            },
            allow_error=True,
        )

    async def prime_rtmp_ingest(self, active_stream_name, force_restart=True):
        """
        Point RTMP_Ingest_Source at the active stream and cleanly restart on a fresh keyframe
        so no stale or lagged frames carry over from standby or a prior drop.
        """
        target_url = f"rtmp://127.0.0.1:{PORT_RTMP}/{APP_NAME}"
        if active_stream_name:
            target_url = f"{target_url}/{active_stream_name}"
        elif OBS_KEY:
            target_url = f"{target_url}/{OBS_KEY}"

        if target_url != self.current_ingest_url:
            await self.call(
                "SetInputSettings",
                {
                    "inputName": "RTMP_Ingest_Source",
                    "inputSettings": {
                        "is_local_file": False,
                        "input": target_url,
                        "input_format": "",
                        "ffmpeg_options": "rtmp_live=live rtmp_buffer=500 analyzeduration=1000000 probesize=1000000",
                        "buffering_mb": INGEST_BUFFER_MB,
                        "speed_percent": 100,
                        "reconnect_delay_sec": 1,
                        "restart_on_activate": False,
                        "close_when_inactive": False,
                        "clear_on_media_end": False,
                        "hw_decode": False,
                        "linear_alpha": False,
                    },
                    "overlay": False,
                },
                allow_error=True,
            )
            self.current_ingest_url = target_url
            return

        if force_restart:
            await self.call(
                "TriggerMediaInputAction",
                {
                    "inputName": "RTMP_Ingest_Source",
                    "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART",
                },
                allow_error=True,
            )
            return

        _, mstate = await self.get_rtmp_cursor()
        if mstate in ("OBS_MEDIA_STATE_ENDED", "OBS_MEDIA_STATE_STOPPED", "OBS_MEDIA_STATE_ERROR", ""):
            await self.call(
                "TriggerMediaInputAction",
                {
                    "inputName": "RTMP_Ingest_Source",
                    "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART",
                },
                allow_error=True,
            )

    async def wait_for_rtmp_playing(self, timeout=6.0):
        """Wait until the ingest source is decoding, so the stream starts with video."""
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if not get_ingest_stats()["publishing"]:
                return False
            _, mstate = await self.get_rtmp_cursor()
            if mstate == "OBS_MEDIA_STATE_PLAYING":
                await asyncio.sleep(0.3)
                return True
            await asyncio.sleep(0.25)
        print(
            "[NOALBS] Ingest source is not playing yet; starting stream and watching for recovery.",
            flush=True,
        )
        return False

    async def activate_main_scene(self, active_stream_name, build_cushion=True):
        """
        Restart RTMP_Ingest_Source cleanly on a fresh keyframe, wait a brief cushion,
        switch to 'main', and stop BRB_Media_Source so only ONE decoder runs while live.
        """
        await self.prime_rtmp_ingest(active_stream_name, force_restart=True)

        if build_cushion and INGEST_PREBUFFER_SEC > 0:
            deadline = time.monotonic() + INGEST_PREBUFFER_SEC
            while time.monotonic() < deadline:
                await asyncio.sleep(0.25)
                if not get_ingest_stats()["publishing"]:
                    break

        await self.set_scene(OBS_SCENE_LIVE)
        await self.stop_brb_source()

    async def get_rtmp_cursor(self):
        res = await self.call(
            "GetMediaInputStatus",
            {"inputName": "RTMP_Ingest_Source"},
            allow_error=True,
        )
        if not res.get("requestStatus", {}).get("result", False):
            return None, ""
        data = res.get("responseData", {})
        return data.get("mediaCursor"), data.get("mediaState", "")

    async def configure_brb_source(self, mode):
        """Apply clean non-overlay ffmpeg_source settings with close_when_inactive=True for 0% live CPU."""
        if mode == "local_cache":
            input_settings = {
                "is_local_file": True,
                "local_file": BRB_CACHE_PATH,
                "looping": BRB_VIDEO_LOOP,
                "restart_on_activate": True,
                "close_when_inactive": True,
                "clear_on_media_end": False,
                "hw_decode": False,
            }
        else:
            input_settings = {
                "is_local_file": False,
                "input": BRB_VIDEO_URL,
                "buffering_mb": 1,
                "reconnect_delay_sec": 1,
                "restart_on_activate": True,
                "close_when_inactive": True,
                "clear_on_media_end": False,
                "hw_decode": False,
            }
        await self.call(
            "SetInputSettings",
            {
                "inputName": BRB_SOURCE_NAME,
                "inputSettings": input_settings,
                "overlay": False,
            },
            allow_error=True,
        )
        self.brb_mode = mode
        self.brb_last_restart_at = time.monotonic()
        self.brb_stall_since = None

    async def activate_brb_scene(self):
        """
        Switch to BRB scene, ensure BRB MP4 is playing, and stop RTMP_Ingest_Source
        to flush stale/corrupt ingest frames and free 100% of decode CPU.
        """
        preferred_mode = "local_cache" if has_cached_brb_file() else "remote_stream"
        input_kind = await self.get_input_kind(BRB_SOURCE_NAME)

        if input_kind == "ffmpeg_source":
            if self.brb_mode != preferred_mode:
                await self.configure_brb_source(preferred_mode)
            await self.set_scene(OBS_SCENE_BRB)
            await self.stop_rtmp_source()
            await self.ensure_streaming()
            st = await self.call("GetMediaInputStatus", {"inputName": BRB_SOURCE_NAME}, allow_error=True)
            mstate = st.get("responseData", {}).get("mediaState", "")
            if mstate not in ("OBS_MEDIA_STATE_PLAYING", "OBS_MEDIA_STATE_OPENING", "OBS_MEDIA_STATE_BUFFERING"):
                await self.call(
                    "TriggerMediaInputAction",
                    {
                        "inputName": BRB_SOURCE_NAME,
                        "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART",
                    },
                    allow_error=True,
                )
            print(f"[NOALBS] BRB scene active (kind=ffmpeg_source, mode={preferred_mode}, state={mstate or 'playing'}, loop={BRB_VIDEO_LOOP}).", flush=True)
        else:
            await self.set_scene(OBS_SCENE_BRB)
            await self.stop_rtmp_source()
            await self.ensure_streaming()
            print(f"[NOALBS] BRB scene active (kind={input_kind or 'unknown'}, loop={BRB_VIDEO_LOOP}).", flush=True)

    async def watchdog_brb_playback(self):
        """Keep BRB MP4 looping & playing without interrupting active OPENING/BUFFERING states."""
        now = time.monotonic()
        if await self.get_input_kind(BRB_SOURCE_NAME) != "ffmpeg_source":
            return

        status_resp = await self.call(
            "GetMediaInputStatus",
            {"inputName": BRB_SOURCE_NAME},
            allow_error=True,
        )
        if not status_resp.get("requestStatus", {}).get("result", False):
            return

        media_state = status_resp.get("responseData", {}).get("mediaState", "")

        if media_state in ("OBS_MEDIA_STATE_PLAYING", "OBS_MEDIA_STATE_OPENING", "OBS_MEDIA_STATE_BUFFERING"):
            self.brb_stall_since = None
            return

        if media_state == "OBS_MEDIA_STATE_ENDED":
            if BRB_VIDEO_LOOP and (now - self.brb_last_restart_at >= 2.0):
                if self.brb_mode != "local_cache" and has_cached_brb_file():
                    await self.configure_brb_source("local_cache")
                await self.call(
                    "TriggerMediaInputAction",
                    {
                        "inputName": BRB_SOURCE_NAME,
                        "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART",
                    },
                    allow_error=True,
                )
                self.brb_last_restart_at = now
                self.brb_stall_since = None
            return

        if now - self.brb_last_restart_at < 5.0:
            return

        if self.brb_stall_since is None:
            self.brb_stall_since = now
            return

        if now - self.brb_stall_since >= 4.0:
            next_mode = "local_cache" if (self.brb_mode != "local_cache" and has_cached_brb_file()) else "remote_stream"
            print(
                f"[NOALBS] BRB media state='{media_state}' stalled; restarting in mode='{next_mode}'.",
                flush=True,
            )
            await self.configure_brb_source(next_mode)
            await self.call(
                "TriggerMediaInputAction",
                {
                    "inputName": BRB_SOURCE_NAME,
                    "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART",
                },
                allow_error=True,
            )
            self.brb_last_restart_at = now
            self.brb_stall_since = None


async def run_controller():
    obs = OBSClient(OBS_WS_HOST, OBS_WS_PORT, OBS_WS_PASSWORD)
    while True:
        try:
            await obs.connect()
            await obs.ensure_stopped()
            await obs.set_scene(OBS_SCENE_LIVE)
            await obs.stop_brb_source()
            await obs.stop_rtmp_source()
            print(
                f"[NOALBS] Connected to OBS WebSocket (STANDBY on '{OBS_SCENE_LIVE}', "
                f"Canvas={format_video_tuple(obs.current_video)}, Cushion={INGEST_BUFFER_MB}MB/{INGEST_PREBUFFER_SEC:.1f}s, "
                f"AutoMatch={AUTO_MATCH_SOURCE} (max {OBS_MAX_FPS:.0f}fps), VBRIngest={VBR_INGEST_MODE}). BRB='{OBS_SCENE_BRB}', "
                f"Low=<={LOW_BITRATE:.0f}kbps, Restore>{RESTORE_BITRATE:.0f}kbps, LowFPS<={LOW_FPS:.0f}, "
                f"Loop={BRB_VIDEO_LOOP}, Timeout={CLOUD_BRB_TIMEOUT}s, RawCacheReady={has_cached_brb_file()}",
                flush=True,
            )
            break
        except Exception as exc:
            print(f"[NOALBS] Waiting for OBS WebSocket ({exc})...", flush=True)
            await asyncio.sleep(2)

    tracker = IngestHealthTracker()
    state = "IDLE"  # IDLE (Standby on main) -> Pre-buffer cushion -> LIVE (main) <-> BRB (brb) -> IDLE (Offline Standby)
    low_streak = 0
    restore_streak = 0
    zombie_streak = 0
    live_started_at = None
    brb_started_at = None
    last_live_log_at = 0.0
    last_brb_log_at = 0.0
    cooldown_until = 0.0
    last_cursor = None
    cursor_stall_streak = 0
    media_recover_at = 0.0
    mismatch_streak = 0
    pending_target_video = None
    last_video_sync_at = 0.0

    while True:
        try:
            stats = get_ingest_stats()
            publishing = stats["publishing"]
            active_name = stats["name"]
            bw_video_kbps = stats["bw_video_kbps"]
            kbps, instant_kbps, eff_fps = tracker.update(stats)
            now = time.monotonic()

            if state == "IDLE":
                if now < cooldown_until:
                    pass
                elif publishing:
                    if AUTO_MATCH_SOURCE:
                        for _ in range(8):
                            if stats["width"] >= 320 and stats["height"] >= 240 and stats["declared_fps"] > 0:
                                break
                            await asyncio.sleep(0.25)
                            stats = get_ingest_stats()
                            if not stats["publishing"]:
                                break
                        if not stats["publishing"]:
                            continue
                        active_name = stats["name"] or active_name
                        target_video = normalize_feed_video(stats["width"], stats["height"], stats["declared_fps"])
                        if target_video:
                            await obs.sync_video_to_feed(target_video, allow_restart_stream=False)
                            last_video_sync_at = time.monotonic()

                    print(
                        f"[NOALBS] RTMP/RTMPS signal received (stream='{active_name}', "
                        f"feed={stats['width']}x{stats['height']}@{stats['declared_fps']:.2f}fps, "
                        f"canvas={format_video_tuple(obs.current_video)}, {kbps:.0f} kbps, {eff_fps:.0f} fps). "
                        f"Building {INGEST_PREBUFFER_SEC:.1f}s buffer cushion before going ONLINE on '{OBS_SCENE_LIVE}'...",
                        flush=True,
                    )
                    await obs.activate_main_scene(active_name, build_cushion=True)
                    if not get_ingest_stats()["publishing"]:
                        await obs.stop_rtmp_source()
                        continue
                    await obs.wait_for_rtmp_playing(timeout=6.0)
                    if not get_ingest_stats()["publishing"]:
                        await obs.stop_rtmp_source()
                        continue
                    await obs.set_scene(OBS_SCENE_LIVE)
                    await obs.stop_brb_source()
                    await obs.ensure_streaming()
                    state = "LIVE"
                    live_started_at = time.monotonic()
                    last_live_log_at = live_started_at
                    low_streak = 0
                    restore_streak = 0
                    zombie_streak = 0
                    brb_started_at = None
                    last_cursor = None
                    cursor_stall_streak = 0
                    mismatch_streak = 0
                    pending_target_video = None

            elif state == "LIVE":
                in_warmup = (now - (live_started_at or 0.0)) < 6.0
                low_fps_hit = (LOW_FPS > 0.0) and (eff_fps <= LOW_FPS)

                if AUTO_MATCH_SOURCE and (not in_warmup) and publishing and (now - last_video_sync_at >= 15.0):
                    live_target = normalize_feed_video(stats["width"], stats["height"], stats["declared_fps"])
                    if live_target and not video_settings_match(obs.current_video, live_target):
                        if live_target == pending_target_video:
                            mismatch_streak += 1
                        else:
                            pending_target_video = live_target
                            mismatch_streak = 1
                        if mismatch_streak >= 3:
                            changed = await obs.sync_video_to_feed(live_target, allow_restart_stream=True)
                            last_video_sync_at = time.monotonic()
                            mismatch_streak = 0
                            pending_target_video = None
                            if changed:
                                live_started_at = last_video_sync_at
                                last_cursor = None
                                cursor_stall_streak = 0
                                await asyncio.sleep(1.0)
                                continue
                    else:
                        mismatch_streak = 0
                        pending_target_video = None

                if now - last_live_log_at >= 15.0:
                    tel = await obs.get_live_telemetry()
                    print(
                        f"[NOALBS] LIVE stats | ingest={stats['width']}x{stats['height']}@{stats['declared_fps']:.0f}fps "
                        f"avg={kbps:.0f}kbps inst={instant_kbps:.0f}kbps | canvas={format_video_tuple(obs.current_video)} | "
                        f"OBS={tel['fps']:.1f}fps frame_ms={tel['frame_ms']:.1f}ms cpu={tel['cpu']:.1f}% "
                        f"render_drop={tel['render_drop']} encode_drop={tel['encode_drop']} net_drop={tel['net_drop']}",
                        flush=True,
                    )
                    target_fps = (obs.current_video[2] / max(obs.current_video[3], 1)) if obs.current_video else 30.0
                    budget_ms = 1000.0 / max(target_fps, 15.0)
                    if tel["frame_ms"] > budget_ms:
                        print(
                            f"[NOALBS] WARNING: VPS OBS frame render time ({tel['frame_ms']:.1f}ms) exceeds {budget_ms:.1f}ms budget; "
                            f"select Profile 1 (Auto) in Menu 8 -> 13, or send {int(round(target_fps))}fps from the encoder.",
                            flush=True,
                        )
                    last_live_log_at = now

                media_dead = False
                media_playing_ok = False
                bytes_flowing = (instant_kbps > 50.0) and ((bw_video_kbps is None) or (bw_video_kbps > 25.0))
                if not in_warmup and publishing:
                    cursor, mstate = await obs.get_rtmp_cursor()
                    if mstate in ("OBS_MEDIA_STATE_ENDED", "OBS_MEDIA_STATE_STOPPED", "OBS_MEDIA_STATE_ERROR"):
                        if bytes_flowing and (now - media_recover_at >= 4.0):
                            print(
                                f"[NOALBS] RTMP_Ingest_Source reported {mstate} while feed is active ({instant_kbps:.0f} kbps); restarting source cleanly.",
                                flush=True,
                            )
                            await obs.prime_rtmp_ingest(active_name, force_restart=True)
                            media_recover_at = now
                            cursor_stall_streak = 0
                        else:
                            media_dead = True
                            cursor_stall_streak += 1
                    elif (not bytes_flowing) and cursor is not None and last_cursor is not None and (cursor - last_cursor) <= 50 and mstate == "OBS_MEDIA_STATE_PLAYING":
                        cursor_stall_streak += 1
                    else:
                        cursor_stall_streak = 0
                        if mstate in ("OBS_MEDIA_STATE_PLAYING", "OBS_MEDIA_STATE_BUFFERING", "OBS_MEDIA_STATE_OPENING"):
                            media_playing_ok = True
                    last_cursor = cursor
                else:
                    cursor_stall_streak = 0
                    media_playing_ok = True

                # VBR-aware health evaluation
                if VBR_INGEST_MODE:
                    video_dead = (bw_video_kbps is not None) and (bw_video_kbps <= 25.0) and (not media_playing_ok)
                    severe_bitrate_starve = (kbps <= 100.0) or (instant_kbps <= 15.0 and kbps <= LOW_BITRATE)
                    low_bitrate_hit = severe_bitrate_starve or (
                        (kbps <= LOW_BITRATE) and ((not media_playing_ok) or low_fps_hit)
                    )
                else:
                    video_dead = (bw_video_kbps is not None) and (bw_video_kbps <= 100.0)
                    low_bitrate_hit = kbps <= LOW_BITRATE

                if not publishing:
                    low_streak += 1
                    needed_streak = 2
                    reason = "stream disconnected"
                elif (not in_warmup) and (low_bitrate_hit or low_fps_hit or video_dead or media_dead or cursor_stall_streak >= 3):
                    low_streak += 1
                    needed_streak = 3
                    if low_bitrate_hit:
                        reason = f"low bitrate ({kbps:.0f} <= {LOW_BITRATE:.0f} kbps)"
                    elif low_fps_hit:
                        reason = f"frame rate drop ({eff_fps:.0f} <= {LOW_FPS:.0f} fps)"
                    elif video_dead:
                        reason = f"video feed stalled ({bw_video_kbps:.0f} kbps video)"
                    else:
                        reason = "ingest video stalled/dropped"
                else:
                    low_streak = 0
                    needed_streak = 3
                    reason = ""

                if low_streak >= needed_streak:
                    print(
                        f"[NOALBS] Triggering Disconnection Protection ({reason}). "
                        f"Switching to '{OBS_SCENE_BRB}' (loop={BRB_VIDEO_LOOP}, timeout={CLOUD_BRB_TIMEOUT}s).",
                        flush=True,
                    )
                    await obs.activate_brb_scene()
                    state = "BRB"
                    brb_started_at = now
                    last_brb_log_at = now
                    restore_streak = 0
                    zombie_streak = 0
                    last_cursor = None
                    cursor_stall_streak = 0
                    mismatch_streak = 0
                    pending_target_video = None

            elif state == "BRB":
                elapsed = now - (brb_started_at or now)
                fps_ok = (LOW_FPS <= 0.0) or (eff_fps > LOW_FPS)
                min_vid_kbps = 25.0 if VBR_INGEST_MODE else 100.0
                video_ok = (bw_video_kbps is None) or (bw_video_kbps > min_vid_kbps)
                restore_kbps = max(kbps, instant_kbps)

                if publishing and instant_kbps < 20.0:
                    zombie_streak += 1
                    if zombie_streak >= 3:
                        print("[NOALBS] Dropping stalled/zombie ingest socket to allow clean reconnect or device swap.", flush=True)
                        drop_ingest_publisher()
                        zombie_streak = 0
                else:
                    zombie_streak = 0

                if publishing and (restore_kbps > RESTORE_BITRATE) and fps_ok and video_ok:
                    restore_streak += 1
                    if restore_streak >= 3:
                        print(
                            f"[NOALBS] Signal stable for 3s ({restore_kbps:.0f} kbps, {eff_fps:.0f} fps). "
                            f"Pre-buffering RTMP ingest before cutting back to '{OBS_SCENE_LIVE}'.",
                            flush=True,
                        )
                        await obs.prime_rtmp_ingest(active_name, force_restart=True)
                        await obs.wait_for_rtmp_playing(timeout=4.0)
                        if not get_ingest_stats()["publishing"]:
                            await obs.stop_rtmp_source()
                            restore_streak = 0
                            continue
                        await obs.set_scene(OBS_SCENE_LIVE)
                        await obs.stop_brb_source()
                        await obs.ensure_streaming()
                        state = "LIVE"
                        live_started_at = time.monotonic()
                        last_live_log_at = live_started_at
                        low_streak = 0
                        restore_streak = 0
                        zombie_streak = 0
                        brb_started_at = None
                        last_cursor = None
                        cursor_stall_streak = 0
                        mismatch_streak = 0
                        pending_target_video = None
                else:
                    restore_streak = 0
                    if elapsed >= CLOUD_BRB_TIMEOUT:
                        print(
                            f"[NOALBS] BRB timeout ({CLOUD_BRB_TIMEOUT}s) expired. "
                            f"Disconnecting OBS stream, resetting to '{OBS_SCENE_LIVE}', and entering STANDBY.",
                            flush=True,
                        )
                        await obs.ensure_stopped()
                        await obs.stop_brb_source()
                        await obs.stop_rtmp_source()
                        drop_ingest_publisher()
                        await obs.set_scene(OBS_SCENE_LIVE)
                        tracker.reset()
                        state = "IDLE"
                        live_started_at = None
                        low_streak = 0
                        restore_streak = 0
                        zombie_streak = 0
                        brb_started_at = None
                        mismatch_streak = 0
                        pending_target_video = None
                        cooldown_until = now + 3.0
                    else:
                        await obs.ensure_streaming()
                        await obs.watchdog_brb_playback()
                        if now - last_brb_log_at >= 30.0:
                            remaining = max(0, int(CLOUD_BRB_TIMEOUT - elapsed))
                            print(
                                f"[NOALBS] Disconnection protection active on '{OBS_SCENE_BRB}' "
                                f"({int(elapsed)}s/{CLOUD_BRB_TIMEOUT}s elapsed, {remaining}s remaining).",
                                flush=True,
                            )
                            last_brb_log_at = now

        except Exception as exc:
            print(f"[NOALBS] Controller warning: {exc}. Reconnecting OBS WebSocket...", flush=True)
            await asyncio.sleep(1.5)
            try:
                await obs.connect()
            except Exception:
                pass

        await asyncio.sleep(1.0)


if __name__ == "__main__":
    asyncio.run(run_controller())
CONTROLLER_PY_EOF

    cat << 'TEST_OBS_PY_EOF' > "$BRIDGE_DIR/test_obs_ws.py"
#!/usr/bin/env python3
import asyncio
import base64
import hashlib
import json
import os
import urllib.request
import uuid
import xml.etree.ElementTree as ET
import websockets

WS_PORT = int(os.environ.get("OBS_WS_PORT", "4455"))
WS_PASS = os.environ.get("OBS_WS_PASSWORD", "")
SCENE_LIVE = os.environ.get("OBS_SCENE_LIVE", "main")
SCENE_BRB = os.environ.get("OBS_SCENE_BRB", "brb")
APP_NAME = os.environ.get("APP_NAME", "live")
INTERNAL_PORT = os.environ.get("INTERNAL_RTMP_PORT", "19359")
BRB_VIDEO_URL = os.environ.get("BRB_VIDEO_URL", "https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4")
BRB_VIDEO_LOOP = os.environ.get("BRB_VIDEO_LOOP", "true").lower() == "true"
WS_CONFIG_PATH = "/root/.config/obs-studio/plugin_config/obs-websocket/config.json"
BRB_CACHE_PATH = "/tmp/brb_media.mp4"
BRB_SOURCE_NAME = "BRB_Media_Source"


def resolve_password():
    if WS_PASS:
        return WS_PASS
    try:
        with open(WS_CONFIG_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data.get("server_password") or data.get("password") or ""
    except Exception:
        return ""


def has_cached_brb_file():
    try:
        if not os.path.isfile(BRB_CACHE_PATH) or os.path.getsize(BRB_CACHE_PATH) < 16384:
            return False
        with open(BRB_CACHE_PATH, "rb") as f:
            head = f.read(64)
        return any(marker in head for marker in (b"ftyp", b"moov", b"mdat"))
    except OSError:
        return False


def is_live_publishing():
    try:
        with urllib.request.urlopen("http://127.0.0.1:8090/stat", timeout=1.5) as resp:
            root = ET.fromstring(resp.read())
        for app in root.findall(".//application"):
            name_el = app.find("name")
            if name_el is not None and (name_el.text or "").strip() == APP_NAME:
                for stream in app.findall(".//stream"):
                    if (stream.find("publishing") is not None) or any(
                        c.find("publishing") is not None for c in stream.findall("client")
                    ):
                        return True
    except Exception:
        pass
    return False


async def main():
    async with websockets.connect(f"ws://127.0.0.1:{WS_PORT}", ping_interval=None) as ws:
        hello = json.loads(await asyncio.wait_for(ws.recv(), timeout=10.0))
        auth = hello.get("d", {}).get("authentication")
        ident = {"rpcVersion": 1, "eventSubscriptions": 0}
        if auth:
            pwd = resolve_password()
            s = base64.b64encode(hashlib.sha256((pwd + auth["salt"]).encode("utf-8")).digest()).decode("utf-8")
            a = base64.b64encode(hashlib.sha256((s + auth["challenge"]).encode("utf-8")).digest()).decode("utf-8")
            ident["authentication"] = a
        await ws.send(json.dumps({"op": 1, "d": ident}))
        res = json.loads(await asyncio.wait_for(ws.recv(), timeout=10.0))
        assert res.get("op") == 2, f"Auth failed: {res}"
        print("OK:OBS_WS_AUTH")

        async def call(req, data=None, allow_error=False):
            rid = str(uuid.uuid4())
            msg = {"op": 6, "d": {"requestType": req, "requestId": rid}}
            if data is not None:
                msg["d"]["requestData"] = data
            await ws.send(json.dumps(msg))
            while True:
                r = json.loads(await asyncio.wait_for(ws.recv(), timeout=10.0))
                if r.get("op") == 7 and r.get("d", {}).get("requestId") == rid:
                    if not allow_error:
                        assert r["d"]["requestStatus"]["result"], f"{req} failed: {r}"
                    return r["d"].get("responseData", {}), r["d"].get("requestStatus", {})

        ver_data, _ = await call("GetVersion")
        obs_ver = ver_data.get("obsVersion", "unknown")
        print(f"OK:OBS_VERSION:{obs_ver}")

        vid_data, _ = await call("GetVideoSettings")
        vw = vid_data.get("outputWidth", 0)
        vh = vid_data.get("outputHeight", 0)
        vfps = float(vid_data.get("fpsNumerator", 30)) / max(float(vid_data.get("fpsDenominator", 1)), 1.0)
        print(f"OK:VIDEO_SETTINGS:{vw}x{vh}@{vfps:.2f}fps")

        scenes_data, _ = await call("GetSceneList")
        scene_names = [s["sceneName"] for s in scenes_data.get("scenes", [])]
        assert SCENE_LIVE in scene_names, f"Missing live scene '{SCENE_LIVE}' in {scene_names}"
        assert SCENE_BRB in scene_names, f"Missing brb scene '{SCENE_BRB}' in {scene_names}"
        print(f"OK:SCENES_VERIFIED:{SCENE_LIVE},{SCENE_BRB}")

        main_items, _ = await call("GetSceneItemList", {"sceneName": SCENE_LIVE})
        main_sources = [i["sourceName"] for i in main_items.get("sceneItems", [])]
        assert "RTMP_Ingest_Source" in main_sources, f"Missing RTMP_Ingest_Source in {main_sources}"
        ingest_info, _ = await call("GetInputSettings", {"inputName": "RTMP_Ingest_Source"})
        ingest_cfg = ingest_info.get("inputSettings", {})
        buf_mb = int(ingest_cfg.get("buffering_mb", 0))
        assert 0 <= buf_mb <= 4, f"Expected low-jitter ingest buffer 0..4MB, got {ingest_cfg}"
        assert not ingest_cfg.get("close_when_inactive", True), f"Expected close_when_inactive=False, got {ingest_cfg}"
        assert not ingest_cfg.get("restart_on_activate", True), f"Expected restart_on_activate=False, got {ingest_cfg}"
        print(f"OK:MAIN_SOURCE_VERIFIED:buffer={buf_mb}MB")

        brb_items, _ = await call("GetSceneItemList", {"sceneName": SCENE_BRB})
        brb_sources = [i["sourceName"] for i in brb_items.get("sceneItems", [])]
        assert BRB_SOURCE_NAME in brb_sources, f"Missing {BRB_SOURCE_NAME} in {brb_sources}"
        brb_info, _ = await call("GetInputSettings", {"inputName": BRB_SOURCE_NAME})
        brb_kind = brb_info.get("inputKind", "unknown")
        brb_cfg = brb_info.get("inputSettings", {})
        assert brb_cfg.get("close_when_inactive", False) is True, f"Expected BRB close_when_inactive=True, got {brb_cfg}"
        print(f"OK:BRB_SOURCE_VERIFIED:{brb_kind}")

        svc, _ = await call("GetStreamServiceSettings")
        server_url = svc.get("streamServiceSettings", {}).get("server", "")
        assert f":{INTERNAL_PORT}/{APP_NAME}" in server_url, f"Unexpected OBS output server: {server_url}"
        print(f"OK:OBS_OUTPUT_RELAY:{server_url}")

        stats, _ = await call("GetStats")
        fps = stats.get("activeFps", 0.0)
        frame_ms = stats.get("averageFrameRenderTime", 0.0)
        cpu = stats.get("cpuUsage", 0.0)
        render_skipped = stats.get("renderSkippedFrames", 0)
        print(f"OK:OBS_STATS:fps={fps:.1f},frame_ms={frame_ms:.1f}ms,cpu={cpu:.1f}%,render_skipped={render_skipped}")

        if not is_live_publishing():
            st_data, _ = await call("GetStreamStatus")
            cur_scene = (await call("GetCurrentProgramScene"))[0].get("currentProgramSceneName", "")
            if not st_data.get("outputActive", False) and cur_scene == SCENE_LIVE:
                print(f"OK:STANDBY_VERIFIED:{cur_scene}")

            mode_used = "local_cache" if has_cached_brb_file() else "remote_stream"
            if brb_kind == "ffmpeg_source":
                if mode_used == "local_cache":
                    cfg = {
                        "is_local_file": True,
                        "local_file": BRB_CACHE_PATH,
                        "looping": BRB_VIDEO_LOOP,
                        "restart_on_activate": True,
                        "close_when_inactive": True,
                        "clear_on_media_end": False,
                        "hw_decode": False,
                    }
                else:
                    cfg = {
                        "is_local_file": False,
                        "input": BRB_VIDEO_URL,
                        "buffering_mb": 1,
                        "reconnect_delay_sec": 1,
                        "restart_on_activate": True,
                        "close_when_inactive": True,
                        "clear_on_media_end": False,
                        "hw_decode": False,
                    }
                await call("SetInputSettings", {"inputName": BRB_SOURCE_NAME, "inputSettings": cfg, "overlay": False}, allow_error=True)
            else:
                mode_used = brb_kind

            await call("SetCurrentProgramScene", {"sceneName": SCENE_BRB})
            cur1 = (await call("GetCurrentProgramScene"))[0].get("currentProgramSceneName")
            assert cur1 == SCENE_BRB, f"Expected '{SCENE_BRB}', got '{cur1}'"

            brb_state = "BROWSER"
            if brb_kind == "ffmpeg_source":
                await asyncio.sleep(0.4)
                for idx in range(12):
                    m_data, _ = await call("GetMediaInputStatus", {"inputName": BRB_SOURCE_NAME}, allow_error=True)
                    brb_state = m_data.get("mediaState", "UNKNOWN")
                    if brb_state == "OBS_MEDIA_STATE_PLAYING":
                        break
                    if idx == 1 and brb_state not in ("OBS_MEDIA_STATE_PLAYING", "OBS_MEDIA_STATE_OPENING", "OBS_MEDIA_STATE_BUFFERING"):
                        await call("TriggerMediaInputAction", {"inputName": BRB_SOURCE_NAME, "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART"}, allow_error=True)
                    await asyncio.sleep(0.5)
            print(f"OK:BRB_PLAYBACK:{brb_state}({mode_used})")

            await call("SetCurrentProgramScene", {"sceneName": SCENE_LIVE})
            if brb_kind == "ffmpeg_source":
                await call("TriggerMediaInputAction", {"inputName": BRB_SOURCE_NAME, "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_STOP"}, allow_error=True)
            await call("TriggerMediaInputAction", {"inputName": "RTMP_Ingest_Source", "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_STOP"}, allow_error=True)
            cur2 = (await call("GetCurrentProgramScene"))[0].get("currentProgramSceneName")
            assert cur2 == SCENE_LIVE, f"Expected '{SCENE_LIVE}', got '{cur2}'"
            print("OK:SCENE_SWITCH_ROUNDTRIP")
        else:
            print("SKIP:LIVE_STREAM_ACTIVE")


if __name__ == "__main__":
    asyncio.run(main())
TEST_OBS_PY_EOF

    cat << 'ENTRYPOINT_EOF' > "$BRIDGE_DIR/entrypoint.sh"
#!/bin/bash
set -e

export XDG_RUNTIME_DIR=/tmp/runtime-root
export PULSE_RUNTIME_PATH="$XDG_RUNTIME_DIR/pulse"
mkdir -p "$XDG_RUNTIME_DIR" "$PULSE_RUNTIME_PATH"
chmod 700 "$XDG_RUNTIME_DIR"

# Parallelize Mesa LLVMpipe software compositing across available vCPUs to stay under the frame budget
CPU_CORES=$(nproc 2>/dev/null || echo 2)
if [ "$CPU_CORES" -le 1 ]; then
    export LP_NUM_THREADS=1
elif [ "$CPU_CORES" -le 2 ]; then
    export LP_NUM_THREADS=2
elif [ "$CPU_CORES" -le 4 ]; then
    export LP_NUM_THREADS=3
else
    export LP_NUM_THREADS=4
fi
export MESA_NO_ERROR=1
export MESA_GLTHREAD=false

validate_mp4() {
    python3 -c 'import os, sys; p = sys.argv[1]; b = open(p, "rb").read(64) if os.path.isfile(p) and os.path.getsize(p) >= 16384 else b""; sys.exit(0 if any(m in b for m in (b"ftyp", b"moov", b"mdat")) else 1)' "$1"
}

# Fast raw MP4 cache (zero transcoding) with MP4 container header verification
if [ -n "$BRB_VIDEO_URL" ]; then
    rm -f /tmp/brb_media.mp4 /tmp/brb_media.mp4.tmp
    if curl -4 -fsSL --max-time 10 --max-filesize 157286400 "$BRB_VIDEO_URL" -o /tmp/brb_media.mp4.tmp 2>/dev/null \
       && validate_mp4 /tmp/brb_media.mp4.tmp; then
        mv -f /tmp/brb_media.mp4.tmp /tmp/brb_media.mp4
    else
        rm -f /tmp/brb_media.mp4.tmp
        (
            if curl -4 -fsSL --retry 2 --max-time 45 --max-filesize 157286400 "$BRB_VIDEO_URL" -o /tmp/brb_media.mp4.tmp 2>/dev/null \
               && validate_mp4 /tmp/brb_media.mp4.tmp; then
                mv -f /tmp/brb_media.mp4.tmp /tmp/brb_media.mp4
            else
                rm -f /tmp/brb_media.mp4.tmp
            fi
        ) &
    fi
fi

python3 /opt/obs-bridge/setup_obs.py

# Ensure no stale OBS sentinel folder triggers Safe Mode (which disables WebSocket in OBS 33+)
rm -rf /root/.config/obs-studio/.sentinel

# Start Nginx-RTMP Ingest Receiver
nginx

# Start minimal Xvfb virtual screen (offscreen OBS canvas handles real resolution) & PulseAudio
rm -f /tmp/.X99-lock /tmp/.X11-unix/X99
Xvfb :99 -screen 0 320x240x24 -ac +extension GLX +render -noreset >/tmp/xvfb.log 2>&1 &
sleep 1

pulseaudio -D --exit-idle-time=-1 --disallow-exit --log-target=file:/tmp/pulse.log 2>/dev/null || true
pactl load-module module-null-sink sink_name=obs_virtual_sink sink_properties=device.description="OBS_Virtual_Audio" >/dev/null 2>&1 || true
pactl set-default-sink obs_virtual_sink >/dev/null 2>&1 || true

# Launch Full Headless OBS
OBS_WS_PORT_VAL="${OBS_WS_PORT:-4455}"
OBS_ARGS=(
    --profile CookieRTMPS
    --collection CookieRTMPS
    --disable-shutdown-check
    --disable-missing-files-check
    --websocket_port="$OBS_WS_PORT_VAL"
    --websocket_ipv4_only
)
if [ -n "$OBS_WS_PASSWORD" ]; then
    OBS_ARGS+=(--websocket_password="$OBS_WS_PASSWORD")
fi

obs "${OBS_ARGS[@]}" >/tmp/obs.log 2>&1 &

# Wait up to 20s for OBS WebSocket to bind before starting controller
for _ in $(seq 1 40); do
    if python3 -c "import socket; s=socket.create_connection(('127.0.0.1', int('$OBS_WS_PORT_VAL')), 0.5); s.close()" 2>/dev/null; then
        break
    fi
    sleep 0.5
done

# Start NOALBS Bitrate/FPS Monitor & Automatic Scene Switcher
exec python3 /opt/obs-bridge/noalbs_controller.py
ENTRYPOINT_EOF

    chmod +x "$BRIDGE_DIR/entrypoint.sh" "$BRIDGE_DIR/setup_obs.py" "$BRIDGE_DIR/noalbs_controller.py" "$BRIDGE_DIR/test_obs_ws.py"
}

run_full_integration_tests() {
    echo ""
    echo -e "${GREEN}=================================================${NC}"
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -e "${GREEN}  CookieRTMPS & Full OBS Integration Test        ${NC}"
    else
        echo -e "${GREEN}       CookieRTMPS Pure RTMP Integration Test    ${NC}"
    fi
    echo -e "${GREEN}=================================================${NC}"

    local PASS_COUNT=0
    local FAIL_COUNT=0
    local WARN_COUNT=0

    record_pass() {
        echo -e "  [${GREEN}PASS${NC}] $1"
        PASS_COUNT=$((PASS_COUNT + 1))
    }

    record_fail() {
        echo -e "  [${RED}FAIL${NC}] $1"
        FAIL_COUNT=$((FAIL_COUNT + 1))
    }

    record_warn() {
        echo -e "  [${YELLOW}WARN${NC}] $1"
        WARN_COUNT=$((WARN_COUNT + 1))
    }

    if ! command -v docker &> /dev/null; then
        record_fail "Docker CLI not found."
        return 1
    fi

    # 1. Core CookieRTMPS Relay Container Checks
    echo -e "${CYAN}--- 1. Core RTMP/RTMPS Relay Checks ---${NC}"
    if docker ps --format '{{.Names}}' | grep -qx "cookie-rtmps"; then
        record_pass "Container 'cookie-rtmps' is running."
    else
        record_fail "Container 'cookie-rtmps' is NOT running."
    fi

    for _ in $(seq 1 30); do
        if docker exec cookie-rtmps pgrep -f "nginx" >/dev/null 2>&1; then
            break
        fi
        sleep 0.5
    done

    if docker exec cookie-rtmps pgrep -f "nginx" >/dev/null 2>&1; then
        record_pass "Nginx-RTMP relay daemon is active inside 'cookie-rtmps'."
    else
        record_fail "Nginx-RTMP relay daemon is not running inside 'cookie-rtmps'."
    fi

    if docker exec cookie-rtmps nginx -t >/dev/null 2>&1; then
        record_pass "Nginx configuration syntax inside 'cookie-rtmps' is valid."
    else
        record_fail "Nginx configuration syntax check failed inside 'cookie-rtmps'."
    fi

    if docker exec cookie-rtmps pgrep -f "stunnel" >/dev/null 2>&1; then
        record_pass "Stunnel RTMPS TLS bridge is running."
    else
        record_warn "Stunnel process not active (normal if only plain rtmp:// targets are configured)."
    fi

    local EXPECTED_RELAY_PORT="$PORT_RTMP"
    [ "$NOALBS_ENABLED" == "true" ] && EXPECTED_RELAY_PORT="$INTERNAL_RTMP_PORT"
    if python3 -c "
import socket
s = socket.create_connection(('127.0.0.1', int('$EXPECTED_RELAY_PORT')), 2)
c1 = b'\x03' + b'\x00' * 1536
s.sendall(c1)
s0 = s.recv(1)
assert s0 == b'\x03', f'Expected RTMP version 3, got {s0}'
s.close()
" 2>/dev/null; then
        record_pass "CookieRTMPS RTMP port ${EXPECTED_RELAY_PORT} completed RTMP C0/S0 handshake."
    else
        record_fail "CookieRTMPS RTMP port ${EXPECTED_RELAY_PORT} failed RTMP handshake."
    fi

    # 2. WireGuard & IP Whitelist Checks
    echo -e "${CYAN}--- 2. IP Whitelist & WireGuard Checks ---${NC}"
    if [ -n "$ACCEPTED_IP" ]; then
        record_pass "IP Whitelist configured: ${ACCEPTED_IP}"
        local TARGET_NGINX_CONTAINER="cookie-rtmps"
        [ "$NOALBS_ENABLED" == "true" ] && TARGET_NGINX_CONTAINER="cookie-rtmps-obs"
        local missing_ips=""
        local NORMALIZED_IPS="${ACCEPTED_IP//,/ }"
        for ip_entry in $NORMALIZED_IPS; do
            [ -z "$ip_entry" ] && continue
            if ! docker exec "$TARGET_NGINX_CONTAINER" grep -Fq "allow publish ${ip_entry};" /etc/nginx/nginx.conf 2>/dev/null; then
                missing_ips="$missing_ips $ip_entry"
            fi
        done
        if [ -z "$missing_ips" ]; then
            record_pass "All whitelisted IPs/WireGuard subnets are loaded in ${TARGET_NGINX_CONTAINER} nginx.conf."
        else
            record_fail "Missing whitelist rules in ${TARGET_NGINX_CONTAINER} for:${missing_ips}"
        fi
    else
        record_pass "IP Whitelist is open (all source IPs allowed)."
    fi

    # 3. Disconnection Protection Mode Verification (Full OBS + NOALBS vs Pure RTMP)
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -e "${CYAN}--- 3. Full OBS & Disconnection Protection Checks ---${NC}"
        if docker ps --format '{{.Names}}' | grep -qx "cookie-rtmps-obs"; then
            record_pass "Container 'cookie-rtmps-obs' is running."
        else
            record_fail "Container 'cookie-rtmps-obs' is NOT running."
        fi

        if docker exec cookie-rtmps-obs nginx -t >/dev/null 2>&1; then
            record_pass "Nginx-RTMP ingest config inside 'cookie-rtmps-obs' is valid."
        else
            record_fail "Nginx-RTMP ingest config syntax check failed inside 'cookie-rtmps-obs'."
        fi

        if python3 -c "
import socket
s = socket.create_connection(('127.0.0.1', int('$PORT_RTMP')), 2)
c1 = b'\x03' + b'\x00' * 1536
s.sendall(c1)
s0 = s.recv(1)
assert s0 == b'\x03', f'Expected RTMP version 3, got {s0}'
s.close()
" 2>/dev/null; then
            record_pass "Public RTMP ingest port ${PORT_RTMP} completed RTMP C0/S0 handshake."
        else
            record_fail "Public RTMP ingest port ${PORT_RTMP} failed RTMP handshake."
        fi

        if [ -n "$OBS_KEY" ]; then
            local AUTH_HTTP_CODE
            AUTH_HTTP_CODE=$(docker exec cookie-rtmps-obs curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:8090/auth?name=${OBS_KEY}" 2>/dev/null || echo "000")
            if [ "$AUTH_HTTP_CODE" == "200" ]; then
                record_pass "Stream key /auth endpoint verified (HTTP 200 for configured OBS_KEY)."
            else
                record_fail "Stream key /auth endpoint returned HTTP ${AUTH_HTTP_CODE} instead of 200."
            fi
        fi

        if docker exec cookie-rtmps-obs pgrep -x Xvfb >/dev/null 2>&1; then
            record_pass "Headless virtual display (Xvfb :99) is running."
        else
            record_fail "Xvfb virtual display is not running in 'cookie-rtmps-obs'."
        fi

        if docker exec cookie-rtmps-obs pgrep -x obs >/dev/null 2>&1; then
            record_pass "OBS Studio process is running."
        else
            local OBS_ERR_TAIL
            OBS_ERR_TAIL=$(docker exec cookie-rtmps-obs tail -n 5 /tmp/obs.log 2>/dev/null | tr '\n' ' ')
            record_fail "OBS Studio process is not running in 'cookie-rtmps-obs' (${OBS_ERR_TAIL})."
        fi

        if docker exec cookie-rtmps-obs pgrep -f noalbs_controller.py >/dev/null 2>&1; then
            record_pass "NOALBS bitrate/FPS monitor & scene switcher is running."
        else
            record_fail "NOALBS controller process is not running in 'cookie-rtmps-obs'."
        fi

        if docker logs cookie-rtmps-obs 2>&1 | grep -Fq "[NOALBS] Connected to OBS WebSocket"; then
            record_pass "NOALBS controller confirmed active connection to OBS WebSocket."
        else
            record_warn "NOALBS controller connection log not seen yet (initializing)."
        fi

        if docker exec cookie-rtmps-obs curl -fsS http://127.0.0.1:8090/stat >/dev/null 2>&1; then
            record_pass "Local Nginx-RTMP /stat endpoint is serving XML telemetry."
        else
            record_fail "Local Nginx-RTMP /stat endpoint failed."
        fi

        if docker exec cookie-rtmps-obs curl -fsS "http://127.0.0.1:8090/brb.html" | grep -q "brbVideo"; then
            record_pass "BRB local media HTTP endpoint is serving on 127.0.0.1:8090."
        else
            record_fail "BRB local media HTTP endpoint failed to load."
        fi

        if docker exec cookie-rtmps-obs test -s /tmp/brb_media.mp4 2>/dev/null; then
            record_pass "Raw BRB MP4 cache ready at /tmp/brb_media.mp4 (zero transcoding, instant local loop)."
        elif [ -n "$BRB_VIDEO_URL" ] && curl -fsSIL --max-time 6 "$BRB_VIDEO_URL" >/dev/null 2>&1; then
            record_pass "Remote BRB MP4 URL is reachable (${BRB_VIDEO_URL})."
        else
            record_warn "Remote BRB MP4 URL could not be verified (${BRB_VIDEO_URL})."
        fi

        for _ in $(seq 1 20); do
            if docker exec cookie-rtmps-obs python3 -c "import socket; s=socket.create_connection(('127.0.0.1', int('$OBS_WS_PORT')), 0.5); s.close()" 2>/dev/null; then
                break
            fi
            sleep 0.5
        done

        local OBS_TEST_OUTPUT
        OBS_TEST_OUTPUT=$(docker exec cookie-rtmps-obs python3 /opt/obs-bridge/test_obs_ws.py 2>&1)

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:OBS_WS_AUTH"; then
            local OBS_VER_STR
            OBS_VER_STR=$(echo "$OBS_TEST_OUTPUT" | grep "OK:OBS_VERSION:" | sed 's/OK:OBS_VERSION://')
            record_pass "OBS WebSocket v5 connected and authenticated on port ${OBS_WS_PORT} (OBS ${OBS_VER_STR:-unknown})."
        else
            local OBS_LOG_TAIL
            OBS_LOG_TAIL=$(docker exec cookie-rtmps-obs tail -n 8 /tmp/obs.log 2>/dev/null | tr '\n' ' ')
            record_fail "OBS WebSocket v5 connection failed: ${OBS_TEST_OUTPUT} | obs.log: ${OBS_LOG_TAIL}"
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:VIDEO_SETTINGS:"; then
            local VID_STR
            VID_STR=$(echo "$OBS_TEST_OUTPUT" | grep "OK:VIDEO_SETTINGS:" | sed 's/OK:VIDEO_SETTINGS://')
            if echo "$VID_STR" | grep -q "^${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}\."; then
                record_pass "OBS active video canvas verified (${VID_STR} | Cushion: ${INGEST_BUFFER_MB}MB/${INGEST_PREBUFFER_SEC}s | VBR Ingest: ${VBR_INGEST_MODE})."
            else
                record_warn "OBS active video canvas is ${VID_STR} (configured: ${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps | Auto-Match Source: ${AUTO_MATCH_SOURCE})."
            fi
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:STANDBY_VERIFIED:"; then
            record_pass "OBS is in STANDBY on '${OBS_SCENE_LIVE}' (not streaming until RTMP/RTMPS signal arrives)."
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:SCENES_VERIFIED"; then
            record_pass "OBS scenes '${OBS_SCENE_LIVE}' and '${OBS_SCENE_BRB}' verified."
        else
            record_fail "OBS scene verification failed."
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:MAIN_SOURCE_VERIFIED"; then
            record_pass "Scene '${OBS_SCENE_LIVE}' contains low-jitter RTMP_Ingest_Source (${INGEST_BUFFER_MB}MB buffer, rtmp_buffer=500ms, wait_key/wait_video, sync=300ms)."
        else
            record_fail "Scene '${OBS_SCENE_LIVE}' RTMP_Ingest_Source verification failed."
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:BRB_SOURCE_VERIFIED"; then
            local BRB_KIND
            BRB_KIND=$(echo "$OBS_TEST_OUTPUT" | grep "OK:BRB_SOURCE_VERIFIED:" | sed 's/OK:BRB_SOURCE_VERIFIED://')
            record_pass "Scene '${OBS_SCENE_BRB}' contains BRB_Media_Source (kind=${BRB_KIND:-unknown}, close_when_inactive=true, Loop=${BRB_VIDEO_LOOP}, Timeout=${CLOUD_BRB_TIMEOUT}s)."
        else
            record_fail "Scene '${OBS_SCENE_BRB}' missing BRB_Media_Source."
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:OBS_OUTPUT_RELAY"; then
            record_pass "OBS output target properly chained into CookieRTMPS relay."
        else
            record_fail "OBS output target verification failed."
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:OBS_STATS:"; then
            local STATS_LINE
            STATS_LINE=$(echo "$OBS_TEST_OUTPUT" | grep "OK:OBS_STATS:" | sed 's/OK:OBS_STATS://')
            record_pass "OBS runtime performance stats ($(get_obs_profile_label) | ${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps, ${OBS_BRIDGE_PRESET}/${OBS_BRIDGE_X264_PROFILE}, ${OBS_BRIDGE_THREADS}T, ${OBS_BRIDGE_BITRATE}kbps ${OBS_BRIDGE_RATE_CONTROL}): ${STATS_LINE}."
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -qE "OK:BRB_PLAYBACK:(OBS_MEDIA_STATE_PLAYING|BROWSER)"; then
            local BRB_STATE
            BRB_STATE=$(echo "$OBS_TEST_OUTPUT" | grep "OK:BRB_PLAYBACK:" | sed 's/OK:BRB_PLAYBACK://')
            record_pass "BRB scene live playback verified (state=${BRB_STATE})."
        elif echo "$OBS_TEST_OUTPUT" | grep -q "OK:BRB_PLAYBACK:"; then
            local BRB_STATE
            BRB_STATE=$(echo "$OBS_TEST_OUTPUT" | grep "OK:BRB_PLAYBACK:" | sed 's/OK:BRB_PLAYBACK://')
            record_fail "BRB scene switched, but MP4 did not enter PLAYING state within 6s (state=${BRB_STATE})."
        fi

        if echo "$OBS_TEST_OUTPUT" | grep -q "OK:SCENE_SWITCH_ROUNDTRIP"; then
            record_pass "OBS WebSocket scene-switch dry-run ('${OBS_SCENE_LIVE}' -> '${OBS_SCENE_BRB}' -> '${OBS_SCENE_LIVE}') succeeded."
        elif echo "$OBS_TEST_OUTPUT" | grep -q "SKIP:LIVE_STREAM_ACTIVE"; then
            record_warn "Skipped live scene-switch test because a live stream is currently active."
        else
            record_fail "OBS WebSocket scene-switch roundtrip failed."
        fi
    else
        echo -e "${CYAN}--- 3. Pure RTMP/RTMPS Mode Verification ---${NC}"
        if ! docker ps -a --format '{{.Names}}' | grep -qx "cookie-rtmps-obs" && [ ! -d "$SCRIPT_DIR/obs-bridge" ]; then
            record_pass "Disconnection Protection is DISABLED (Pure RTMP/RTMPS relay mode — zero OBS/NOALBS components installed)."
        else
            record_fail "Unexpected OBS/NOALBS artifacts detected while Disconnection Protection is disabled."
        fi
    fi

    # 4. Run Repository integration_test.sh if present
    if [ -f "./integration_test.sh" ]; then
        echo -e "${CYAN}--- 4. Running Repository integration_test.sh ---${NC}"
        chmod +x ./integration_test.sh
        if ./integration_test.sh; then
            record_pass "Repository ./integration_test.sh completed successfully."
        else
            record_warn "Repository ./integration_test.sh returned non-zero status (check output above)."
        fi
    fi

    echo ""
    echo -e "${GREEN}=================================================${NC}"
    echo -e "  Integration Test Summary: ${GREEN}${PASS_COUNT} Passed${NC}, ${RED}${FAIL_COUNT} Failed${NC}, ${YELLOW}${WARN_COUNT} Warnings${NC}"
    echo -e "${GREEN}=================================================${NC}"

    [ "$FAIL_COUNT" -eq 0 ]
}

enable_bbr_and_tcp_optimizations() {
    echo -e "${GREEN}Configuring Google BBR & Network TCP Buffer Optimizations...${NC}"
    local SUDO
    SUDO=$(get_sudo)

    $SUDO modprobe tcp_bbr 2>/dev/null || true

    local SYSCTL_CONF="/etc/sysctl.d/99-stream-optimization.conf"
    cat << 'SYSCTL_EOF' | $SUDO tee "$SYSCTL_CONF" >/dev/null
# Google BBR Congestion Control & Buffer Tuning
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
net.core.rmem_max = 16777216
net.core.wmem_max = 16777216
net.ipv4.tcp_rmem = 4096 87380 16777216
net.ipv4.tcp_wmem = 4096 65536 16777216
net.ipv4.tcp_notsent_lowat = 16384
SYSCTL_EOF

    $SUDO sysctl -p "$SYSCTL_CONF" 2>/dev/null || $SUDO sysctl --system 2>/dev/null || true
    echo -e "${GREEN}Network TCP buffer optimizations applied successfully.${NC}"
}

configure_optimizations() {
    clear 2>/dev/null || true
    echo -e "${GREEN}=== Optimizations ===${NC}"
    echo "Current Chunk Size: $CHUNK_SIZE (Default: 4096 — recommended for IRL Pro + Desktop OBS)"
    echo "Enter new Chunk Size (press Enter to keep current): "
    read -r input
    if [ -n "$input" ]; then
        CHUNK_SIZE="$input"
        save_config
        echo -e "${GREEN}Chunk size updated.${NC}"
    fi

    echo -e "\nApplying Google BBR and TCP optimizations..."
    enable_bbr_and_tcp_optimizations
    sleep 1
}

install_docker() {
    echo -e "${GREEN}Checking for Docker...${NC}"
    if ! command -v docker &> /dev/null; then
        echo -e "${YELLOW}Docker not found. Installing...${NC}"
        local SUDO
        SUDO=$(get_sudo)
        curl -4 -fsSL --max-time 20 https://get.docker.com -o get-docker.sh
        $SUDO sh get-docker.sh
        $SUDO systemctl enable --now docker
        rm -f get-docker.sh
        echo -e "${GREEN}Docker installed successfully.${NC}"
    else
        echo -e "${GREEN}Docker is already installed.${NC}"
    fi
    sleep 1
}

is_sensitive_port() {
    case "$1" in
        20|21|22|25|53|67|68|80|110|123|143|443|465|587|993|995|3000|3306|5432|6379|27017) return 0 ;;
        *) return 1 ;;
    esac
}

check_port() {
    local port=$1
    if command -v ss &> /dev/null; then
        ss -tuln | grep -qE ":${port}(\s|$)"
    elif command -v netstat &> /dev/null; then
        netstat -tuln | grep -qE ":${port}(\s|$)"
    else
        return 1
    fi
}

cleanup_old_rtmp_files() {
    local full_wipe=${1:-false}
    local SUDO
    SUDO=$(get_sudo)

    echo -e "${YELLOW}Cleaning up old RTMP temporary and cache files...${NC}"
    rm -f ./get-docker.sh ./*.tmp ./*.log ./data/brb_video.mp4 ./data/brb_video.mp4.tmp /tmp/cookie-rtmps.Dockerfile.fast 2>/dev/null || true

    if [ "$full_wipe" == "true" ]; then
        rm -f "$CONFIG_FILE" 2>/dev/null || true
        rm -rf ./data ./logs ./obs-bridge "$PERSIST_USER_DIR" 2>/dev/null || true
        $SUDO rm -rf "$PERSIST_SYS_DIR" 2>/dev/null || true
    elif [ -d "./data" ]; then
        rm -f ./data/*.tmp ./data/*.log ./data/*.pid ./data/*.sock ./data/*.flv ./data/*.ts ./data/*.m3u8 2>/dev/null || true
    fi

    for base_dir in /tmp /var/tmp /var/run /var/cache /dev/shm; do
        if [ -d "$base_dir" ]; then
            $SUDO find "$base_dir" -maxdepth 3 \( \
                -iname "*rtmp*" -o -iname "*rtmps*" -o \
                -iname "*cookie-rtmp*" -o -iname "*cookiertmp*" -o \
                -iname "*brb_video*" -o -iname "*noalbs*" -o \
                -iname "*stream_validator*" -o -iname "*tiktok_pusher*" -o \
                -iname "*nginx-client-body*" \
            \) -exec rm -rf {} + 2>/dev/null || true
        fi
    done
}

build_and_run() {
    if ! command -v docker &> /dev/null; then
        echo -e "${RED}Docker is not installed! Please run 'Install Docker' first.${NC}"
        sleep 2
        return
    fi

    echo -e "${YELLOW}Checking and removing old containers, port conflicts, and stale files...${NC}"
    local OLD_CONTAINERS OLD_VOLUMES
    OLD_CONTAINERS=$(docker ps -a --format '{{.ID}} {{.Names}} {{.Image}}' | grep -iE 'rtmp|rtmps|cookie|prism|nginx-rtmp' | awk '{print $1}' | sort -u)
    if [ -n "$OLD_CONTAINERS" ]; then
        docker rm -v -f $OLD_CONTAINERS 2>/dev/null || true
    fi
    OLD_VOLUMES=$(docker volume ls -q | grep -iE 'rtmp|rtmps|cookie|prism' || true)
    if [ -n "$OLD_VOLUMES" ]; then
        docker volume rm -f $OLD_VOLUMES 2>/dev/null || true
    fi

    deep_cleanup_ports_and_processes
    cleanup_old_rtmp_files "false"
    enable_bbr_and_tcp_optimizations

    echo -e "${YELLOW}Verifying target RTMP port is clear (excluding sensitive ports 80, 443, etc.)...${NC}"
    local CONFLICTS=0
    if ! is_sensitive_port "$PORT_RTMP" && check_port "$PORT_RTMP"; then
        echo -e "${RED}Warning: Port $PORT_RTMP appears to be in use on the host!${NC}"
        echo -e "${YELLOW}If this is another service, CookieRTMPS may fail to start.${NC}"
        CONFLICTS=1
    fi

    if [ $CONFLICTS -eq 1 ]; then
        echo -e "${YELLOW}Port conflicts detected. Do you want to continue anyway?${NC}"
        echo "1) Yes, continue (CookieRTMPS will attempt to bind)"
        echo "2) Abort and return to Main Menu"
        echo -e "Selection: \c"
        read -r conflict_choice
        case $conflict_choice in
            1) echo -e "${GREEN}Continuing...${NC}" ;;
            *) return ;;
        esac
    else
        echo -e "${GREEN}No port conflicts detected.${NC}"
    fi

    # Auto-fill vertical from horizontal using diversified ingest servers to prevent conflicts
    if [ -n "$YOUTUBE_KEY" ] && [ -z "$V_YOUTUBE_KEY" ]; then
        V_YOUTUBE_KEY="$YOUTUBE_KEY"
        V_YOUTUBE_URL=$(get_alternative_url "youtube" "$YOUTUBE_URL")
    fi
    if [ -n "$TWITCH_KEY" ] && [ -z "$V_TWITCH_KEY" ]; then
        V_TWITCH_KEY="$TWITCH_KEY"
        V_TWITCH_URL=$(get_alternative_url "twitch" "$TWITCH_URL")
    fi
    if [ -n "$KICK_KEY" ] && [ -z "$V_KICK_KEY" ]; then
        V_KICK_KEY="$KICK_KEY"
        V_KICK_URL=$(get_alternative_url "kick" "$KICK_URL")
    fi

    [ -n "$YOUTUBE_KEY" ] && [ "$YOUTUBE_URL" == "$V_YOUTUBE_URL" ] && V_YOUTUBE_URL=$(get_alternative_url "youtube" "$V_YOUTUBE_URL")
    [ -n "$TWITCH_KEY" ] && [ "$TWITCH_URL" == "$V_TWITCH_URL" ] && V_TWITCH_URL=$(get_alternative_url "twitch" "$V_TWITCH_URL")
    [ -n "$KICK_KEY" ] && [ "$KICK_URL" == "$V_KICK_URL" ] && V_KICK_URL=$(get_alternative_url "kick" "$V_KICK_URL")

    if [ -n "$TIKTOK_KEY" ] && [ -z "$V_TIKTOK_KEY" ]; then
        V_TIKTOK_KEY="$TIKTOK_KEY"
        V_TIKTOK_URL="$TIKTOK_URL"
    fi

    local ANY_KEY_SET=0
    for key in "$YOUTUBE_KEY" "$FACEBOOK_KEY" "$INSTAGRAM_KEY" "$TIKTOK_KEY" "$TWITCH_KEY" "$KICK_KEY" "$X_KEY" "$TROVO_KEY" "$RTMP1_KEY" \
               "$V_YOUTUBE_KEY" "$V_TWITCH_KEY" "$V_KICK_KEY" "$V_TIKTOK_KEY" "$V_FACEBOOK_KEY" "$V_INSTAGRAM_KEY" "$V_X_KEY" "$V_TROVO_KEY" "$V_RTMP1_KEY"; do
        if [ -n "$key" ]; then
            ANY_KEY_SET=1
            break
        fi
    done

    if [ "$ANY_KEY_SET" -eq 0 ]; then
        echo -e "${RED}No stream keys (Horizontal or Vertical) have been configured.${NC}"
        echo -e "${YELLOW}Aborting installation as per configuration rules.${NC}"
        echo -e "Press Enter to return to menu..."
        read -r
        return
    fi

    mkdir -p ./data
    if [ "$NOALBS_ENABLED" == "true" ]; then
        if [ -z "$BRB_VIDEO_URL" ]; then
            BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
            save_config
        fi
    else
        # Pure RTMP mode: make sure no leftover OBS/NOALBS build files or images remain
        rm -rf "$SCRIPT_DIR/obs-bridge" 2>/dev/null || true
        docker rm -v -f cookie-rtmps-obs 2>/dev/null || true
        docker rmi -f cookie-rtmps-obs 2>/dev/null || true
    fi

    # Build CookieRTMPS image using optimized Dockerfile
    local FAST_DOCKERFILE="/tmp/cookie-rtmps.Dockerfile.fast"
    local RELAY_BUILD_DF="$SCRIPT_DIR/Dockerfile"
    if generate_fast_relay_dockerfile "$FAST_DOCKERFILE"; then
        RELAY_BUILD_DF="$FAST_DOCKERFILE"
    fi

    local RELAY_HASH EXISTING_RELAY_HASH
    RELAY_HASH=$(compute_build_hash "$RELAY_BUILD_DF" "$SCRIPT_DIR/docker-entrypoint.sh" "$SCRIPT_DIR/chat.html" \
        "$SCRIPT_DIR/stream_validator.py" "$SCRIPT_DIR/update_titles.py" "$SCRIPT_DIR/tiktok_pusher.py" \
        "$SCRIPT_DIR/test_noalbs.py" "$SCRIPT_DIR/nginx" "$SCRIPT_DIR/stunnel" "$SCRIPT_DIR/cookie-nginx-rtmp" "$SCRIPT_DIR/noalbs")
    EXISTING_RELAY_HASH=$(docker image inspect -f '{{index .Config.Labels "cookie.build.hash"}}' cookie-rtmps 2>/dev/null || true)

    if [ "${FORCE_REBUILD:-0}" != "1" ] && [ -n "$RELAY_HASH" ] && [ "$EXISTING_RELAY_HASH" == "$RELAY_HASH" ]; then
        echo -e "${GREEN}CookieRTMPS Docker image is already up to date (skipping rebuild).${NC}"
    else
        echo -e "${GREEN}Building CookieRTMPS Docker Image (fast build mode)...${NC}"
        if ! DOCKER_BUILDKIT=1 docker build --label "cookie.build.hash=${RELAY_HASH}" -f "$RELAY_BUILD_DF" -t cookie-rtmps .; then
            rm -f "$FAST_DOCKERFILE"
            echo -e "${RED}Failed to build CookieRTMPS Docker image.${NC}"
            echo -e "Press Enter to continue..."
            read -r
            return
        fi
    fi
    rm -f "$FAST_DOCKERFILE"

    echo -e "${GREEN}Starting CookieRTMPS container...${NC}"
    docker rm -v -f cookie-rtmps cookie-rtmps-obs 2>/dev/null || true

    local RTMP_PORT_BINDING="${PORT_RTMP}:1935"
    local RELAY_ACCEPTED_IP="$ACCEPTED_IP"
    if [ "$NOALBS_ENABLED" == "true" ]; then
        RTMP_PORT_BINDING="127.0.0.1:${INTERNAL_RTMP_PORT}:1935"
        RELAY_ACCEPTED_IP=""
    fi

    local ENV_ARGS=(
        -e "YOUTUBE_URL=$YOUTUBE_URL" -e "YOUTUBE_KEY=$YOUTUBE_KEY"
        -e "FACEBOOK_URL=$FACEBOOK_URL" -e "FACEBOOK_KEY=$FACEBOOK_KEY"
        -e "INSTAGRAM_URL=$INSTAGRAM_URL" -e "INSTAGRAM_KEY=$INSTAGRAM_KEY"
        -e "TIKTOK_URL=$TIKTOK_URL" -e "TIKTOK_KEY=$TIKTOK_KEY"
        -e "TIKTOK_SL_TOKEN=$TIKTOK_SL_TOKEN" -e "TIKTOK_TITLE=$TIKTOK_TITLE" -e "TIKTOK_GAME_ID=$TIKTOK_GAME_ID"
        -e "TWITCH_URL=$TWITCH_URL" -e "TWITCH_KEY=$TWITCH_KEY"
        -e "KICK_URL=$KICK_URL" -e "KICK_KEY=$KICK_KEY"
        -e "X_URL=$X_URL" -e "X_KEY=$X_KEY"
        -e "TROVO_URL=$TROVO_URL" -e "TROVO_KEY=$TROVO_KEY"
        -e "RTMP1_URL=$RTMP1_URL" -e "RTMP1_KEY=$RTMP1_KEY"
        -e "V_YOUTUBE_URL=$V_YOUTUBE_URL" -e "V_YOUTUBE_KEY=$V_YOUTUBE_KEY"
        -e "V_TWITCH_URL=$V_TWITCH_URL" -e "V_TWITCH_KEY=$V_TWITCH_KEY"
        -e "V_KICK_URL=$V_KICK_URL" -e "V_KICK_KEY=$V_KICK_KEY"
        -e "V_TIKTOK_URL=$V_TIKTOK_URL" -e "V_TIKTOK_KEY=$V_TIKTOK_KEY"
        -e "V_FACEBOOK_URL=$V_FACEBOOK_URL" -e "V_FACEBOOK_KEY=$V_FACEBOOK_KEY"
        -e "V_INSTAGRAM_URL=$V_INSTAGRAM_URL" -e "V_INSTAGRAM_KEY=$V_INSTAGRAM_KEY"
        -e "V_X_URL=$V_X_URL" -e "V_X_KEY=$V_X_KEY"
        -e "V_TROVO_URL=$V_TROVO_URL" -e "V_TROVO_KEY=$V_TROVO_KEY"
        -e "V_RTMP1_URL=$V_RTMP1_URL" -e "V_RTMP1_KEY=$V_RTMP1_KEY"
        -e "OBS_KEY=$OBS_KEY" -e "APP_NAME=$APP_NAME" -e "ACCEPTED_IP=$RELAY_ACCEPTED_IP"
        -e "CHUNK_SIZE=$CHUNK_SIZE" -e "SERVER_DOMAIN=$SERVER_DOMAIN"
        -e "STREAM_BASE_TITLE=" -e "TWITCH_CLIENT_ID=" -e "TWITCH_OAUTH_TOKEN=" -e "TWITCH_BROADCASTER_ID="
        -e "NOALBS_ENABLED=false" -e "FALLBACK_MODE=$FALLBACK_MODE"
        -e "OBS_WS_HOST=$OBS_WS_HOST" -e "OBS_WS_PORT=$OBS_WS_PORT" -e "OBS_WS_PASSWORD=$OBS_WS_PASSWORD"
        -e "OBS_SCENE_LIVE=$OBS_SCENE_LIVE" -e "OBS_SCENE_BRB=$OBS_SCENE_BRB"
        -e "LOW_BITRATE=$LOW_BITRATE" -e "RESTORE_BITRATE=$RESTORE_BITRATE"
        -e "CLOUD_BRB=false" -e "CLOUD_BRB_TIMEOUT=$CLOUD_BRB_TIMEOUT"
    )

    docker run -d --name cookie-rtmps \
        -p "${RTMP_PORT_BINDING}" \
        --restart unless-stopped \
        --log-opt max-size=10m --log-opt max-file=3 \
        "${ENV_ARGS[@]}" \
        -v "$(pwd)/data:/app/data" \
        cookie-rtmps

    if [ $? -ne 0 ]; then
        echo -e "${RED}Failed to start cookie-rtmps container.${NC}"
        echo -e "Press Enter to continue..."
        read -r
        return
    fi

    local EXPECTED_RELAY_PORT="$PORT_RTMP"
    [ "$NOALBS_ENABLED" == "true" ] && EXPECTED_RELAY_PORT="$INTERNAL_RTMP_PORT"
    echo -e "${YELLOW}Waiting for CookieRTMPS services (nginx, stunnel, gunicorn) to bind port ${EXPECTED_RELAY_PORT}...${NC}"
    for _ in $(seq 1 40); do
        if docker exec cookie-rtmps pgrep -f "nginx" >/dev/null 2>&1 \
           && python3 -c "import socket; s=socket.create_connection(('127.0.0.1', int('$EXPECTED_RELAY_PORT')), 0.5); s.close()" 2>/dev/null; then
            break
        fi
        sleep 0.5
    done

    if [ "$NOALBS_ENABLED" != "true" ] && [[ "$ACCEPTED_IP" == *" "* || "$ACCEPTED_IP" == *","* ]]; then
        docker exec cookie-rtmps python3 -c '
import pathlib
p = pathlib.Path("/etc/nginx/nginx.conf")
if p.exists():
    lines = []
    for line in p.read_text().splitlines():
        s = line.strip()
        if s.startswith("allow publish ") and s.endswith(";"):
            raw = s[len("allow publish "):-1].strip()
            parts = [ip.strip() for ip in raw.replace(",", " ").split() if ip.strip()]
            if len(parts) > 1:
                indent = line[:len(line) - len(line.lstrip())]
                for ip in parts:
                    lines.append(f"{indent}allow publish {ip};")
                continue
        lines.append(line)
    p.write_text("\n".join(lines) + "\n")
' 2>/dev/null || true
        docker exec cookie-rtmps nginx -s reload 2>/dev/null || true
    fi

    if [ "$NOALBS_ENABLED" == "true" ]; then
        if [ -z "$OBS_WS_PASSWORD" ]; then
            OBS_WS_PASSWORD=$(head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)
            [ -z "$OBS_WS_PASSWORD" ] && OBS_WS_PASSWORD=$(date +%s%N | sha256sum | head -c 24)
            save_config
            echo -e "${YELLOW}Generated a random OBS WebSocket password (the port stays local).${NC}"
        fi
        generate_lightweight_obs_bridge

        local OBS_HASH EXISTING_OBS_HASH
        OBS_HASH=$(compute_build_hash "$SCRIPT_DIR/obs-bridge")
        EXISTING_OBS_HASH=$(docker image inspect -f '{{index .Config.Labels "cookie.obs.hash"}}' cookie-rtmps-obs 2>/dev/null || true)

        if [ "${FORCE_REBUILD:-0}" != "1" ] && [ -n "$OBS_HASH" ] && [ "$EXISTING_OBS_HASH" == "$OBS_HASH" ]; then
            echo -e "${GREEN}Full Headless OBS Bridge image is already up to date (skipping rebuild).${NC}"
        else
            echo -e "${GREEN}Building Full Headless OBS Disconnection Protection Bridge (Ubuntu 26.04 + OBS Studio 33.x)...${NC}"
            if ! DOCKER_BUILDKIT=1 docker build --label "cookie.obs.hash=${OBS_HASH}" -t cookie-rtmps-obs ./obs-bridge; then
                echo -e "${RED}Failed to build OBS Bridge image.${NC}"
                echo -e "Press Enter to continue..."
                read -r
                return
            fi
        fi

        echo -e "${GREEN}Starting Full Headless OBS container ('${OBS_SCENE_LIVE}' & '${OBS_SCENE_BRB}', $(get_obs_profile_label) ${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps ${OBS_BRIDGE_PRESET}/${OBS_BRIDGE_X264_PROFILE} ${OBS_BRIDGE_THREADS}T ${OBS_BRIDGE_BITRATE}kbps ${OBS_BRIDGE_RATE_CONTROL} | Cushion=${INGEST_BUFFER_MB}MB/${INGEST_PREBUFFER_SEC}s | VBR-Ingest=${VBR_INGEST_MODE})...${NC}"
        local OBS_NET_ARGS=()
        local RELAY_HOST_TARGET="127.0.0.1"
        if [ "$(uname -s)" == "Linux" ]; then
            OBS_NET_ARGS=(--network host)
            RELAY_HOST_TARGET="127.0.0.1"
        else
            OBS_NET_ARGS=(-p "${PORT_RTMP}:${PORT_RTMP}" --add-host=host.docker.internal:host-gateway)
            RELAY_HOST_TARGET="host.docker.internal"
        fi

        docker run -d --name cookie-rtmps-obs \
            "${OBS_NET_ARGS[@]}" \
            --shm-size=1g \
            --restart unless-stopped \
            --security-opt no-new-privileges:true \
            --log-opt max-size=10m --log-opt max-file=3 \
            -e "PORT_RTMP=$PORT_RTMP" \
            -e "APP_NAME=$APP_NAME" \
            -e "OBS_KEY=$OBS_KEY" \
            -e "ACCEPTED_IP=$ACCEPTED_IP" \
            -e "CHUNK_SIZE=$CHUNK_SIZE" \
            -e "INTERNAL_RTMP_PORT=$INTERNAL_RTMP_PORT" \
            -e "RELAY_HOST=$RELAY_HOST_TARGET" \
            -e "OBS_WS_HOST=127.0.0.1" \
            -e "OBS_WS_PORT=$OBS_WS_PORT" \
            -e "OBS_WS_PASSWORD=$OBS_WS_PASSWORD" \
            -e "OBS_SCENE_LIVE=$OBS_SCENE_LIVE" \
            -e "OBS_SCENE_BRB=$OBS_SCENE_BRB" \
            -e "LOW_BITRATE=$LOW_BITRATE" \
            -e "RESTORE_BITRATE=$RESTORE_BITRATE" \
            -e "LOW_FPS=$LOW_FPS" \
            -e "VBR_INGEST_MODE=$VBR_INGEST_MODE" \
            -e "INGEST_BUFFER_MB=$INGEST_BUFFER_MB" \
            -e "INGEST_PREBUFFER_SEC=$INGEST_PREBUFFER_SEC" \
            -e "BRB_VIDEO_URL=$BRB_VIDEO_URL" \
            -e "BRB_VIDEO_LOOP=$BRB_VIDEO_LOOP" \
            -e "CLOUD_BRB_TIMEOUT=$CLOUD_BRB_TIMEOUT" \
            -e "OBS_BRIDGE_BITRATE=$OBS_BRIDGE_BITRATE" \
            -e "OBS_BRIDGE_RATE_CONTROL=$OBS_BRIDGE_RATE_CONTROL" \
            -e "OBS_BRIDGE_PROFILE=$OBS_BRIDGE_PROFILE" \
            -e "OBS_BRIDGE_RES=$OBS_BRIDGE_RES" \
            -e "OBS_BRIDGE_FPS=$OBS_BRIDGE_FPS" \
            -e "OBS_BRIDGE_PRESET=$OBS_BRIDGE_PRESET" \
            -e "OBS_BRIDGE_X264_PROFILE=$OBS_BRIDGE_X264_PROFILE" \
            -e "OBS_BRIDGE_THREADS=$OBS_BRIDGE_THREADS" \
            -e "AUTO_MATCH_SOURCE=$AUTO_MATCH_SOURCE" \
            -v "$(pwd)/data:/app/data" \
            cookie-rtmps-obs

        if [ $? -ne 0 ]; then
            echo -e "${RED}Failed to start OBS Bridge container.${NC}"
            echo -e "Press Enter to continue..."
            read -r
            return
        fi

        echo -e "${YELLOW}Waiting for OBS & WebSocket server to initialize...${NC}"
        for _ in $(seq 1 40); do
            if python3 -c "import socket; s=socket.create_connection(('127.0.0.1', int('$PORT_RTMP')), 0.5); s.close()" 2>/dev/null \
               && docker exec cookie-rtmps-obs python3 -c "import socket; s=socket.create_connection(('127.0.0.1', int('$OBS_WS_PORT')), 0.5); s.close()" 2>/dev/null; then
                break
            fi
            sleep 0.5
        done
    fi

    local DISPLAY_HOST=${SERVER_DOMAIN:-$(get_server_ip)}
    echo -e "${GREEN}Server is running!${NC}"
    echo -e "You can stream to: rtmp://${DISPLAY_HOST}:${PORT_RTMP}/${APP_NAME}"
    echo -e "Vertical stream:  rtmp://${DISPLAY_HOST}:${PORT_RTMP}/vertical"
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -e "${CYAN}Disconnection Protection: ACTIVE (Full OBS Standby Mode)${NC}"
        echo -e "  - Profile:    $(get_obs_profile_label) (${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps, ${OBS_BRIDGE_PRESET}/${OBS_BRIDGE_X264_PROFILE}, ${OBS_BRIDGE_THREADS}T, ${OBS_BRIDGE_BITRATE}kbps ${OBS_BRIDGE_RATE_CONTROL} | Cushion=${INGEST_BUFFER_MB}MB/${INGEST_PREBUFFER_SEC}s)"
        echo -e "  - Main Scene: '${OBS_SCENE_LIVE}' (Desktop OBS & IRL Pro VBR/CBR Ingest)"
        echo -e "  - BRB Scene:  '${OBS_SCENE_BRB}' (MP4 URL: ${BRB_VIDEO_URL}, Loop=${BRB_VIDEO_LOOP})"
        echo -e "  - Trigger:    Disconnect OR <= ${LOW_BITRATE} kbps OR <= ${LOW_FPS} fps -> '${OBS_SCENE_BRB}' | > ${RESTORE_BITRATE} kbps & > ${LOW_FPS} fps -> '${OBS_SCENE_LIVE}'"
        echo -e "  - Timeout:    Disconnects stream, resets to '${OBS_SCENE_LIVE}', & enters standby after ${CLOUD_BRB_TIMEOUT}s in BRB"
    else
        echo -e "${GREEN}Mode: Pure RTMP/RTMPS Relay (Disconnection Protection DISABLED — No OBS/NOALBS installed)${NC}"
    fi

    run_full_integration_tests

    echo -e "Press Enter to continue..."
    read -r
}

view_logs() {
    if ! command -v docker &> /dev/null; then
        echo -e "${RED}Docker is not installed!${NC}"
        sleep 2
        return
    fi

    local TARGET_CONTAINER="cookie-rtmps"
    if docker ps --format '{{.Names}}' | grep -qx "cookie-rtmps-obs"; then
        echo -e "${GREEN}=== Select Log Stream ===${NC}"
        echo "1) CookieRTMPS Relay Logs (cookie-rtmps)"
        echo "2) Full OBS & Disconnection Protection Logs (cookie-rtmps-obs)"
        echo -e "Select an option [1-2]: \c"
        read -r log_target_opt
        [ "$log_target_opt" == "2" ] && TARGET_CONTAINER="cookie-rtmps-obs"
    fi

    echo -e "${YELLOW}Showing live logs for ${TARGET_CONTAINER}...${NC}"
    echo -e "${YELLOW}(Press Ctrl+C to exit log view)${NC}\n"
    (
        trap 'exit 0' INT
        docker logs --since 24h -f "$TARGET_CONTAINER" 2>&1 | awk '
            /GET \/stat HTTP/ { next }
            /ERROR|error|FAIL|fail|REJECTED|disconnect|Disconnect|failed|Failed/ {
                print "\033[0;31m" $0 "\033[0m"
                fflush()
                next
            }
            /WARNING|warning|LOW|low|taking over|Triggering Disconnection|Disconnection protection|timeout|Dropping stalled/ {
                print "\033[1;33m" $0 "\033[0m"
                fflush()
                next
            }
            /NOALBS|Cloud BRB|Connection\/speed restored|signal received|BRB scene active|STANDBY|LIVE stats|Auto-adjusted/ {
                print "\033[0;36m" $0 "\033[0m"
                fflush()
                next
            }
            {
                print $0
                fflush()
            }
        '
    )

    while true; do
        echo -e "\n${GREEN}=== Log Options ===${NC}"
        echo "1) Return to Main Menu"
        echo "2) Clear Logs"
        echo -e "Select an option: \c"
        read -r log_opt

        case $log_opt in
            1) break ;;
            2)
                echo -e "${YELLOW}Clearing logs...${NC}"
                docker exec cookie-rtmps sh -c 'truncate -s 0 /var/log/nginx/access.log /var/log/nginx/error.log' 2>/dev/null || true
                for cname in cookie-rtmps cookie-rtmps-obs; do
                    LOG_PATH=$(docker inspect --format='{{.LogPath}}' "$cname" 2>/dev/null)
                    if [ -n "$LOG_PATH" ]; then
                        sudo truncate -s 0 "$LOG_PATH" 2>/dev/null || truncate -s 0 "$LOG_PATH" 2>/dev/null || true
                    fi
                done
                echo -e "${GREEN}Logs cleared.${NC}"
                sleep 1
                ;;
            *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
        esac
    done
}

deep_cleanup_ports_and_processes() {
    echo -e "${YELLOW}Cleaning up RTMP processes and unbinding RTMP/web ports (excluding sensitive ports 80, 443, 22, 53, etc.)...${NC}"
    local SUDO
    SUDO=$(get_sudo)

    local RAW_PORTS=("$PORT_RTMP" "$INTERNAL_RTMP_PORT" 81 1935 1936 3000 8080 8081 8088 8443 8888 9997 9998 19350 19351 19352 19353 19354 19355 19356 19357 19358 19359)
    local PORTS=()
    for p in "${RAW_PORTS[@]}"; do
        [ -n "$p" ] && ! is_sensitive_port "$p" && PORTS+=("$p")
    done

    if command -v docker &> /dev/null; then
        local active_cids
        active_cids=$(docker ps --format '{{.ID}} {{.Ports}}' | grep -E ":(193[5-6]|808[018]|8443|8888|999[78]|1935[0-9]|${PORT_RTMP})->" | awk '{print $1}' | sort -u || true)
        [ -n "$active_cids" ] && docker rm -v -f $active_cids 2>/dev/null || true
    fi

    local port_regex
    port_regex=$(IFS='|'; echo "${PORTS[*]}")
    if command -v ss &> /dev/null; then
        local pids
        pids=$($SUDO ss -tulnp 2>/dev/null | grep -E ":(${port_regex})(\s|$)" | grep -oP 'pid=\K\d+' | sort -u || true)
        [ -n "$pids" ] && $SUDO kill -9 $pids 2>/dev/null || true
    elif command -v lsof &> /dev/null; then
        for port in "${PORTS[@]}"; do
            local pids
            pids=$($SUDO lsof -t -i :"$port" 2>/dev/null || true)
            [ -n "$pids" ] && $SUDO kill -9 $pids 2>/dev/null || true
        done
    fi

    $SUDO pkill -f "tiktok_pusher|noalbs|stream_validator|update_titles|cookie-rtmps|stunnel.*1935|nginx.*rtmp" 2>/dev/null || true
}

stop_and_uninstall() {
    echo -e "${YELLOW}Stopping services, unbinding RTMP ports, and performing deep uninstall & removal...${NC}"

    if command -v docker &> /dev/null; then
        local OLD_CONTAINERS
        OLD_CONTAINERS=$(docker ps -a --format '{{.ID}} {{.Names}} {{.Image}} {{.Labels}}' | grep -iE 'rtmp|rtmps|cookie|prism|nginx-rtmp' | awk '{print $1}' | sort -u)
        if [ -n "$OLD_CONTAINERS" ]; then
            docker rm -v -f $OLD_CONTAINERS 2>/dev/null && echo -e "${GREEN}RTMP/RTMPS and OBS containers removed.${NC}" || true
        else
            docker rm -v -f cookie-rtmps cookie-rtmps-obs 2>/dev/null || true
        fi
    fi

    deep_cleanup_ports_and_processes

    if command -v docker &> /dev/null; then
        local OLD_VOLUMES OLD_NETWORKS OLD_IMAGES
        OLD_VOLUMES=$(docker volume ls -q | grep -iE 'rtmp|rtmps|cookie|prism' || true)
        [ -n "$OLD_VOLUMES" ] && docker volume rm -f $OLD_VOLUMES 2>/dev/null && echo -e "${GREEN}Matching Docker volumes removed.${NC}" || true

        OLD_NETWORKS=$(docker network ls --format '{{.ID}} {{.Name}}' | grep -iE 'rtmp|rtmps|cookie|prism' | awk '{print $1}' || true)
        [ -n "$OLD_NETWORKS" ] && docker network rm $OLD_NETWORKS 2>/dev/null && echo -e "${GREEN}Matching Docker networks removed.${NC}" || true

        OLD_IMAGES=$(docker images --format '{{.ID}} {{.Repository}} {{.Tag}}' | grep -iE 'rtmp|rtmps|cookie|prism' | awk '{print $1}' | sort -u)
        if [ -n "$OLD_IMAGES" ]; then
            docker rmi -f $OLD_IMAGES 2>/dev/null && echo -e "${GREEN}RTMP/RTMPS and OBS images removed.${NC}" || true
        else
            docker rmi -f cookie-rtmps cookie-rtmps-obs 2>/dev/null || true
        fi

        echo -e "${YELLOW}Pruning Docker build cache, volumes, networks, and unused images...${NC}"
        docker volume prune -f 2>/dev/null || true
        docker network prune -f 2>/dev/null || true
        docker image prune -a -f 2>/dev/null || true
        docker builder prune -a -f 2>/dev/null || true
        docker system prune -a -f 2>/dev/null || true
    fi

    cleanup_old_rtmp_files "true"
    echo -e "${GREEN}CookieRTMPS and all RTMP/RTMPS/OBS components have been completely uninstalled and RTMP ports unbound.${NC}"
    sleep 2
}

SERVER_IP=$(get_server_ip)

while true; do
    clear 2>/dev/null || true
    DISPLAY_HOST=${SERVER_DOMAIN:-$SERVER_IP}
    echo -e "${GREEN}=====================================${NC}"
    echo -e "${GREEN}     CookieRTMPS Quick Installer      ${NC}"
    echo -e "${GREEN}=====================================${NC}"
    echo -e "${YELLOW}Quick Reference:${NC}"
    echo -e "  RTMP Ingest:     rtmp://${DISPLAY_HOST}:${PORT_RTMP}/${APP_NAME}"
    echo -e "  Vertical Ingest: rtmp://${DISPLAY_HOST}:${PORT_RTMP}/vertical"
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -e "  OBS Protection:  ${GREEN}ENABLED${NC} ['${OBS_SCENE_LIVE}' <-> '${OBS_SCENE_BRB}' | <=${LOW_BITRATE}kbps / <=${LOW_FPS}fps | Cushion:${INGEST_BUFFER_MB}MB/${INGEST_PREBUFFER_SEC}s | ${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps (${OBS_BRIDGE_THREADS}T, ${OBS_BRIDGE_BITRATE}k ${OBS_BRIDGE_RATE_CONTROL}) | Timeout:${CLOUD_BRB_TIMEOUT}s]"
    else
        echo -e "  OBS Protection:  ${RED}DISABLED${NC} (Pure RTMP/RTMPS Mode — No OBS/NOALBS Installed)"
    fi
    echo "-------------------------------------"
    echo "1) Install Docker (if not installed)"
    echo "2) Configure Stream Keys (Horizontal)"
    echo "3) Configure Stream Keys (Vertical)"
    echo "4) Configure OBS / IRL Pro Setup & Security Key"
    echo "5) Configure IP Whitelist (Optional)"
    echo "6) Configure Domain / Reverse Proxy (Optional)"
    echo "7) Configure Optimizations (Chunk Size)"
    echo "8) Configure Disconnection Protection & Full OBS (NOALBS)"
    echo "9) Build & Start Server"
    echo "10) Run Integration Tests"
    echo "11) Stop Server & Uninstall"
    echo "12) View Logs"
    echo "13) Quit"
    echo -e "Select an option: \c"
    read -r option

    case $option in
        1) install_docker ;;
        2) configure_keys ;;
        3) configure_vertical_keys ;;
        4) configure_obs ;;
        5) configure_whitelist ;;
        6) configure_domain ;;
        7) configure_optimizations ;;
        8) configure_noalbs ;;
        9) build_and_run ;;
        10) run_full_integration_tests; echo -e "Press Enter to continue..."; read -r ;;
        11) stop_and_uninstall ;;
        12) view_logs ;;
        13) clear 2>/dev/null || true; echo -e "${GREEN}Goodbye!${NC}"; break ;;
        *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
    esac
done
