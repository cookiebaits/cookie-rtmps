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
NGINX_TARGET_VERSION="1.30.9"

# Host Port Settings
PORT_RTMP="1935"
INTERNAL_RTMP_PORT="19359"

# Zero-Transcode FFmpeg Disconnection Protection Settings (Disabled by default)
NOALBS_ENABLED="false"
CLOUD_BRB="false"
BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
BRB_VIDEO_LOOP="true"
CLOUD_BRB_TIMEOUT="300"
LOW_BITRATE="400"
RESTORE_BITRATE="400"
DROP_GRACE_SEC="5"
RECOVER_SEC="3"
OBS_BRIDGE_RES="1920x1080"
OBS_BRIDGE_FPS="30"
BRB_AUDIO_RATE="48000"
LIVE_BUFFER_MS="500"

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
    NOALBS_ENABLED CLOUD_BRB BRB_VIDEO_URL BRB_VIDEO_LOOP CLOUD_BRB_TIMEOUT
    LOW_BITRATE RESTORE_BITRATE DROP_GRACE_SEC RECOVER_SEC
    OBS_BRIDGE_RES OBS_BRIDGE_FPS BRB_AUDIO_RATE LIVE_BUFFER_MS PORT_RTMP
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

run_docker_build() {
    local -a prefix=()
    if command -v ionice &> /dev/null && ionice -c 2 -n 7 true 2>/dev/null; then
        prefix+=(ionice -c 2 -n 7)
    fi
    if command -v nice &> /dev/null; then
        prefix+=(nice -n 10)
    fi

    if ! command -v python3 &> /dev/null; then
        DOCKER_BUILDKIT=1 "${prefix[@]}" docker build --progress=plain "$@"
        return $?
    fi

    local log_file="/tmp/cookie-rtmps-build.log"
    python3 - "$log_file" "${prefix[@]}" docker build --progress=plain "$@" << 'BUILD_UI_EOF'
import os
import re
import select
import signal
import subprocess
import sys
import time

log_path = sys.argv[1]
cmd = sys.argv[2:]
env = os.environ.copy()
env["DOCKER_BUILDKIT"] = "1"

step_re = re.compile(r"^#(\d+)\s+\[\s*([^\]]+)\]\s+(.+)$")
done_re = re.compile(r"^#(\d+)\s+DONE\s+([0-9.]+s)")
cached_re = re.compile(r"^#(\d+)\s+CACHED\b")
err_re = re.compile(r"^#(\d+)\s+ERROR:\s*(.+)$")
export_re = re.compile(r"^#(\d+)\s+(exporting to image)\b")


def summarize(raw):
    low = raw.lower()
    if "from " in low and "uv" in low:
        return "Fast Python installer (uv)"
    if raw.startswith("FROM "):
        img = raw.split()[1].split("@")[0].replace("docker.io/library/", "")
        return f"Base image ({img})"
    if "copy --from=" in low and "uv" in low:
        return "Fast Python installer (uv)"
    if "02apt-speedup" in low or "keep-downloaded-packages" in low:
        return "APT speed & cache configuration"
    if "nginx-" in low or "./configure" in low or "make " in low:
        return "Compiling Nginx + RTMP module"
    if "uv pip install" in low or "pip3 install" in low or "pip install" in low:
        return "Python runtime & packages"
    if "libnginx-mod-rtmp" in low or "ffmpeg" in low:
        return "Failover packages (FFmpeg + Nginx-RTMP)"
    if "apt-get install" in low or "apt install" in low:
        return "System build tools & dependencies"
    if "stunnel" in low:
        return "Stunnel TLS relay setup"
    if raw.startswith("COPY ") or raw.startswith("ADD "):
        return "Copying application files"
    if raw.startswith("WORKDIR "):
        return f"Setting workdir ({raw.split()[-1]})"
    if raw.startswith("RUN chmod"):
        return "Setting script permissions"
    clean = re.sub(r"\s+", " ", raw).strip()
    return clean if len(clean) <= 68 else clean[:65] + "..."


print(f"  Building image (grouped view — full log: {log_path})", flush=True)
proc = subprocess.Popen(
    cmd,
    stdout=subprocess.PIPE,
    stderr=subprocess.STDOUT,
    env=env,
)
os.set_blocking(proc.stdout.fileno(), False)


def _forward_sig(signum, _frame):
    if proc.poll() is None:
        proc.send_signal(signum)


signal.signal(signal.SIGINT, _forward_sig)
signal.signal(signal.SIGTERM, _forward_sig)

steps = {}
active = {}
buf = bytearray()
last_ping = time.monotonic()

with open(log_path, "wb") as lf:
    while True:
        ready, _, _ = select.select([proc.stdout], [], [], 1.0)
        now = time.monotonic()
        if ready:
            try:
                chunk = os.read(proc.stdout.fileno(), 65536)
            except BlockingIOError:
                chunk = b""
            if not chunk and proc.poll() is not None:
                break
            if chunk:
                lf.write(chunk)
                buf.extend(chunk)
                while b"\n" in buf:
                    idx = buf.index(b"\n")
                    raw_line = bytes(buf[:idx]).decode("utf-8", errors="replace").rstrip("\r")
                    del buf[:idx + 1]

                    m = step_re.match(raw_line)
                    if m:
                        sid, stage, desc = m.groups()
                        if stage.strip() == "internal":
                            continue
                        label = summarize(desc)
                        steps[sid] = (stage.strip(), label)
                        active[sid] = now
                        print(f"  [*]     [{stage.strip()}] {label}...", flush=True)
                        last_ping = now
                        continue

                    m = export_re.match(raw_line)
                    if m:
                        sid = m.group(1)
                        steps[sid] = ("export", "Finalizing Docker image")
                        active[sid] = now
                        print("  [*]     [export] Finalizing Docker image...", flush=True)
                        last_ping = now
                        continue

                    m = cached_re.match(raw_line)
                    if m:
                        sid = m.group(1)
                        if sid in steps:
                            stage, label = steps[sid]
                            active.pop(sid, None)
                            print(f"  [CACHE] [{stage}] {label}", flush=True)
                            last_ping = now
                        continue

                    m = done_re.match(raw_line)
                    if m:
                        sid, dur = m.groups()
                        if sid in steps:
                            stage, label = steps[sid]
                            active.pop(sid, None)
                            print(f"  [OK]    [{stage}] {label} ({dur})", flush=True)
                            last_ping = now
                        continue

                    m = err_re.match(raw_line)
                    if m:
                        sid, msg = m.groups()
                        stage, label = steps.get(sid, ("build", "Step failed"))
                        active.pop(sid, None)
                        print(f"  [FAIL]  [{stage}] {label}: {msg}", flush=True)
                        last_ping = now
                        continue
        else:
            if proc.poll() is not None:
                break
            if active and (now - last_ping >= 20.0):
                sid, started = next(iter(active.items()))
                stage, label = steps[sid]
                elapsed = int(now - started)
                print(f"  [...]   [{stage}] Still running: {label} ({elapsed}s)...", flush=True)
                last_ping = now

rc = proc.wait()
if rc != 0:
    print(f"\n  Build failed (exit {rc}). Last 40 lines of {log_path}:", flush=True)
    try:
        with open(log_path, "r", encoding="utf-8", errors="replace") as lf:
            tail = lf.readlines()[-40:]
        for line in tail:
            print("    " + line.rstrip(), flush=True)
    except OSError:
        pass
sys.exit(rc)
BUILD_UI_EOF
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

    # Normalize defaults
    [ -z "$LOW_BITRATE" ] && LOW_BITRATE="400"
    [ -z "$RESTORE_BITRATE" ] && RESTORE_BITRATE="400"
    [ -z "$DROP_GRACE_SEC" ] && DROP_GRACE_SEC="5"
    [ -z "$RECOVER_SEC" ] && RECOVER_SEC="3"
    [ -z "$CHUNK_SIZE" ] && CHUNK_SIZE="4096"
    [ -z "$BRB_VIDEO_URL" ] && BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4"
    [ -z "$BRB_VIDEO_LOOP" ] && BRB_VIDEO_LOOP="true"
    [ -z "$CLOUD_BRB_TIMEOUT" ] && CLOUD_BRB_TIMEOUT="300"
    [ -z "$OBS_BRIDGE_RES" ] && OBS_BRIDGE_RES="1920x1080"
    [ -z "$OBS_BRIDGE_FPS" ] && OBS_BRIDGE_FPS="30"
    [ -z "$BRB_AUDIO_RATE" ] && BRB_AUDIO_RATE="48000"
    [ -z "$LIVE_BUFFER_MS" ] && LIVE_BUFFER_MS="500"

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

    if command -v ip &> /dev/null; then
        while IFS= read -r cidr; do
            [ -n "$cidr" ] && raw_entries+=("$cidr")
        done < <(ip -4 -o addr show 2>/dev/null | awk '$2 ~ /^wg/ {print $4}')

        while IFS= read -r route_cidr; do
            [ -n "$route_cidr" ] && [ "$route_cidr" != "default" ] && raw_entries+=("$route_cidr")
        done < <(ip -4 route show 2>/dev/null | awk '/dev wg/ {print $1}')
    fi

    if command -v wg &> /dev/null; then
        while IFS= read -r allowed_cidr; do
            [ -n "$allowed_cidr" ] && raw_entries+=("$allowed_cidr")
        done < <($SUDO wg show all allowed-ips 2>/dev/null | tr '\t ' '\n' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$' | grep -v '^0\.0\.0\.0/0$' || true)
    fi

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

configure_disconnection_protection() {
    while true; do
        clear 2>/dev/null || true
        echo -e "${GREEN}=== Disconnection Protection (VPS, primary input) ===${NC}"
        if [ "$NOALBS_ENABLED" == "true" ]; then
            echo -e "Setting: ${GREEN}ENABLED${NC}  (OBS on desktop, bridge on VPS)"
            echo -e "${CYAN}Flow:   Standby -> Live Pass-Through <-> BRB Loop -> Timeout (${CLOUD_BRB_TIMEOUT}s) -> End Stream${NC}"
        else
            echo -e "Setting: ${RED}DISABLED${NC} (pure relay on next full install)"
        fi
        echo ""
        echo "1) Toggle Disconnection Protection (Currently: $( [ "$NOALBS_ENABLED" == "true" ] && echo "ON" || echo "OFF" ))"
        echo "2) BRB URL or local ./data/brb.mp4  (Current: ${BRB_VIDEO_URL:-(None)})"
        echo "3) BRB Disconnect Timeout          (Current: ${CLOUD_BRB_TIMEOUT}s)"
        echo "4) Match Desktop OBS Settings      (Current: ${OBS_BRIDGE_RES} @ ${OBS_BRIDGE_FPS}fps, ${BRB_AUDIO_RATE}Hz, ${LIVE_BUFFER_MS}ms buf)"
        echo "5) Trigger / Recovery Sensitivity  (Drop < ${LOW_BITRATE}k for ${DROP_GRACE_SEC}s | Restore >= ${RESTORE_BITRATE}k for ${RECOVER_SEC}s)"
        echo "6) End an active BRB broadcast now"
        echo "7) Back to Main Menu"
        echo "8) Apply to existing protected relay (restarts bridge only, interrupts ingest)"
        echo "   Settings are saved until applied. Use 8 between broadcasts."
        echo -e "Select an option [1-8]: \c"
        read -r dp_opt

        case $dp_opt in
            1)
                if [ "$NOALBS_ENABLED" == "true" ]; then
                    NOALBS_ENABLED="false"
                    CLOUD_BRB="false"
                else
                    NOALBS_ENABLED="true"
                    CLOUD_BRB="true"
                    BRB_VIDEO_LOOP="true"
                fi
                save_config
                ;;
            2)
                echo -e "Enter direct HTTP(S) video URL, 'local' for ./data/brb.mp4, or 'default':"
                read -r input
                case "$input" in
                    clear|CLEAR|default|DEFAULT) BRB_VIDEO_URL="https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4" ;;
                    local|LOCAL) BRB_VIDEO_URL=local ;;
                    http://*|https://*)
                        if [[ "$input" == *'$'* || "$input" == *'`'* || "$input" == *'"'* || "$input" == *'\'* ]]; then
                            echo "Use a URL with percent-encoded special characters."
                            sleep 2
                            continue
                        fi
                        BRB_VIDEO_URL="$input" ;;
                    "") continue ;;
                    *) echo "Please enter a direct HTTP(S) video URL or local."; sleep 2; continue ;;
                esac
                BRB_VIDEO_LOOP=true
                save_config
                sleep 1
                ;;
            3)
                echo -e "Seconds to play BRB video before ending stream cleanly (Default: 300):"
                read -r input
                if [[ "$input" =~ ^[0-9]+$ ]] && [ "$input" -gt 0 ]; then
                    CLOUD_BRB_TIMEOUT="$input"
                    save_config
                    echo -e "${GREEN}BRB timeout set to ${CLOUD_BRB_TIMEOUT}s.${NC}"
                    sleep 1
                elif [ -n "$input" ]; then
                    echo -e "${RED}Please enter a positive number of seconds.${NC}"
                    sleep 1
                fi
                ;;
            4)
                echo -e "${YELLOW}Match OBS output (H.264, 2s keyframes, stereo AAC). The VPS pre-encodes the BRB file once.${NC}"
                echo -e "Desktop OBS Resolution WxH (Current: ${OBS_BRIDGE_RES}): \c"
                read -r res_in
                if [[ "$res_in" =~ ^[0-9]+x[0-9]+$ ]]; then
                    OBS_BRIDGE_RES="$res_in"
                elif [ -n "$res_in" ]; then
                    echo -e "${RED}Invalid resolution format (use WxH, e.g. 1920x1080). Keeping ${OBS_BRIDGE_RES}.${NC}"
                fi

                echo -e "Desktop OBS Framerate FPS (Current: ${OBS_BRIDGE_FPS}): \c"
                read -r fps_in
                if [[ "$fps_in" =~ ^[0-9]+$ ]] && [ "$fps_in" -ge 15 ] && [ "$fps_in" -le 120 ]; then
                    OBS_BRIDGE_FPS="$fps_in"
                elif [ -n "$fps_in" ]; then
                    echo -e "${RED}Invalid FPS. Keeping ${OBS_BRIDGE_FPS}.${NC}"
                fi

                echo -e "Desktop OBS Audio Sample Rate Hz (Current: ${BRB_AUDIO_RATE}): \c"
                read -r ar_in
                if [[ "$ar_in" =~ ^[0-9]+$ ]] && [ "$ar_in" -ge 22050 ]; then
                    BRB_AUDIO_RATE="$ar_in"
                elif [ -n "$ar_in" ]; then
                    echo -e "${RED}Invalid sample rate. Keeping ${BRB_AUDIO_RATE}.${NC}"
                fi

                echo -e "Live RTMP Jitter Buffer ms (100-3000, default 500; Current: ${LIVE_BUFFER_MS}): \c"
                read -r buf_in
                if [[ "$buf_in" =~ ^[0-9]+$ ]] && [ "$buf_in" -ge 100 ] && [ "$buf_in" -le 3000 ]; then
                    LIVE_BUFFER_MS="$buf_in"
                elif [ -n "$buf_in" ]; then
                    echo -e "${RED}Invalid buffer (use 100-3000 ms). Keeping ${LIVE_BUFFER_MS}.${NC}"
                fi
                save_config
                sleep 1
                ;;
            5)
                echo -e "${GREEN}Select Drop / Recovery Sensitivity:${NC}"
                echo "  1) Standard (Recommended) - Drop < 400k for 5s | Restore >= 400k for 3s"
                echo "  2) Fast / Strict          - Drop < 400k for 2s | Restore >= 500k for 3s"
                echo "  3) IRL / Cellular         - Drop < 250k for 5s | Restore >= 400k for 4s"
                echo "  4) Custom Thresholds"
                echo "  5) Back"
                echo -e "Option [1-5]: \c"
                read -r sens_opt
                case $sens_opt in
                    1)
                        LOW_BITRATE="400"; RESTORE_BITRATE="400"; DROP_GRACE_SEC="5"; RECOVER_SEC="3"
                        save_config
                        echo -e "${GREEN}Applied Standard sensitivity.${NC}"
                        sleep 1
                        ;;
                    2)
                        LOW_BITRATE="400"; RESTORE_BITRATE="500"; DROP_GRACE_SEC="2"; RECOVER_SEC="3"
                        save_config
                        echo -e "${GREEN}Applied Fast / Strict sensitivity.${NC}"
                        sleep 1
                        ;;
                    3)
                        LOW_BITRATE="250"; RESTORE_BITRATE="400"; DROP_GRACE_SEC="5"; RECOVER_SEC="4"
                        save_config
                        echo -e "${GREEN}Applied IRL / Cellular sensitivity.${NC}"
                        sleep 1
                        ;;
                    4)
                        echo -e "Low Bitrate Threshold in kbps (Current: ${LOW_BITRATE}): \c"
                        read -r low_in
                        [[ "$low_in" =~ ^[0-9]+$ ]] && [ "$low_in" -gt 0 ] && LOW_BITRATE="$low_in"
                        echo -e "Restore Bitrate Threshold in kbps (Current: ${RESTORE_BITRATE}): \c"
                        read -r res_in
                        [[ "$res_in" =~ ^[0-9]+$ ]] && [ "$res_in" -gt 0 ] && RESTORE_BITRATE="$res_in"
                        [ "$RESTORE_BITRATE" -lt "$LOW_BITRATE" ] && RESTORE_BITRATE="$LOW_BITRATE"
                        echo -e "Seconds below threshold before switching to BRB (Current: ${DROP_GRACE_SEC}): \c"
                        read -r dg_in
                        [[ "$dg_in" =~ ^[0-9]+$ ]] && [ "$dg_in" -gt 0 ] && DROP_GRACE_SEC="$dg_in"
                        echo -e "Seconds of healthy bitrate to return to Live (Current: ${RECOVER_SEC}): \c"
                        read -r rc_in
                        [[ "$rc_in" =~ ^[0-9]+$ ]] && [ "$rc_in" -gt 0 ] && RECOVER_SEC="$rc_in"
                        save_config
                        echo -e "${GREEN}Custom thresholds saved.${NC}"
                        sleep 1
                        ;;
                esac
                ;;
            6)
                if docker exec cookie-rtmps-failover test -f /tmp/failover.ready 2>/dev/null &&
                   docker kill --signal=USR1 cookie-rtmps-failover >/dev/null; then
                    echo "End request sent. Only an active BRB broadcast will stop."
                else
                    echo "Updated protection bridge unavailable. Check menu 8 and the protection logs."
                fi
                sleep 2
                ;;
            8)
                FRESH_FAILOVER_BUILD=1 apply_protection_bridge
                echo "Press Enter to return to protection settings."
                read -r
                ;;
            7) break ;;
            *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
        esac
    done
}

generate_fast_relay_dockerfile() {
    local src_df="$SCRIPT_DIR/Dockerfile"
    local out_df="$1"
    local target_nginx="${NGINX_TARGET_VERSION:-1.30.9}"

    if [ ! -f "$src_df" ]; then
        return 1
    fi

    if ! command -v python3 &> /dev/null; then
        cp -f "$src_df" "$out_df"
        return 0
    fi

    python3 - "$src_df" "$out_df" "$target_nginx" << 'FAST_DF_EOF'
import os
import pathlib
import re
import sys

src_path = pathlib.Path(sys.argv[1])
out_path = pathlib.Path(sys.argv[2])
target_nginx = sys.argv[3]
raw_text = src_path.read_text(encoding="utf-8", errors="ignore")
raw_lines = raw_text.splitlines()

cpus = os.cpu_count() or 1
mem_mb = 0
try:
    with open("/proc/meminfo", "r", encoding="utf-8") as mf:
        for line in mf:
            if line.startswith("MemTotal:"):
                mem_mb = int(line.split()[1]) // 1024
                break
except OSError:
    pass

# On <=2-vCPU or <3GB RAM VPSes, cap parallel make jobs to -j1 so nginx compilation
# does not saturate CPUs/RAM and trigger Linux kernel RCU or hung_task stalls.
cap_make = (cpus <= 2) or (0 < mem_mb < 3072)
uses_pip = bool(re.search(r"\b(?:python3\s+-m\s+pip|pip3?)\s+install\b", raw_text))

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

apt_mounts = (
    "--mount=type=cache,target=/var/cache/apt,sharing=locked "
    "--mount=type=cache,target=/var/lib/apt/lists,sharing=locked"
)
uv_mount = "--mount=type=cache,target=/root/.cache/uv"

speedup_lines = [
    "ENV DEBIAN_FRONTEND=noninteractive",
    "RUN rm -f /etc/apt/apt.conf.d/docker-clean \\",
    "    && if [ -d /etc/dpkg/dpkg.cfg.d ]; then echo 'force-unsafe-io' > /etc/dpkg/dpkg.cfg.d/02apt-speedup; fi \\",
    "    && if [ -d /etc/apt/apt.conf.d ]; then printf 'Acquire::ForceIPv4 \"true\";\\nAcquire::Languages \"none\";\\nAcquire::http::Timeout \"15\";\\nAcquire::Retries \"2\";\\nBinary::apt::APT::Keep-Downloaded-Packages \"true\";\\n' > /etc/apt/apt.conf.d/99fast; fi",
]
if cap_make:
    speedup_lines.insert(1, 'ENV MAKEFLAGS="-j1"')
if uses_pip:
    speedup_lines.append("COPY --from=ghcr.io/astral-sh/uv:latest /uv /usr/local/bin/uv")

lean_buildpack_deps = [
    f"RUN {apt_mounts} apt-get update && apt-get install -y --no-install-recommends \\",
    "    build-essential ca-certificates curl wget git gnupg \\",
    "    libssl-dev libpcre2-dev zlib1g-dev libxml2-dev libxslt1-dev \\",
    "    pkg-config patch unzip xz-utils bzip2 file procps",
]

from_buildpack_re = re.compile(
    r"^(\s*FROM\s+(?:--platform=\S+\s+)?)(?:docker\.io/library/)?buildpack-deps:(trixie|bookworm|bullseye)(.*)$",
    re.IGNORECASE,
)
nginx_ver_re = re.compile(r"(\bNGINX_VERSION\s*=\s*['\"]?)1\.\d+\.\d+(['\"]?)")
nginx_tar_re = re.compile(r"\bnginx-1\.\d+\.\d+\b")
upgrade_re = re.compile(r"\bapt(?:-get)?\s+(?:-[a-zA-Z0-9-]+\s+)*(?:dist-|full-)?upgrade\b")
install_re = re.compile(r"\binstall\b")
strip_chained_upgrade_re = re.compile(
    r"&&\s*apt(?:-get)?\s+(?:-[a-zA-Z0-9-]+\s+)*(?:dist-|full-)?upgrade(?:\s+-[a-zA-Z0-9-]+)*"
)
pip_install_re = re.compile(r"\b(?:python3\s+-m\s+pip|pip3?)\s+install\b")
make_j_arg_re = re.compile(
    r'(\bmake\b[^\n;&|]*?\s)-j\s*(?:"?\$\(\s*nproc\s*\)"?|`\s*nproc\s*`|\d+)'
)
make_j_bare_re = re.compile(
    r'(\bmake\b[^\n;&|]*?\s)-j(?=\s*(?:&&|;|\|\||$|\s+[A-Za-z_]))'
)


def bump_nginx(lines):
    res = []
    for ln in lines:
        ln = nginx_ver_re.sub(rf"\g<1>{target_nginx}\g<2>", ln)
        ln = nginx_tar_re.sub(f"nginx-{target_nginx}", ln)
        res.append(ln)
    return res


def throttle_make(lines):
    if not cap_make:
        return lines
    res = []
    for ln in lines:
        ln = make_j_arg_re.sub(r"\1-j1", ln)
        ln = make_j_bare_re.sub(r"\1-j1", ln)
        res.append(ln)
    return res


def optimize_run_block(lines):
    lines = bump_nginx(throttle_make(lines))
    joined = "\n".join(lines)
    has_apt = bool(re.search(r"\bapt(?:-get)?\b", joined))
    has_pip = bool(pip_install_re.search(joined))
    has_mount = "--mount=" in lines[0]

    if has_pip:
        has_bsp = "--break-system-packages" in joined
        repl = "uv pip install --system" if has_bsp else "uv pip install --system --break-system-packages"
        new_lines = []
        for ln in lines:
            ln = pip_install_re.sub(repl, ln)
            ln = re.sub(r"\s--no-cache-dir\b", "", ln)
            new_lines.append(ln)
        lines = new_lines

    if has_apt:
        new_lines = []
        for ln in lines:
            ln = re.sub(r"\s*&&\s*rm\s+-rf\s+/var/lib/apt/lists/\*", "", ln)
            ln = re.sub(r"\s*&&\s*apt-get\s+clean\b", "", ln)
            new_lines.append(ln)
        lines = new_lines

    if not has_mount and (has_apt or has_pip):
        mounts = []
        if has_apt:
            mounts.append(apt_mounts)
        if has_pip:
            mounts.append(uv_mount)
        lines[0] = re.sub(r"^(\s*RUN\s+)", r"\1" + " ".join(mounts) + " ", lines[0], count=1, flags=re.IGNORECASE)

    return lines


out_lines = []
injected_speedup = False

for block in blocks:
    joined = " ".join(part.strip().rstrip("\\").strip() for part in block)
    upper_joined = joined.upper()

    if upper_joined.startswith("FROM "):
        converted_bp = False
        m_bp = from_buildpack_re.match(block[0])
        if m_bp:
            block[0] = f"{m_bp.group(1)}debian:{m_bp.group(2).lower()}-slim{m_bp.group(3)}"
            converted_bp = True
        out_lines.extend(block)
        if not injected_speedup:
            out_lines.extend(speedup_lines)
            injected_speedup = True
        if converted_bp:
            out_lines.extend(lean_buildpack_deps)
        continue

    if upper_joined.startswith("RUN ") and upgrade_re.search(joined):
        if not install_re.search(joined):
            out_lines.append("# [CookieRTMPS Fast Build] Skipped slow full-image apt-get upgrade layer")
            continue
        cleaned = strip_chained_upgrade_re.sub("", joined)
        out_lines.extend(optimize_run_block([cleaned]))
        continue

    if upper_joined.startswith("RUN "):
        out_lines.extend(optimize_run_block(block))
    else:
        out_lines.extend(bump_nginx(block))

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

generate_ffmpeg_failover_bridge() {
    local BRIDGE_DIR="$SCRIPT_DIR/failover-bridge"
    mkdir -p "$BRIDGE_DIR" || return 1

    # Shared debian:trixie-slim base + BuildKit apt cache mounts for fast rebuilds.
    cat << 'DOCKERFILE_EOF' > "$BRIDGE_DIR/Dockerfile"
FROM debian:trixie-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN rm -f /etc/apt/apt.conf.d/docker-clean \
    && echo 'force-unsafe-io' > /etc/dpkg/dpkg.cfg.d/02apt-speedup \
    && printf 'Acquire::ForceIPv4 "true";\nAcquire::Languages "none";\nAcquire::http::Timeout "15";\nAcquire::Retries "2";\nBinary::apt::APT::Keep-Downloaded-Packages "true";\n' > /etc/apt/apt.conf.d/99fast

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        ffmpeg \
        libnginx-mod-rtmp \
        nginx-light \
        procps \
        python3

WORKDIR /opt/failover-bridge
ARG FAILOVER_FRESH_TS=0
COPY setup_nginx.py failover_controller.py entrypoint.sh /opt/failover-bridge/
RUN chmod +x /opt/failover-bridge/entrypoint.sh /opt/failover-bridge/setup_nginx.py /opt/failover-bridge/failover_controller.py

EXPOSE 1935
ENTRYPOINT ["/opt/failover-bridge/entrypoint.sh"]
DOCKERFILE_EOF

    cat << 'SETUP_NGINX_EOF' > "$BRIDGE_DIR/setup_nginx.py"
#!/usr/bin/env python3
import os

PORT_RTMP = os.environ.get("PORT_RTMP", "1935")
APP_NAME = os.environ.get("APP_NAME", "live")
OBS_KEY = os.environ.get("OBS_KEY", "")
INTERNAL_RTMP_PORT = os.environ.get("INTERNAL_RTMP_PORT", "19359")
CHUNK_SIZE = os.environ.get("CHUNK_SIZE", "4096")
ACCEPTED_IP = os.environ.get("ACCEPTED_IP", "").strip()
RELAY_HOST = os.environ.get("RELAY_HOST", "127.0.0.1")

try:
    drop_grace_sec = max(1, int(os.environ.get("DROP_GRACE_SEC", "5")))
except ValueError:
    drop_grace_sec = 5
# Give desktop OBS room to ride out brief WAN hitches before Nginx drops the TCP publisher.
drop_idle_sec = max(25, drop_grace_sec + 15)

rtmp_mod_candidates = [
    "/usr/lib/nginx/modules/ngx_rtmp_module.so",
    "/usr/share/nginx/modules/ngx_rtmp_module.so",
    "modules/ngx_rtmp_module.so",
]
rtmp_mod_path = next((p for p in rtmp_mod_candidates if os.path.exists(p)), rtmp_mod_candidates[0])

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

# Note: interleave off + wait_video off + relaxed ping/timeout prevents nginx-rtmp
# timestamp-rewriting stutters, early AAC audio drops (YouTube), and random client kills (Twitch).
nginx_conf = f"""load_module {rtmp_mod_path};
worker_processes 1;
events {{
    worker_connections 1024;
}}

rtmp {{
    server {{
        listen {PORT_RTMP} so_keepalive=30s:10s:3;
        chunk_size {CHUNK_SIZE};
        ack_window 5000000;
        max_message 16M;
        timeout 30s;
        ping 30s;
        ping_timeout 10s;

        application {APP_NAME} {{
            live on;
            record off;
            meta copy;
            interleave off;
            wait_key on;
            wait_video off;
            idle_streams off;
            drop_idle_publisher {drop_idle_sec}s;
{allow_rules}{on_publish_directive}            allow play 127.0.0.1;
            deny play all;
        }}

        application vertical {{
            live on;
            record off;
            meta copy;
            interleave off;
            wait_key on;
            wait_video off;
            drop_idle_publisher 20s;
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
        allow 127.0.0.1;
        deny all;

        location /stat {{
            rtmp_stat all;
        }}

        location /control {{
            rtmp_control drop;
        }}

        location /auth {{
            if ($arg_name = "{escaped_obs_key}") {{
                return 200 "OK";
            }}
            return 403 "Forbidden";
        }}
    }}
}}
"""
with open("/etc/nginx/nginx.conf", "w", encoding="utf-8") as f:
    f.write(nginx_conf)
SETUP_NGINX_EOF

    cat << 'CONTROLLER_PY_EOF' > "$BRIDGE_DIR/failover_controller.py"
#!/usr/bin/env python3
"""Zero-transcode VPS RTMP failover switcher with low-jitter FLV relay for YouTube & Twitch."""
import http.client
import logging
import os
import select
import signal
import struct
import subprocess
import sys
import threading
import time
import xml.etree.ElementTree as ET
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import urlencode

logging.basicConfig(level=logging.INFO, format="%(asctime)s [FAILOVER] %(message)s", stream=sys.stdout)
log = logging.getLogger("rtmp-failover")
clock = time.monotonic

APP = os.getenv("APP_NAME", "live")
KEY = os.getenv("OBS_KEY", "")
PORT_RTMP = os.getenv("PORT_RTMP", "1935")
RELAY_HOST = os.getenv("RELAY_HOST", "127.0.0.1")
INTERNAL_RTMP_PORT = os.getenv("INTERNAL_RTMP_PORT", "19359")
INPUT = "rtmp://127.0.0.1:{}/{}".format(PORT_RTMP, APP)
OUTPUT = "rtmp://{}:{}/{}/{}".format(RELAY_HOST, INTERNAL_RTMP_PORT, APP, KEY or "cookiertmps")
BRB_PATH = "/app/data/failover/brb.mp4"

LOW = max(1, int(os.getenv("LOW_BITRATE", "400")))
RESTORE = max(LOW, int(os.getenv("RESTORE_BITRATE", "400")))
GRACE = max(1, int(os.getenv("DROP_GRACE_SEC", "5")))
RECOVER = max(1, int(os.getenv("RECOVER_SEC", "3")))
TIMEOUT = max(1, int(os.getenv("CLOUD_BRB_TIMEOUT", "300")))
TARGET_RES = os.getenv("OBS_BRIDGE_RES", "1920x1080")
TARGET_FPS = max(1, int(os.getenv("OBS_BRIDGE_FPS", "30")))
TARGET_AUDIO_RATE = max(8000, int(os.getenv("BRB_AUDIO_RATE", "48000")))
LIVE_BUFFER_MS = min(3000, max(100, int(os.getenv("LIVE_BUFFER_MS", "500"))))
DEFAULT_FRAME_MS = max(1, round(1000 / TARGET_FPS))

AUDIO, VIDEO, SCRIPT = 8, 9, 18
MAX_PENDING_BYTES = 24 * 1024 * 1024
MAX_READ_CHUNKS = 32
AUDIO_WAIT_SEC = 4.5
SET_DATA_FRAME = b"\x02\x00\x0d@setDataFrame"
ON_META_DATA = b"\x02\x00\x0aonMetaData"

FF = ["ffmpeg", "-nostdin", "-hide_banner", "-loglevel", "warning"]
# Keep native AVCC straight through FLV (never apply h264_mp4toannexb to FLV/RTMP).
# Lean 500ms interleave ceiling + aac_seq_header_detect + no_duration_filesize keeps
# YouTube Live A/V headers valid and prevents multi-second burst stutters on Twitch.
READ_COPY = [
    "-map", "0:v:0", "-map", "0:a:0?", "-c", "copy",
    "-max_interleave_delta", "500000", "-flush_packets", "1",
    "-flvflags", "aac_seq_header_detect+no_duration_filesize+no_sequence_end", "-f", "flv",
]
LIVE_PROBE = [
    "-analyzeduration", "1000000", "-probesize", "2000000",
    "-rw_timeout", "15000000", "-rtmp_live", "live",
    "-rtmp_buffer", str(LIVE_BUFFER_MS),
]
PUB_PROBE = ["-analyzeduration", "500000", "-probesize", "1000000"]


def _drain_stderr(label, proc):
    """Log FFmpeg warnings/errors without blocking subprocess pipes."""
    stream = proc.stderr
    if not stream:
        return
    last_msg = None
    repeats = 0
    try:
        for raw in iter(stream.readline, b""):
            line = raw.decode("utf-8", errors="replace").strip()
            if not line:
                continue
            if len(line) > 400:
                line = line[:400] + "..."
            if line == last_msg:
                repeats += 1
                if repeats in (5, 25, 100):
                    log.warning("[%s] (x%d) %s", label, repeats + 1, line)
                continue
            last_msg = line
            repeats = 0
            log.warning("[%s] %s", label, line)
    except (OSError, ValueError):
        pass
    finally:
        try:
            stream.close()
        except OSError:
            pass


def _amf0_read_value(data, pos):
    if pos >= len(data):
        return None, len(data), False
    marker = data[pos]
    pos += 1
    if marker == 0x00:  # Number (IEEE-754 double BE)
        if pos + 8 > len(data):
            return None, pos, False
        return struct.unpack(">d", data[pos:pos + 8])[0], pos + 8, True
    if marker == 0x01:  # Boolean
        if pos + 1 > len(data):
            return None, pos, False
        return bool(data[pos]), pos + 1, True
    if marker == 0x02:  # String
        if pos + 2 > len(data):
            return None, pos, False
        slen = int.from_bytes(data[pos:pos + 2], "big")
        pos += 2
        if pos + slen > len(data):
            return None, pos, False
        return data[pos:pos + slen].decode("utf-8", errors="replace"), pos + slen, True
    if marker in (0x05, 0x06):  # Null / Undefined
        return None, pos, True
    if marker == 0x08:  # ECMA Array
        if pos + 4 > len(data):
            return None, pos, False
        pos += 4
        obj = {}
        while pos + 3 <= len(data):
            if data[pos:pos + 3] == b"\x00\x00\x09":
                return obj, pos + 3, True
            klen = int.from_bytes(data[pos:pos + 2], "big")
            pos += 2
            if pos + klen > len(data):
                return obj, pos, False
            key = data[pos:pos + klen].decode("utf-8", errors="replace")
            pos += klen
            val, pos, ok = _amf0_read_value(data, pos)
            if not ok:
                return obj, pos, False
            obj[key] = val
        return obj, pos, False
    if marker == 0x03:  # Object
        obj = {}
        while pos + 3 <= len(data):
            if data[pos:pos + 3] == b"\x00\x00\x09":
                return obj, pos + 3, True
            klen = int.from_bytes(data[pos:pos + 2], "big")
            pos += 2
            if pos + klen > len(data):
                return obj, pos, False
            key = data[pos:pos + klen].decode("utf-8", errors="replace")
            pos += klen
            val, pos, ok = _amf0_read_value(data, pos)
            if not ok:
                return obj, pos, False
            obj[key] = val
        return obj, pos, False
    if marker == 0x0A:  # Strict array
        if pos + 4 > len(data):
            return None, pos, False
        count = int.from_bytes(data[pos:pos + 4], "big")
        pos += 4
        if count > 256:
            return None, pos, False
        items = []
        for _ in range(count):
            val, pos, ok = _amf0_read_value(data, pos)
            if not ok:
                return items, pos, False
            items.append(val)
        return items, pos, True
    if marker == 0x0B:  # Date
        if pos + 10 > len(data):
            return None, pos, False
        return struct.unpack(">d", data[pos:pos + 8])[0], pos + 10, True
    if marker == 0x0C:  # Long string
        if pos + 4 > len(data):
            return None, pos, False
        slen = int.from_bytes(data[pos:pos + 4], "big")
        pos += 4
        if pos + slen > len(data):
            return None, pos, False
        return data[pos:pos + slen].decode("utf-8", errors="replace"), pos + slen, True
    return None, pos, False


def _amf0_encode_ecma(fields):
    out = bytearray(ON_META_DATA)
    out.append(0x08)
    out.extend(len(fields).to_bytes(4, "big"))
    for k, v in fields.items():
        kb = k.encode("utf-8")
        out.extend(len(kb).to_bytes(2, "big"))
        out.extend(kb)
        if isinstance(v, bool):
            out.append(0x01)
            out.append(1 if v else 0)
        elif isinstance(v, (int, float)):
            out.append(0x00)
            out.extend(struct.pack(">d", float(v)))
        elif isinstance(v, str):
            vb = v.encode("utf-8")
            out.append(0x02)
            out.extend(len(vb).to_bytes(2, "big"))
            out.extend(vb)
    out.extend(b"\x00\x00\x09")
    size = len(out)
    header = bytes([SCRIPT]) + size.to_bytes(3, "big") + b"\x00\x00\x00\x00\x00\x00\x00"
    return bytearray(header + out + (11 + size).to_bytes(4, "big"))


def parse_metadata_tag(tag):
    """Normalize an FLV onMetaData script tag and extract key stream fields."""
    if len(tag) < 15:
        return None, {}
    payload = bytes(tag[11:-4])
    if payload.startswith(SET_DATA_FRAME):
        payload = payload[len(SET_DATA_FRAME):]
    if not payload.startswith(ON_META_DATA):
        return None, {}
    info = {}
    clean_fields = {}
    parsed, _, ok = _amf0_read_value(payload, len(ON_META_DATA))
    if ok and isinstance(parsed, dict):
        for field in ("width", "height", "framerate", "audiosamplerate", "videodatarate", "audiodatarate"):
            val = parsed.get(field)
            if isinstance(val, (int, float)) and val > 0:
                info[field] = val
        # Strip file-only fields (duration/filesize) that break YouTube Live ingest.
        for k, v in parsed.items():
            if k in ("duration", "filesize", "fileSize"):
                continue
            if isinstance(v, (bool, int, float, str)):
                clean_fields[k] = v
    if clean_fields:
        return _amf0_encode_ecma(clean_fields), info
    size = len(payload)
    header = bytes([SCRIPT]) + size.to_bytes(3, "big") + b"\x00\x00\x00\x00\x00\x00\x00"
    normalized = bytearray(header + payload + (11 + size).to_bytes(4, "big"))
    return normalized, info


def local_get(path):
    conn = http.client.HTTPConnection("127.0.0.1", 8090, timeout=1.0)
    try:
        conn.request("GET", path)
        response = conn.getresponse()
        if response.status != 200:
            raise OSError("Nginx status %d" % response.status)
        return response.read()
    finally:
        conn.close()


def publishers():
    root = ET.fromstring(local_get("/stat"))
    found = {}
    for app in root.findall(".//application"):
        if app.findtext("name") != APP:
            continue
        for stream in app.findall("./live/stream"):
            name = stream.findtext("name", "")
            if KEY and name != KEY:
                continue
            bytes_text = stream.findtext("bytes_in")
            if bytes_text is None:
                continue
            for client in stream.findall("client"):
                if client.find("publishing") is not None:
                    id_text = client.findtext("id")
                    if id_text is not None:
                        found[name] = (int(id_text), int(bytes_text))
    return clock(), found


def drop_client(client_id):
    try:
        query = urlencode({"app": APP, "clientid": client_id})
        local_get("/control/drop/publisher?" + query)
    except (OSError, http.client.HTTPException):
        log.warning("Could not disconnect the old ingest client. Relay output is stopped.")


def stop(proc):
    if proc.poll() is None:
        if proc.stdout:
            proc.kill()
        elif proc.stdin:
            try:
                proc.stdin.close()
            except OSError:
                pass
        else:
            proc.terminate()
        try:
            proc.wait(timeout=0.5)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
    for pipe in (proc.stdin, proc.stdout):
        if pipe:
            try:
                pipe.close()
            except OSError:
                pass


class Reader:
    """One non-blocking FLV pipe per input source."""
    def __init__(self, label, source):
        self.label = label
        cmd = FF + source + READ_COPY + ["pipe:1"]
        self.proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        self.pipe = self.proc.stdout
        os.set_blocking(self.pipe.fileno(), False)
        self.stderr_thread = threading.Thread(target=_drain_stderr, args=(label, self.proc), daemon=True)
        self.stderr_thread.start()
        self.pending = bytearray()
        self.last_video = clock()
        self.frames = 0
        self.headers = {}
        self.metadata = None
        self.meta_info = {}
        self.have_header = False
        self.offset = 0
        self.audio_offset = 0
        self.audio_skipped = 0
        self.start_dts = 0
        self.audio_synced = False

    def packets(self):
        eof = False
        for _ in range(MAX_READ_CHUNKS):
            try:
                block = os.read(self.pipe.fileno(), 65536)
            except BlockingIOError:
                break
            if not block:
                eof = True
                break
            self.pending.extend(block)
            if len(block) < 65536:
                break

        buf = self.pending
        if not self.have_header:
            if len(buf) < 13:
                if eof:
                    raise EOFError
                return
            if buf[:4] != b"FLV\x01" or int.from_bytes(buf[5:9], "big") != 9:
                raise ValueError("bad FLV header")
            del buf[:13]
            self.have_header = True

        while len(buf) >= 11:
            size = int.from_bytes(buf[1:4], "big")
            if len(buf) < size + 15:
                break
            kind = buf[0]
            stamp = int.from_bytes(buf[4:7], "big") | (buf[7] << 24)
            tag = buf[:size + 15]
            del buf[:size + 15]

            if kind == SCRIPT:
                norm, info = parse_metadata_tag(tag)
                if norm is not None:
                    self.metadata = norm
                    if info:
                        self.meta_info = info
                continue
            if kind not in (AUDIO, VIDEO) or size < 2:
                continue
            if kind == VIDEO and (tag[11] & 15) != 7:
                raise ValueError("expected H.264 video (codec id %d)" % (tag[11] & 15))
            if kind == AUDIO and (tag[11] >> 4) != 10:
                raise ValueError("expected AAC audio (format %d)" % (tag[11] >> 4))

            if tag[12] == 0:
                # Reject empty/truncated sequence headers (e.g., 2-byte empty AAC config)
                # which cause YouTube Live to refuse starting the broadcast.
                if (kind == AUDIO and size < 4) or (kind == VIDEO and size < 11):
                    continue
                hdr = bytearray(tag)
                if kind == VIDEO and len(hdr) >= 16:
                    # FLV spec requires CompositionTime == 0 for AVC sequence headers.
                    hdr[13:16] = b"\x00\x00\x00"
                prev = self.headers.get(kind)
                self.headers[kind] = hdr
                if prev is not None and prev[11:] != hdr[11:]:
                    # Mid-stream SPS/PPS or AAC config update.
                    yield kind, stamp, bytearray(hdr), True
            elif tag[12] == 1 and kind in self.headers:
                if kind == VIDEO:
                    self.frames += 1
                    self.last_video = clock()
                yield kind, stamp, bytearray(tag), False

        if eof:
            raise EOFError


class Publisher:
    """Single persistent RTMP output connection across LIVE <-> BRB switches."""
    def __init__(self, audio, frame_ms=DEFAULT_FRAME_MS, metadata=None):
        # Preserve sanitized onMetaData and explicitly map audio so YouTube Live
        # receives real codec/bitrate/sample-rate metadata + valid AAC sequence header
        # right at connection start without duration/filesize headers.
        audio_map = ["-map", "0:a:0"] if audio else []
        pub_copy = [
            "-map", "0:v:0", *audio_map, "-c", "copy",
            "-max_interleave_delta", "500000", "-flush_packets", "1",
            "-flvflags", "aac_seq_header_detect+no_duration_filesize+no_sequence_end",
            "-f", "flv",
        ]
        cmd = (
            FF + PUB_PROBE + ["-f", "live_flv", "-i", "pipe:0"]
            + pub_copy + ["-rw_timeout", "15000000", OUTPUT]
        )
        self.proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stderr=subprocess.PIPE)
        self.pipe = self.proc.stdin
        os.set_blocking(self.pipe.fileno(), False)
        self.stderr_thread = threading.Thread(target=_drain_stderr, args=("publisher", self.proc), daemon=True)
        self.stderr_thread.start()
        self.audio = audio
        self.frame_ms = max(1, frame_ms)
        self.pending = bytearray(b"FLV\x01" + bytes([5 if audio else 1]) + b"\x00\x00\x00\x09\x00\x00\x00\x00")
        if metadata:
            self.pending.extend(metadata)
        self.last_write = clock()
        self.last = {VIDEO: -1, AUDIO: -1}
        self.max_pts = None
        self.source = None
        self.rebases = 0

    def queue(self, tag, stamp):
        stamp = max(0, int(stamp))
        # FLV uses 24-bit lower timestamp then 8-bit extended high byte.
        tag[4:7] = (stamp & 0xFFFFFF).to_bytes(3, "big")
        tag[7] = (stamp >> 24) & 0xFF
        if not self.pending:
            self.last_write = clock()
        self.pending.extend(tag)

    def send(self, reader, kind, stamp, tag, is_config=False):
        if kind == AUDIO and not self.audio:
            return
        if is_config:
            if self.source is reader:
                target_ts = max(0, self.last[kind] + 1)
                self.queue(tag, target_ts)
            return

        cts = int.from_bytes(tag[13:16], "big", signed=True) if kind == VIDEO else 0
        if cts < -10000 or cts > 10000:
            cts = 0

        if self.source is not reader:
            if kind != VIDEO or (tag[11] >> 4) != 1:
                return
            self.source = reader
            start = 0
            if self.max_pts is not None:
                # Account for any in-flight B-frame display time from the prior source.
                start = max(
                    self.last[VIDEO] + self.frame_ms,
                    self.last[AUDIO] + 1,
                    self.max_pts + self.frame_ms - cts,
                )
            reader.offset = start - stamp
            reader.audio_offset = 0
            reader.audio_skipped = 0
            reader.start_dts = start
            reader.audio_synced = False
            for track in (VIDEO, AUDIO):
                if track in reader.headers and (track == VIDEO or self.audio):
                    self.queue(bytearray(reader.headers[track]), start)
            dts = start
            self.last[VIDEO] = dts
            pts = dts + cts
            self.max_pts = pts if self.max_pts is None else max(self.max_pts, pts)
            self.queue(tag, dts)
            return

        raw_dts = reader.offset + stamp + (reader.audio_offset if kind == AUDIO else 0)
        if kind == AUDIO and not reader.audio_synced:
            # Trim only tiny pre-keyframe overlap (<=150ms); align immediately if audio
            # trails further behind so YouTube Live always receives continuous AAC from t=0.
            gap = reader.start_dts - raw_dts
            if gap > 0:
                if gap <= 150 and reader.audio_skipped < 8:
                    reader.audio_skipped += 1
                    return
                reader.audio_offset = reader.start_dts - (reader.offset + stamp)
                raw_dts = reader.start_dts
                log.info("Aligned audio timebase (%+dms) for continuous A/V output.",
                         reader.audio_offset)
            reader.audio_synced = True

        # Rebase cleanly if an encoder or loop resets/jumps timestamps wildly.
        if self.last[kind] >= 0:
            delta = raw_dts - self.last[kind]
            if delta < -2000 or delta > 5000:
                new_base = max(self.last[VIDEO] + self.frame_ms, self.last[AUDIO] + 21)
                if kind == AUDIO:
                    reader.audio_offset = new_base - (reader.offset + stamp)
                else:
                    reader.offset = new_base - stamp
                raw_dts = new_base
                self.rebases += 1
                log.warning("Timestamp discontinuity (%+dms on %s); rebased timeline.",
                            delta, "video" if kind == VIDEO else "audio")

        dts = max(self.last[kind] + 1, raw_dts)
        self.last[kind] = dts
        if kind == VIDEO:
            pts = dts + cts
            self.max_pts = pts if self.max_pts is None else max(self.max_pts, pts)
        self.queue(tag, dts)

    def flush(self):
        while self.pending:
            try:
                n = os.write(self.pipe.fileno(), self.pending)
            except BlockingIOError:
                return
            if n <= 0:
                return
            del self.pending[:n]
            self.last_write = clock()


class Controller:
    def __init__(self, pool):
        self.pool = pool
        self.running = True
        self.state = "IDLE"
        self.live = self.brb = self.output = None
        self.name = self.client = self.blocked = None
        self.sample = self.low_since = self.good_since = self.deadline = None
        self.wait_audio_since = None
        self.retry_live = self.retry_brb = self.retry_output = 0
        self.rate = 0
        self.observed = 0
        self.ready = False
        self.force_end = False
        self.meta_checked = False
        self.last_heartbeat = 0
        self.last_brb_log = 0

    def close(self, role):
        worker = getattr(self, role)
        if worker:
            setattr(self, role, None)
            stop(worker.proc)
        if role == "live":
            self.good_since = self.sample = self.wait_audio_since = None
            self.rate = 0

    def finish(self, reason=None):
        # Close downstream relay FIRST so viewers disconnect right at timeout.
        self.close("output")
        if reason and self.client is not None:
            self.blocked = self.client
            self.pool.submit(drop_client, self.client)
        self.close("brb")
        self.close("live")
        self.state = "IDLE"
        self.name = self.client = self.low_since = self.deadline = None
        self.meta_checked = False
        if reason:
            log.info("%s. Output closed. STANDBY for a new publisher.", reason)

    def _check_metadata(self, reader):
        if self.meta_checked or not reader.meta_info:
            return
        self.meta_checked = True
        info = reader.meta_info
        w = int(info.get("width", 0))
        h = int(info.get("height", 0))
        fps = info.get("framerate", 0)
        ar = int(info.get("audiosamplerate", 0))
        desc = []
        mismatches = []
        if w and h:
            res = "%dx%d" % (w, h)
            desc.append(res)
            if res != TARGET_RES:
                mismatches.append("res %s != %s" % (res, TARGET_RES))
        if fps:
            rfps = round(fps)
            desc.append("%.2ffps" % fps)
            if abs(rfps - TARGET_FPS) >= 2:
                mismatches.append("fps %d != %d" % (rfps, TARGET_FPS))
        if ar:
            desc.append("%dHz" % ar)
            if ar != TARGET_AUDIO_RATE:
                mismatches.append("audio %dHz != %dHz" % (ar, TARGET_AUDIO_RATE))
        if desc:
            log.info("Desktop stream detected: %s", ", ".join(desc))
        if mismatches:
            log.warning("OBS vs BRB mismatch (%s). Update Menu 8 -> Option 4 for seamless transitions.",
                        "; ".join(mismatches))

    def _frame_ms(self, reader):
        fps = reader.meta_info.get("framerate", 0)
        if 15 <= fps <= 120:
            return max(1, round(1000 / fps))
        return DEFAULT_FRAME_MS

    def observe(self, now, found):
        self.observed = now
        if self.blocked is not None and self.blocked not in {v[0] for v in found.values()}:
            self.blocked = None
        if self.state == "IDLE" and self.name not in found:
            self.name = next((k for k, v in found.items() if v[0] != self.blocked), None)
        entry = found.get(self.name)
        if not entry or entry[0] == self.blocked:
            self.client = None
            self.close("live")
            if self.state == "LIVE" and self.low_since is None:
                self.low_since = now
            return
        client, total = entry
        if client != self.client or (self.sample and total < self.sample[1]):
            self.close("live")
            self.client = client
            self.retry_live = 0
        if not self.live and now >= self.retry_live:
            self.live = Reader("live-reader", LIVE_PROBE + ["-i", INPUT + "/" + self.name])
            self.retry_live = now + 0.5
        frames = self.live.frames if self.live else 0
        prev = self.sample
        self.sample = (now, total, frames)
        if not prev:
            if self.state == "LIVE" and self.low_since is None:
                self.low_since = now
            return
        start, before, previous_frames = prev
        self.rate = (total - before) * 8 / (1000 * max(0.01, now - start))
        video = frames > previous_frames
        if self.state == "LIVE":
            if video and self.rate >= LOW:
                self.low_since = None
            elif self.low_since is None:
                self.low_since = start
        elif self.state == "BRB":
            if video and self.rate >= RESTORE:
                if self.good_since is None:
                    self.good_since = max(start, self.deadline - TIMEOUT)
            else:
                self.good_since = None

    def check(self, now):
        if self.force_end:
            self.force_end = False
            if self.state == "BRB":
                self.finish("BRB ended by operator")
                return
        if self.deadline is not None and now >= self.deadline:
            self.finish("BRB timeout (%ds)" % TIMEOUT)
            return
        if self.state == "LIVE" and self.low_since is not None:
            grace = GRACE if self.client is not None else min(3, GRACE)
            through = self.observed if self.client is not None else now
            if through - self.low_since >= grace - 0.001:
                self.state = "BRB"
                self.deadline = now + TIMEOUT
                self.good_since = None
                self.last_brb_log = now
                log.info("BRB | missing video or low input (%.0f kbps). Timeout in %ds.", self.rate, TIMEOUT)
        if self.state == "BRB":
            if not self.brb and now >= self.retry_brb:
                self.brb = Reader("brb-reader", ["-re", "-fflags", "+genpts", "-stream_loop", "-1", "-i", BRB_PATH])
                self.retry_brb = now + 1
            if self.deadline is not None and now - self.last_brb_log >= 30:
                self.last_brb_log = now
                rem = max(0, int(self.deadline - now))
                log.info("BRB active | input=%.0f kbps | timeout in %ds.", self.rate, rem)
        elif self.state == "LIVE" and now - self.last_heartbeat >= 60:
            self.last_heartbeat = now
            qlen = len(self.output.pending) if self.output else 0
            rebases = self.output.rebases if self.output else 0
            lframes = self.live.frames if self.live else 0
            log.info("LIVE heartbeat | bitrate=%.0f kbps | frames=%d | queue=%dB | rebases=%d",
                     self.rate, lframes, qlen, rebases)
        if self.output:
            p = self.output
            if (p.proc.poll() is not None or len(p.pending) > MAX_PENDING_BYTES or
                    (p.pending and now - p.last_write > 15)):
                log.warning("Relay output stopped or stalled (queue=%dB). Retrying on a keyframe.",
                            len(p.pending))
                self.close("output")
                self.retry_output = now + 1
        for role in ("live", "brb"):
            reader = getattr(self, role)
            if reader and now - reader.last_video > 12:
                log.warning("No %s video for 12s. Reopening reader.", role)
                self.close(role)

    def packet(self, reader, kind, stamp, tag, is_config=False):
        now = clock()
        if self.deadline is not None and now >= self.deadline:
            return
        keyframe = kind == VIDEO and not is_config and (tag[11] >> 4) == 1
        if reader is self.live:
            if self.state == "IDLE":
                if not keyframe or self.rate < LOW:
                    return
                if AUDIO not in reader.headers:
                    if self.wait_audio_since is None:
                        self.wait_audio_since = now
                        return
                    if now - self.wait_audio_since < AUDIO_WAIT_SEC:
                        return
                    log.warning("No AAC audio header after %.1fs; starting video-only output.", AUDIO_WAIT_SEC)
                self.wait_audio_since = None
                self.state = "LIVE"
                self.low_since = None
                self.last_heartbeat = now
                self._check_metadata(reader)
                log.info("LIVE | desktop video detected (%.0f kbps).", self.rate)
            elif self.state == "BRB":
                if not keyframe or self.good_since is None or not self.sample:
                    return
                if now - self.sample[0] > 2.5 or self.sample[0] - self.good_since + 0.001 < RECOVER:
                    return
                self.state = "LIVE"
                self.deadline = self.low_since = self.good_since = None
                self.last_heartbeat = now
                self.close("brb")
                self._check_metadata(reader)
                log.info("LIVE | desktop restored (%.0f kbps).", self.rate)
        elif self.state != "BRB":
            return

        if not self.output:
            if not keyframe or now < self.retry_output:
                return
            has_audio = AUDIO in reader.headers
            self.output = Publisher(
                has_audio,
                frame_ms=self._frame_ms(reader),
                metadata=reader.metadata,
            )
            log.info("Starting relay publisher (audio=%s, meta=%s).",
                     "yes" if has_audio else "no", "yes" if reader.metadata else "no")
        self.output.send(reader, kind, stamp, tag, is_config=is_config)

    def pump(self):
        sources = {r.pipe: r for r in (self.live, self.brb) if r}
        out = self.output
        writers = [out.pipe] if out and out.pending else []
        if not sources and not writers:
            time.sleep(0.01)
            return
        readable, writable, _ = select.select(list(sources), writers, [], 0.005)
        if writable and self.output:
            try:
                self.output.flush()
            except (BrokenPipeError, OSError):
                log.warning("Relay closed the output connection.")
                self.close("output")
                self.retry_output = clock() + 1
        for pipe in readable:
            reader = sources[pipe]
            if reader not in (self.live, self.brb):
                continue
            try:
                for packet in reader.packets():
                    self.packet(reader, *packet)
            except (EOFError, ValueError, OSError) as exc:
                role = "live" if reader is self.live else "brb"
                log.warning("%s reader ended (%s).", role, str(exc) or "EOF")
                self.close(role)
                if role == "live" and self.state == "LIVE" and self.low_since is None:
                    self.low_since = clock()
        if self.output and self.output.pending:
            try:
                self.output.flush()
            except (BrokenPipeError, OSError):
                log.warning("Relay closed the output connection.")
                self.close("output")
                self.retry_output = clock() + 1

    def run(self, nginx):
        pending = None
        next_poll = errors = 0
        while self.running:
            if nginx and nginx.poll() is not None:
                raise RuntimeError("Ingest Nginx stopped")
            self.check(clock())
            if pending and pending.done():
                try:
                    sample = pending.result()
                except (OSError, http.client.HTTPException, ET.ParseError, ValueError, TypeError):
                    errors += 1
                    self.good_since = self.sample = None
                    self.rate = 0
                    if errors == 1:
                        log.warning("Nginx telemetry unavailable. Waiting for fresh samples.")
                    if errors >= 10:
                        raise RuntimeError("Ingest telemetry unavailable for 10 polls")
                else:
                    errors = 0
                    self.observe(*sample)
                    if not self.ready:
                        self.ready = True
                        if nginx:
                            with open("/tmp/failover.ready", "w") as marker:
                                marker.write(str(os.getpid()))
                        log.info("STANDBY ready | low=%d/%ds restore=%d/%ds timeout=%ds buf=%dms",
                                 LOW, GRACE, RESTORE, RECOVER, TIMEOUT, LIVE_BUFFER_MS)
                pending = None
            if not pending and clock() >= next_poll:
                next_poll = clock() + 1
                pending = self.pool.submit(publishers)
            self.pump()


def main(start_nginx=True):
    if not os.path.getsize(BRB_PATH):
        raise RuntimeError("Missing prepared BRB video")
    with ThreadPoolExecutor(max_workers=2) as pool:
        controller = Controller(pool)

        def shutdown(signum, frame):
            controller.running = False

        def end_brb(signum, frame):
            controller.force_end = True

        signal.signal(signal.SIGUSR1, end_brb)
        signal.signal(signal.SIGINT, shutdown)
        signal.signal(signal.SIGTERM, shutdown)
        nginx = subprocess.Popen(["nginx", "-g", "daemon off;"]) if start_nginx else None
        try:
            controller.run(nginx)
        finally:
            controller.finish()
            if nginx:
                stop(nginx)


if __name__ == "__main__":
    main()
CONTROLLER_PY_EOF

    cat << 'ENTRYPOINT_EOF' > "$BRIDGE_DIR/entrypoint.sh"
#!/bin/bash
set -euo pipefail
rm -f /tmp/failover.ready

# Only this directory belongs to the protection bridge.
CACHE=/app/data/failover
mkdir -p "$CACHE"
BRB="$CACHE/brb.mp4"
STAMP="$CACHE/signature"
RAW=/tmp/brb-input
TEMP="$CACHE/preparing.mp4"
RES="${OBS_BRIDGE_RES:-1920x1080}"
FPS="${OBS_BRIDGE_FPS:-30}"
RATE="${BRB_AUDIO_RATE:-48000}"
SOURCE="${BRB_VIDEO_URL:-}"
trap 'rm -f "$RAW" "$TEMP"' EXIT

validate_clip() {
    local tracks
    [ -s "$1" ] || return 1
    tracks=$(ffprobe -v error -show_entries stream=codec_name -of csv=p=0 "$1") || return 1
    grep -qx h264 <<< "$tracks" && grep -qx aac <<< "$tracks" || return 1
    ffmpeg -nostdin -hide_banner -v error -xerror -i "$1" -t 1 \
        -map 0:v:0 -map 0:a:0 -f null -
}

python3 /opt/failover-bridge/setup_nginx.py
python3 -m py_compile /opt/failover-bridge/failover_controller.py
nginx -t
if [[ "$SOURCE" == "local" ]]; then
    RAW_INPUT=/app/data/brb.mp4
    [ -s "$RAW_INPUT" ] || { echo "Missing local video. Put brb.mp4 in ./data/" >&2; exit 1; }
    ID=$(sha256sum "$RAW_INPUT")
elif [[ "$SOURCE" == https://* || "$SOURCE" == http://* ]]; then
    RAW_INPUT="$RAW"
    ID="$SOURCE"
else
    echo "Set a direct HTTP(S) BRB video URL or choose local in menu 8." >&2
    exit 1
fi
SIG=$(printf '%s\n' "$ID" "$RES" "$FPS" "$RATE" "v6" | sha256sum)
if [ "$(cat "$STAMP" 2>/dev/null || true)" != "$SIG" ] || ! validate_clip "$BRB"; then
    if [[ "$RAW_INPUT" == "$RAW" ]]; then
        echo "[FAILOVER] Downloading BRB video..."
        curl -fsSL --proto '=https,http' --proto-redir '=https,http' --retry 2 \
            --connect-timeout 15 --max-time 120 -o "$RAW" -- "$SOURCE"
    fi
    echo "[FAILOVER] Preparing ${RES} ${FPS} fps H.264 and ${RATE} Hz AAC-LC..."
    DURATION=$(ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 "$RAW_INPUT" | head -n 1 | tr -d ',\r ')
    if ! [[ "$DURATION" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
        DURATION=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$RAW_INPUT" | head -n 1 | tr -d ',\r ')
    fi
    [[ "$DURATION" =~ ^[0-9]+([.][0-9]+)?$ ]] || { echo "Cannot determine BRB duration." >&2; exit 1; }
    AUDIO=(-map 0:v:0 -map 0:a:0 -af "aresample=async=1:first_pts=0,apad")
    if [ -z "$(ffprobe -v error -select_streams a:0 -show_entries stream=index -of csv=p=0 "$RAW_INPUT")" ]; then
        AUDIO=(-f lavfi -i "anullsrc=channel_layout=stereo:sample_rate=$RATE" -map 0:v:0 -map 1:a:0)
    fi
    W=${RES%x*}
    H=${RES#*x}
    GOP=$((10#$FPS * 2))
    # Zero B-frames (-bf 0) + closed GOP + strict CFR + AAC-LC prevents reorder/audio issues on YouTube & Twitch.
    ffmpeg -nostdin -y -hide_banner -loglevel error -xerror -i "$RAW_INPUT" "${AUDIO[@]}" \
        -vf "scale=$W:$H:force_original_aspect_ratio=decrease,pad=$W:$H:(ow-iw)/2:(oh-ih)/2,setsar=1,fps=$FPS" \
        -fps_mode cfr -r "$FPS" \
        -c:v libx264 -preset veryfast -profile:v main -pix_fmt yuv420p -bf 0 \
        -x264-params repeat-headers=1:open-gop=0:scenecut=0 \
        -flags +cgop -b:v 2500k -maxrate 2500k -bufsize 5000k -g "$GOP" -keyint_min "$GOP" -sc_threshold 0 \
        -c:a aac -profile:a aac_low -ar "$RATE" -ac 2 -b:a 128k -t "$DURATION" -movflags +faststart "$TEMP"
    validate_clip "$TEMP" || { echo "BRB validation failed" >&2; exit 1; }
    mv -f "$TEMP" "$BRB"
    printf '%s\n' "$SIG" > "$STAMP"
    rm -f "$RAW"
fi
echo "[FAILOVER] BRB video verified."
if [ "${1:-}" == prepare ]; then
    exit 0
fi
exec python3 /opt/failover-bridge/failover_controller.py
ENTRYPOINT_EOF

    chmod +x "$BRIDGE_DIR/entrypoint.sh" "$BRIDGE_DIR/setup_nginx.py" "$BRIDGE_DIR/failover_controller.py"
}

# Updating an existing protected installation must never rebuild, stop, or rebind
# cookie-rtmps. The original full installer can also call this after starting it.
apply_protection_bridge() {
    local bridge=cookie-rtmps-failover previous="" old_running="" new_id=""
    local ff_hash old_hash host=127.0.0.1 opt relay_settings
    local -a net_args=(--network host) bridge_args
    if [ "$NOALBS_ENABLED" != true ]; then
        echo "Enable Disconnection Protection first. No services changed."
        return 1
    fi
    if ! command -v docker >/dev/null || ! command -v python3 >/dev/null; then
        echo "Docker and Python 3 are required."
        return 1
    fi
    if ! docker port cookie-rtmps 1935/tcp 2>/dev/null | grep -Fxq "127.0.0.1:${INTERNAL_RTMP_PORT}"; then
        echo "The existing relay must already be running on 127.0.0.1:${INTERNAL_RTMP_PORT} in protected mode."
        echo "A public-only relay needs the original protected installation layout. No services changed."
        return 1
    fi
    relay_settings=$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' cookie-rtmps) || return 1
    if ! grep -Fxq "APP_NAME=$APP_NAME" <<< "$relay_settings" || ! grep -Fxq "OBS_KEY=$OBS_KEY" <<< "$relay_settings"; then
        echo "The configured OBS app or key differs from the running relay. No services changed."
        return 1
    fi
    if ! python3 -c 'import socket,sys; socket.create_connection(("127.0.0.1", int(sys.argv[1])), 2).close()' "$INTERNAL_RTMP_PORT"; then
        echo "Internal relay unavailable. No services changed."
        return 1
    fi
    for opt in LOW_BITRATE RESTORE_BITRATE DROP_GRACE_SEC RECOVER_SEC CLOUD_BRB_TIMEOUT OBS_BRIDGE_FPS BRB_AUDIO_RATE LIVE_BUFFER_MS; do
        if ! [[ "${!opt}" =~ ^[0-9]+$ ]] || ! [ "${!opt}" -gt 0 ]; then
            echo "$opt must be a positive integer. Review menu 8."
            return 1
        fi
    done
    if [ "$RESTORE_BITRATE" -lt "$LOW_BITRATE" ] || [ "$PORT_RTMP" = "$INTERNAL_RTMP_PORT" ] ||
       [ "$PORT_RTMP" = 8090 ] || [ "$APP_NAME" = vertical ]; then
        echo "Check restore >= low, a distinct public port, and a primary app other than vertical."
        return 1
    fi
    if [ "$LIVE_BUFFER_MS" -lt 100 ] || [ "$LIVE_BUFFER_MS" -gt 3000 ]; then
        echo "LIVE_BUFFER_MS must be between 100 and 3000 ms. Review menu 8 -> Option 4."
        return 1
    fi
    if [ "$CLOUD_BRB_TIMEOUT" -le "$RECOVER_SEC" ]; then
        echo "Warning: this timeout can expire before recovery completes."
    fi
    mkdir -p "$SCRIPT_DIR/data" || return 1
    generate_ffmpeg_failover_bridge || return 1
    ff_hash=$(compute_build_hash "$SCRIPT_DIR/failover-bridge")
    old_hash=$(docker image inspect -f '{{index .Config.Labels "cookie.failover.hash"}}' "$bridge" 2>/dev/null || true)
    if [ "${FORCE_REBUILD:-0}" = 1 ] || [ "${FRESH_FAILOVER_BUILD:-0}" = 1 ] || [ -z "$ff_hash" ] || [ "$ff_hash" != "$old_hash" ]; then
        local fresh_ts="0"
        [ "${FRESH_FAILOVER_BUILD:-0}" = 1 ] && fresh_ts="$(date +%s)"
        run_docker_build --label "cookie.failover.hash=$ff_hash" \
            --build-arg "FAILOVER_FRESH_TS=$fresh_ts" \
            -t "$bridge" "$SCRIPT_DIR/failover-bridge" || return 1
    fi
    if [ "$(uname -s)" != Linux ]; then
        net_args=(-p "${PORT_RTMP}:${PORT_RTMP}" --add-host=host.docker.internal:host-gateway)
        host=host.docker.internal
    fi
    bridge_args=(
        --init --security-opt no-new-privileges:true
        -e "PORT_RTMP=$PORT_RTMP" -e "APP_NAME=$APP_NAME" -e "OBS_KEY=$OBS_KEY"
        -e "ACCEPTED_IP=$ACCEPTED_IP" -e "CHUNK_SIZE=$CHUNK_SIZE"
        -e "INTERNAL_RTMP_PORT=$INTERNAL_RTMP_PORT" -e "RELAY_HOST=$host"
        -e "LOW_BITRATE=$LOW_BITRATE" -e "RESTORE_BITRATE=$RESTORE_BITRATE"
        -e "DROP_GRACE_SEC=$DROP_GRACE_SEC" -e "RECOVER_SEC=$RECOVER_SEC"
        -e "BRB_VIDEO_URL=$BRB_VIDEO_URL" -e "CLOUD_BRB_TIMEOUT=$CLOUD_BRB_TIMEOUT"
        -e "OBS_BRIDGE_RES=$OBS_BRIDGE_RES" -e "OBS_BRIDGE_FPS=$OBS_BRIDGE_FPS"
        -e "BRB_AUDIO_RATE=$BRB_AUDIO_RATE" -e "LIVE_BUFFER_MS=$LIVE_BUFFER_MS" -v "$SCRIPT_DIR/data:/app/data"
    )
    echo "Checking the bridge configuration and preparing the BRB video before switching..."
    if ! docker run --rm "${bridge_args[@]}" "$bridge" prepare; then
        echo "Protection setup failed. Check the video source and settings. Existing containers were left in place."
        return 1
    fi

    if old_running=$(docker container inspect -f '{{.State.Running}}' "$bridge" 2>/dev/null); then
        previous="${bridge}-previous-$$"
        docker rename "$bridge" "$previous" || return 1
        if [ "$old_running" = true ] && ! docker stop "$previous" >/dev/null; then
            docker rename "$previous" "$bridge"
            return 1
        fi
    fi
    if new_id=$(docker create --name "$bridge" "${net_args[@]}" --restart unless-stopped \
            --log-opt max-size=10m --log-opt max-file=3 "${bridge_args[@]}" "$bridge") &&
       docker start "$new_id" >/dev/null; then
        for _ in $(seq 1 60); do
            if docker exec "$new_id" test -f /tmp/failover.ready 2>/dev/null &&
               docker exec "$new_id" curl -fsS --max-time 2 http://127.0.0.1:8090/stat >/dev/null 2>&1 &&
               python3 -c 'import socket,sys; socket.create_connection(("127.0.0.1", int(sys.argv[1])), 1).close()' "$PORT_RTMP" 2>/dev/null; then
                [ -z "$previous" ] || docker rm "$previous" >/dev/null
                echo "Protection ready on port $PORT_RTMP. BRB timeout ${CLOUD_BRB_TIMEOUT}s."
                return 0
            fi
            sleep 1
        done
    fi
    echo "The new protection bridge did not become ready."
    if [ -n "$new_id" ]; then
        docker logs --tail 15 "$new_id" 2>&1
        docker rm -f "$new_id" >/dev/null 2>&1 || true
    fi
    if [ -n "$previous" ]; then
        docker rename "$previous" "$bridge" || return 1
        if [ "$old_running" = true ]; then
            echo "Restarting the previous protection container..."
            docker start "$bridge"
        fi
    fi
    return 1
}

run_full_integration_tests() {
    echo ""
    echo -e "${GREEN}=================================================${NC}"
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -e "${GREEN}  CookieRTMPS & Disconnection Protection Test    ${NC}"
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

    local RUNNING_NGINX_VER
    RUNNING_NGINX_VER=$(docker exec cookie-rtmps nginx -v 2>&1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -n 1 || true)
    if [ "$RUNNING_NGINX_VER" == "${NGINX_TARGET_VERSION:-1.30.9}" ]; then
        record_pass "Nginx version inside 'cookie-rtmps' verified: ${RUNNING_NGINX_VER} (stable)."
    else
        record_warn "Nginx version inside 'cookie-rtmps' is '${RUNNING_NGINX_VER:-unknown}' (expected ${NGINX_TARGET_VERSION:-1.30.9})."
    fi

    if docker exec cookie-rtmps pgrep -f "gunicorn" >/dev/null 2>&1; then
        record_pass "Gunicorn stream validator service is active inside 'cookie-rtmps'."
    else
        record_warn "Gunicorn stream validator process not active inside 'cookie-rtmps'."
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
        [ "$NOALBS_ENABLED" == "true" ] && TARGET_NGINX_CONTAINER="cookie-rtmps-failover"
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

    # 3. Disconnection Protection System Verification
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -e "${CYAN}--- 3. Disconnection Protection System Checks ---${NC}"
        if docker ps --format '{{.Names}}' | grep -qx "cookie-rtmps-failover"; then
            record_pass "Container 'cookie-rtmps-failover' is running."
        else
            record_fail "Container 'cookie-rtmps-failover' is NOT running."
        fi

        if docker port cookie-rtmps 1935/tcp 2>/dev/null | grep -Fxq "127.0.0.1:${INTERNAL_RTMP_PORT}"; then
            record_pass "Relay 'cookie-rtmps' is bound internally on 127.0.0.1:${INTERNAL_RTMP_PORT} (protected mode)."
        else
            record_fail "Relay 'cookie-rtmps' is not bound exclusively to 127.0.0.1:${INTERNAL_RTMP_PORT}."
        fi

        if docker exec cookie-rtmps-failover nginx -t >/dev/null 2>&1; then
            record_pass "Nginx-RTMP ingest config inside 'cookie-rtmps-failover' is valid."
        else
            record_fail "Nginx-RTMP ingest config syntax check failed inside 'cookie-rtmps-failover'."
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

        if docker exec cookie-rtmps-failover python3 -c "
import os, socket
host = os.environ.get('RELAY_HOST', '127.0.0.1')
port = int(os.environ.get('INTERNAL_RTMP_PORT', '19359'))
s = socket.create_connection((host, port), 2)
s.sendall(b'\x03' + b'\x00' * 1536)
assert s.recv(1) == b'\x03'
s.close()
" 2>/dev/null; then
            record_pass "Failover bridge completed RTMP handshake to internal relay (${INTERNAL_RTMP_PORT})."
        else
            record_fail "Failover bridge could not complete RTMP handshake to internal relay (${INTERNAL_RTMP_PORT})."
        fi

        if [ -n "$OBS_KEY" ]; then
            local AUTH_HTTP_CODE AUTH_DENY_CODE
            AUTH_HTTP_CODE=$(docker exec cookie-rtmps-failover curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:8090/auth?name=${OBS_KEY}" 2>/dev/null || echo "000")
            AUTH_DENY_CODE=$(docker exec cookie-rtmps-failover curl -s -o /dev/null -w "%{http_code}" "http://127.0.0.1:8090/auth?name=__invalid_probe_key__" 2>/dev/null || echo "000")
            if [ "$AUTH_HTTP_CODE" == "200" ] && [ "$AUTH_DENY_CODE" == "403" ]; then
                record_pass "Stream key /auth endpoint verified (HTTP 200 valid, HTTP 403 rejected)."
            else
                record_fail "Stream key /auth endpoint check failed (valid=${AUTH_HTTP_CODE}, invalid=${AUTH_DENY_CODE})."
            fi
        fi

        if docker exec cookie-rtmps-failover test -f /tmp/failover.ready 2>/dev/null &&
           docker exec cookie-rtmps-failover pgrep -f failover_controller.py >/dev/null 2>&1; then
            record_pass "Zero-transcode failover watchdog (failover_controller.py) is active and ready."
        else
            record_fail "Failover watchdog is not running or not ready in 'cookie-rtmps-failover'."
        fi

        if docker exec cookie-rtmps-failover grep -Fq "interleave off;" /etc/nginx/nginx.conf 2>/dev/null &&
           docker exec cookie-rtmps-failover grep -Fq "so_keepalive=" /etc/nginx/nginx.conf 2>/dev/null &&
           docker exec cookie-rtmps-failover grep -Fq "aac_seq_header_detect+no_duration_filesize+no_sequence_end" /opt/failover-bridge/failover_controller.py 2>/dev/null &&
           ! docker exec cookie-rtmps-failover grep -Fq "map_metadata" /opt/failover-bridge/failover_controller.py 2>/dev/null; then
            record_pass "Low-jitter ingest, onMetaData pass-through & YouTube/Twitch AAC/FLV config verified."
        else
            record_fail "Failover bridge is missing updated YouTube/low-jitter config (rebuild via Menu 8 -> Option 8)."
        fi

        local BRIDGE_ENV
        BRIDGE_ENV=$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' cookie-rtmps-failover 2>/dev/null || true)
        if grep -Fxq "LOW_BITRATE=${LOW_BITRATE}" <<< "$BRIDGE_ENV" &&
           grep -Fxq "RESTORE_BITRATE=${RESTORE_BITRATE}" <<< "$BRIDGE_ENV" &&
           grep -Fxq "DROP_GRACE_SEC=${DROP_GRACE_SEC}" <<< "$BRIDGE_ENV" &&
           grep -Fxq "RECOVER_SEC=${RECOVER_SEC}" <<< "$BRIDGE_ENV" &&
           grep -Fxq "CLOUD_BRB_TIMEOUT=${CLOUD_BRB_TIMEOUT}" <<< "$BRIDGE_ENV" &&
           grep -Fxq "LIVE_BUFFER_MS=${LIVE_BUFFER_MS}" <<< "$BRIDGE_ENV"; then
            record_pass "Protection thresholds & timeout synced (drop <${LOW_BITRATE}k/${DROP_GRACE_SEC}s, restore >=${RESTORE_BITRATE}k/${RECOVER_SEC}s, timeout ${CLOUD_BRB_TIMEOUT}s, buf ${LIVE_BUFFER_MS}ms)."
        else
            record_warn "Running failover container settings differ from saved config (apply via Menu 8 -> Option 8)."
        fi

        if docker exec cookie-rtmps-failover curl -fsS http://127.0.0.1:8090/stat >/dev/null 2>&1; then
            record_pass "Local Nginx-RTMP /stat endpoint is serving XML telemetry."
        else
            record_fail "Local Nginx-RTMP /stat endpoint failed."
        fi

        local BRB_CODECS BRB_META
        BRB_CODECS=$(docker exec cookie-rtmps-failover ffprobe -v error -show_entries stream=codec_type,codec_name -of csv=p=0 /app/data/failover/brb.mp4 2>/dev/null | tr '\n' ' ')
        BRB_META=$(docker exec cookie-rtmps-failover ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 /app/data/failover/brb.mp4 2>/dev/null | tr -d '\r\n ')
        if echo "$BRB_CODECS" | grep -q "h264" && echo "$BRB_CODECS" | grep -q "aac"; then
            record_pass "Prepared BRB MP4 verified (${BRB_META:-unknown}, ${BRB_CODECS% })."
        else
            record_fail "Prepared BRB asset /app/data/failover/brb.mp4 is missing H.264/AAC tracks (got: '${BRB_CODECS:-none}')."
        fi

        if docker exec cookie-rtmps-failover bash -eo pipefail -c '
            clip=/app/data/failover/brb.mp4
            frames=$(ffprobe -v error -select_streams v:0 -show_entries stream=nb_frames -of csv=p=0 "$clip")
            [[ "$frames" =~ ^[1-9][0-9]*$ ]] || exit 1
            count=$(ffmpeg -nostdin -v error -xerror -stream_loop 1 -i "$clip" -map 0:v:0 -map 0:a:0 \
                -c copy -flvflags aac_seq_header_detect+no_duration_filesize+no_sequence_end -f flv pipe:1 | \
                ffprobe -v error -select_streams v:0 -count_packets -show_entries stream=nb_read_packets -of csv=p=0 pipe:0)
            [ "$count" -eq "$((frames * 2))" ]
        ' >/dev/null 2>&1; then
            record_pass "BRB loop kept all video frames over two complete passes."
        else
            record_fail "BRB loop lost video frames or could not be read."
        fi
    else
        echo -e "${CYAN}--- 3. Pure RTMP/RTMPS Mode Verification ---${NC}"
        if ! docker ps -a --format '{{.Names}}' | grep -qE "^(cookie-rtmps-failover|cookie-rtmps-obs)$" \
           && [ ! -d "$SCRIPT_DIR/failover-bridge" ] && [ ! -d "$SCRIPT_DIR/obs-bridge" ]; then
            record_pass "Disconnection Protection is DISABLED (Pure RTMP/RTMPS relay mode — zero failover components installed)."
        else
            record_fail "Unexpected failover artifacts detected while Disconnection Protection is disabled."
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

    $SUDO sysctl -q -p "$SYSCTL_CONF" 2>/dev/null || $SUDO sysctl -q --system 2>/dev/null || true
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
        rm -rf ./data ./logs ./obs-bridge ./failover-bridge "$PERSIST_USER_DIR" 2>/dev/null || true
        $SUDO rm -rf "$PERSIST_SYS_DIR" 2>/dev/null || true
    elif [ -d "./data" ]; then
        rm -f ./data/*.tmp ./data/*.log ./data/*.pid ./data/*.sock ./data/*.flv ./data/*.m3u8 2>/dev/null || true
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

remove_disconnection_protection_components() {
    local SUDO
    SUDO=$(get_sudo)
    echo -e "${YELLOW}Removing disconnection protection components for a fresh build (preserving Docker & BRB caches)...${NC}"

    if command -v docker &> /dev/null; then
        local dp_containers
        dp_containers=$(docker ps -a --format '{{.Names}}' 2>/dev/null | grep -E '^(cookie-rtmps-failover|cookie-rtmps-obs)' || true)
        [ -n "$dp_containers" ] && docker rm -v -f $dp_containers >/dev/null 2>&1 || true

        # Remove tagged failover images only — BuildKit layer & apt caches stay intact.
        docker rmi -f cookie-rtmps-failover cookie-rtmps-obs >/dev/null 2>&1 || true
    fi

    $SUDO pkill -f "failover_controller|noalbs" 2>/dev/null || true
    rm -f /tmp/failover.ready 2>/dev/null || true
    rm -rf "$SCRIPT_DIR/failover-bridge" "$SCRIPT_DIR/obs-bridge" 2>/dev/null || true

    # Clear transient failover runtime files while keeping cached ./data/failover/brb.mp4 & signature
    if [ -d "$SCRIPT_DIR/data/failover" ]; then
        rm -f "$SCRIPT_DIR/data/failover/preparing.mp4" \
              "$SCRIPT_DIR/data/failover/"*.tmp \
              "$SCRIPT_DIR/data/failover/"*.log \
              "$SCRIPT_DIR/data/failover/"*.pid \
              "$SCRIPT_DIR/data/failover/"*.sock 2>/dev/null || true
    fi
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

    remove_disconnection_protection_components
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
    fi

    # Build CookieRTMPS image using optimized Dockerfile (Nginx 1.30.9 + slim base + uv + BuildKit caches)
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
        echo -e "${GREEN}Building CookieRTMPS Docker Image (Nginx ${NGINX_TARGET_VERSION}, grouped output)...${NC}"
        if ! run_docker_build --label "cookie.build.hash=${RELAY_HASH}" -f "$RELAY_BUILD_DF" -t cookie-rtmps .; then
            rm -f "$FAST_DOCKERFILE"
            echo -e "${RED}Failed to build CookieRTMPS Docker image.${NC}"
            echo -e "Press Enter to continue..."
            read -r
            return
        fi
    fi
    rm -f "$FAST_DOCKERFILE"

    echo -e "${GREEN}Starting CookieRTMPS container...${NC}"
    docker rm -v -f cookie-rtmps cookie-rtmps-failover cookie-rtmps-obs 2>/dev/null || true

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
        -e "NOALBS_ENABLED=false" -e "CLOUD_BRB=false"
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
    echo -e "${YELLOW}Waiting for CookieRTMPS services to bind port ${EXPECTED_RELAY_PORT}...${NC}"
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
        if ! FRESH_FAILOVER_BUILD=1 apply_protection_bridge; then
            echo -e "${RED}Disconnection protection is not ready. Check the error above.${NC}"
            echo "Press Enter to continue..."
            read -r
            return 1
        fi
    fi

    local DISPLAY_HOST=${SERVER_DOMAIN:-$(get_server_ip)}
    echo -e "${GREEN}Server is running!${NC}"
    echo -e "You can stream to: rtmp://${DISPLAY_HOST}:${PORT_RTMP}/${APP_NAME}"
    echo -e "Vertical stream:  rtmp://${DISPLAY_HOST}:${PORT_RTMP}/vertical"
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -e "${CYAN}Disconnection Protection: ACTIVE (Zero-Transcode FFmpeg Failover)${NC}"
        echo -e "  - OBS Match:  ${OBS_BRIDGE_RES} @ ${OBS_BRIDGE_FPS}fps (${BRB_AUDIO_RATE}Hz AAC, Keyframe=2s, ${LIVE_BUFFER_MS}ms jitter buffer)"
        echo -e "  - BRB Video:  ./data/failover/brb.mp4 (prepared and verified)"
        echo -e "  - Trigger:    Publisher lost or < ${LOW_BITRATE} kbps for ${DROP_GRACE_SEC}s -> BRB | >= ${RESTORE_BITRATE} kbps for ${RECOVER_SEC}s + keyframe -> Live"
        echo -e "  - Timeout:    Stops BRB & ends stream cleanly after ${CLOUD_BRB_TIMEOUT}s"
    else
        echo -e "${GREEN}Mode: Pure RTMP/RTMPS Relay (Disconnection Protection DISABLED — No failover components installed)${NC}"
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
    if docker ps --format '{{.Names}}' | grep -qx "cookie-rtmps-failover"; then
        echo -e "${GREEN}=== Select Log Stream ===${NC}"
        echo "1) CookieRTMPS Relay Logs (cookie-rtmps)"
        echo "2) Zero-Transcode Disconnection Protection Logs (cookie-rtmps-failover)"
        echo -e "Select an option [1-2]: \c"
        read -r log_target_opt
        [ "$log_target_opt" == "2" ] && TARGET_CONTAINER="cookie-rtmps-failover"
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
            /WARNING|warning|Degraded|Triggering Disconnection|Disconnection protection|timeout|Dropping stalled/ {
                print "\033[1;33m" $0 "\033[0m"
                fflush()
                next
            }
            /FAILOVER|Connection\/speed restored|signal received|STANDBY|LIVE stats|Switching to LIVE/ {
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
                for cname in cookie-rtmps cookie-rtmps-failover cookie-rtmps-obs; do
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

    $SUDO pkill -f "tiktok_pusher|noalbs|failover_controller|stream_validator|update_titles|cookie-rtmps|stunnel.*1935|nginx.*rtmp" 2>/dev/null || true
}

stop_and_uninstall() {
    echo -e "${YELLOW}Stopping services, unbinding RTMP ports, and performing deep uninstall & removal...${NC}"

    if command -v docker &> /dev/null; then
        local OLD_CONTAINERS
        OLD_CONTAINERS=$(docker ps -a --format '{{.ID}} {{.Names}} {{.Image}} {{.Labels}}' | grep -iE 'rtmp|rtmps|cookie|prism|nginx-rtmp' | awk '{print $1}' | sort -u)
        if [ -n "$OLD_CONTAINERS" ]; then
            docker rm -v -f $OLD_CONTAINERS 2>/dev/null && echo -e "${GREEN}RTMP/RTMPS and failover containers removed.${NC}" || true
        else
            docker rm -v -f cookie-rtmps cookie-rtmps-failover cookie-rtmps-obs 2>/dev/null || true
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
            docker rmi -f $OLD_IMAGES 2>/dev/null && echo -e "${GREEN}RTMP/RTMPS and failover images removed.${NC}" || true
        else
            docker rmi -f cookie-rtmps cookie-rtmps-failover cookie-rtmps-obs 2>/dev/null || true
        fi

        echo -e "${YELLOW}Pruning Docker build cache, volumes, networks, and unused images...${NC}"
        docker volume prune -f 2>/dev/null || true
        docker network prune -f 2>/dev/null || true
        docker image prune -a -f 2>/dev/null || true
        docker builder prune -a -f 2>/dev/null || true
        docker system prune -a -f 2>/dev/null || true
    fi

    cleanup_old_rtmp_files "true"
    echo -e "${GREEN}CookieRTMPS and all RTMP/RTMPS/Failover components have been completely uninstalled and RTMP ports unbound.${NC}"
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
        echo -e "  BRB Protection:  ${GREEN}ENABLED${NC} [Zero-Transcode | ${OBS_BRIDGE_RES}@${OBS_BRIDGE_FPS}fps | ${LIVE_BUFFER_MS}ms buf | Timeout: ${CLOUD_BRB_TIMEOUT}s]"
    else
        echo -e "  BRB Protection:  ${RED}DISABLED${NC} (Pure RTMP/RTMPS Mode — No Failover Installed)"
    fi
    echo "-------------------------------------"
    echo "1) Install Docker (if not installed)"
    echo "2) Configure Stream Keys (Horizontal)"
    echo "3) Configure Stream Keys (Vertical)"
    echo "4) Configure OBS / IRL Pro Setup & Security Key"
    echo "5) Configure IP Whitelist (Optional)"
    echo "6) Configure Domain / Reverse Proxy (Optional)"
    echo "7) Configure Optimizations (Chunk Size)"
    echo "8) Configure / Apply Disconnection Protection (primary stream)"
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
        8) configure_disconnection_protection ;;
        9) build_and_run ;;
        10) run_full_integration_tests; echo -e "Press Enter to continue..."; read -r ;;
        11) stop_and_uninstall ;;
        12) view_logs ;;
        13) clear 2>/dev/null || true; echo -e "${GREEN}Goodbye!${NC}"; break ;;
        *) echo -e "${RED}Invalid option${NC}"; sleep 1 ;;
    esac
done
