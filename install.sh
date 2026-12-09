#!/usr/bin/env bash
# RTMP relay with server-side OBS disconnection protection (BRB failover).
#
#   Desktop OBS / IRL Pro --RTMP--> VPS nginx-rtmp --> headless OBS --> platform
#
# Usage (as root):
#   OUTPUT_SERVER=rtmp://live.twitch.tv/app OUTPUT_KEY=xxxx ./rtmp-failover.sh install
#   ./rtmp-failover.sh status | logs | restart | stop
#
# Every setting below can be overridden with an environment variable on install.
# Settings are saved to /etc/rtmp-failover.conf; re-run install after editing it.
set -euo pipefail

CONF_FILE=/etc/rtmp-failover.conf
[[ -f "$CONF_FILE" ]] && source "$CONF_FILE"

# ---------- Video ----------
FPS="${FPS:-60}"                                # 30 or 60, must match the desktop encoder
WIDTH="${WIDTH:-1920}"
HEIGHT="${HEIGHT:-1080}"
VIDEO_BITRATE_KBPS="${VIDEO_BITRATE_KBPS:-6000}" # server -> platform
AUDIO_BITRATE_KBPS="${AUDIO_BITRATE_KBPS:-160}"
X264_PRESET="${X264_PRESET:-auto}"              # auto | ultrafast | superfast | veryfast | faster

# ---------- Ingest / output ----------
INGEST_PORT="${INGEST_PORT:-1935}"
STREAM_KEY="${STREAM_KEY:-}"                    # key your desktop pushes with (generated if empty)
OUTPUT_SERVER="${OUTPUT_SERVER:-}"              # e.g. rtmp://live.twitch.tv/app
OUTPUT_KEY="${OUTPUT_KEY:-}"

# ---------- Disconnection protection ----------
LOW_BITRATE_KBPS="${LOW_BITRATE_KBPS:-1000}"    # below this -> BRB
RECOVER_BITRATE_KBPS="${RECOVER_BITRATE_KBPS:-1500}" # must be back above this to return
LOW_SECS="${LOW_SECS:-3}"                       # seconds below LOW before switching to BRB
RECOVER_SECS="${RECOVER_SECS:-5}"               # seconds stable above RECOVER before going live
BRB_MAX_SECS="${BRB_MAX_SECS:-600}"             # loop BRB this long, then end stream (0 = forever)
AUTO_START_STREAM="${AUTO_START_STREAM:-true}"  # start streaming when the feed first arrives
JITTER_BUFFER_MS="${JITTER_BUFFER_MS:-1500}"    # playout cushion that absorbs network hiccups
BRB_VIDEO="${BRB_VIDEO:-}"                      # your own BRB clip (mp4/mov/webm); generated if empty

# ---------- Internal ----------
WS_PORT="${WS_PORT:-4455}"
WS_PASSWORD="${WS_PASSWORD:-}"
STAT_PORT="${STAT_PORT:-8089}"
SVC_USER=rtmpfail
BASE=/var/lib/rtmp-failover
OBS_CFG="$BASE/.config/obs-studio"
INGEST_SOURCE="RTMP_Ingest"
LIVE_SCENE="LIVE"
BRB_SCENE="BRB"

die() { echo "ERROR: $*" >&2; exit 1; }
info() { echo "==> $*"; }
need_root() { [[ $EUID -eq 0 ]] || die "run as root (sudo)"; }
is_int() { [[ "$1" =~ ^[0-9]+$ ]]; }

validate() {
  [[ "$FPS" == "30" || "$FPS" == "60" ]] || die "FPS must be 30 or 60"
  for v in WIDTH HEIGHT VIDEO_BITRATE_KBPS AUDIO_BITRATE_KBPS INGEST_PORT LOW_BITRATE_KBPS \
           RECOVER_BITRATE_KBPS LOW_SECS RECOVER_SECS BRB_MAX_SECS JITTER_BUFFER_MS WS_PORT STAT_PORT; do
    is_int "${!v}" || die "$v must be a whole number"
  done
  (( RECOVER_BITRATE_KBPS >= LOW_BITRATE_KBPS )) || die "RECOVER_BITRATE_KBPS must be >= LOW_BITRATE_KBPS"
  (( JITTER_BUFFER_MS >= 300 && JITTER_BUFFER_MS <= 5000 )) || die "JITTER_BUFFER_MS must be 300-5000"
  [[ -n "$OUTPUT_SERVER" && -n "$OUTPUT_KEY" ]] || die "set OUTPUT_SERVER and OUTPUT_KEY"
  [[ "$OUTPUT_SERVER" =~ ^rtmps?:// ]] || die "OUTPUT_SERVER must start with rtmp:// or rtmps://"
  [[ -z "$STREAM_KEY" ]] && STREAM_KEY="$(openssl rand -hex 12)"
  [[ "$STREAM_KEY" =~ ^[A-Za-z0-9_-]+$ ]] || die "STREAM_KEY may only contain letters, digits, _ and -"
  [[ -z "$WS_PASSWORD" ]] && WS_PASSWORD="$(openssl rand -hex 16)"
  [[ -z "$BRB_VIDEO" || -f "$BRB_VIDEO" ]] || die "BRB_VIDEO file not found: $BRB_VIDEO"

  local cores; cores=$(nproc)
  if [[ "$X264_PRESET" == "auto" ]]; then
    if (( cores >= 8 )); then X264_PRESET=veryfast
    elif (( cores >= 4 )); then X264_PRESET=superfast
    else X264_PRESET=ultrafast; fi
  fi
  if (( FPS == 60 && cores < 4 )); then
    echo "WARNING: $cores CPU cores is not enough for 1080p60 re-encoding; expect skipped frames." >&2
    echo "         Use FPS=30 or a VPS with 4+ dedicated cores." >&2
  fi
}

save_conf() {
  umask 077
  cat > "$CONF_FILE" <<EOF
FPS="$FPS"
WIDTH="$WIDTH"
HEIGHT="$HEIGHT"
VIDEO_BITRATE_KBPS="$VIDEO_BITRATE_KBPS"
AUDIO_BITRATE_KBPS="$AUDIO_BITRATE_KBPS"
X264_PRESET="$X264_PRESET"
INGEST_PORT="$INGEST_PORT"
STREAM_KEY="$STREAM_KEY"
OUTPUT_SERVER="$OUTPUT_SERVER"
OUTPUT_KEY="$OUTPUT_KEY"
LOW_BITRATE_KBPS="$LOW_BITRATE_KBPS"
RECOVER_BITRATE_KBPS="$RECOVER_BITRATE_KBPS"
LOW_SECS="$LOW_SECS"
RECOVER_SECS="$RECOVER_SECS"
BRB_MAX_SECS="$BRB_MAX_SECS"
AUTO_START_STREAM="$AUTO_START_STREAM"
JITTER_BUFFER_MS="$JITTER_BUFFER_MS"
BRB_VIDEO="$BRB_VIDEO"
WS_PORT="$WS_PORT"
WS_PASSWORD="$WS_PASSWORD"
STAT_PORT="$STAT_PORT"
EOF
  chmod 600 "$CONF_FILE"
}

install_packages() {
  info "Installing packages"
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y nginx libnginx-mod-rtmp xvfb ffmpeg python3 python3-websocket \
    fonts-dejavu-core openssl curl software-properties-common
  if ! command -v obs >/dev/null; then
    if grep -qi ubuntu /etc/os-release; then
      add-apt-repository -y ppa:obsproject/obs-studio
      apt-get update -y
    fi
    apt-get install -y obs-studio
  fi
}

tune_network() {
  cat > /etc/sysctl.d/90-rtmp-failover.conf <<'EOF'
net.core.rmem_max=16777216
net.core.wmem_max=16777216
net.ipv4.tcp_rmem=4096 262144 16777216
net.ipv4.tcp_wmem=4096 262144 16777216
EOF
  sysctl --system >/dev/null || true
}

configure_nginx() {
  info "Configuring nginx-rtmp ingest on port $INGEST_PORT"
  # out_queue is large so the subscriber can be held for the jitter cushion without
  # nginx dropping inter-frames (they are dropped once the queue is half full).
  cat > /etc/nginx/rtmp-failover.conf <<EOF
rtmp {
    server {
        listen $INGEST_PORT;
        chunk_size 4096;
        max_message 16M;
        out_queue 4096;
        out_cork 8;
        timeout 15s;

        application live {
            live on;
            record off;
            wait_key on;
            wait_video on;
            idle_streams off;
            drop_idle_publisher 10s;
            allow play 127.0.0.1;
            deny play all;
        }
    }
}
EOF
  grep -q 'rtmp-failover.conf' /etc/nginx/nginx.conf || \
    echo 'include /etc/nginx/rtmp-failover.conf;' >> /etc/nginx/nginx.conf

  cat > /etc/nginx/conf.d/rtmp-failover-stat.conf <<EOF
server {
    listen 127.0.0.1:$STAT_PORT;
    location /stat { rtmp_stat all; }
}
EOF
  nginx -t
  systemctl enable nginx >/dev/null
  systemctl restart nginx

  if command -v ufw >/dev/null && ufw status | grep -q active; then
    ufw allow "$INGEST_PORT"/tcp >/dev/null
  fi
}

prepare_brb_video() {
  mkdir -p "$BASE"
  if [[ -n "$BRB_VIDEO" ]]; then
    BRB_FILE="$BASE/brb-user.${BRB_VIDEO##*.}"
    cp -f "$BRB_VIDEO" "$BRB_FILE"
  else
    BRB_FILE="$BASE/brb-${WIDTH}x${HEIGHT}-${FPS}.mp4"
    if [[ ! -f "$BRB_FILE" ]]; then
      info "Generating default BRB loop"
      ffmpeg -loglevel error -y \
        -f lavfi -i "color=c=0x0f1720:s=${WIDTH}x${HEIGHT}:r=${FPS}:d=10" \
        -f lavfi -i "anullsrc=r=48000:cl=stereo" -t 10 \
        -vf "drawtext=fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf:text='BE RIGHT BACK':fontcolor=0xe6edf3:fontsize=110:x=(w-tw)/2:y=(h-th)/2-30,drawtext=fontfile=/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf:text='Connection interrupted - reconnecting':fontcolor=0x8b98a5:fontsize=40:x=(w-tw)/2:y=(h/2)+80" \
        -c:v libx264 -preset medium -pix_fmt yuv420p -g "$((FPS * 2))" -c:a aac -b:a 128k -shortest "$BRB_FILE"
    fi
  fi
}

write_obs_config() {
  info "Writing headless OBS profile and scenes (${WIDTH}x${HEIGHT} @ ${FPS}fps, x264 $X264_PRESET)"
  id "$SVC_USER" >/dev/null 2>&1 || useradd --system --home-dir "$BASE" --shell /usr/sbin/nologin "$SVC_USER"
  mkdir -p "$OBS_CFG/basic/profiles/Failover" "$OBS_CFG/basic/scenes" "$OBS_CFG/plugin_config/obs-websocket"

  OBS_CFG="$OBS_CFG" BRB_FILE="$BRB_FILE" FPS="$FPS" WIDTH="$WIDTH" HEIGHT="$HEIGHT" \
  VIDEO_BITRATE_KBPS="$VIDEO_BITRATE_KBPS" AUDIO_BITRATE_KBPS="$AUDIO_BITRATE_KBPS" \
  X264_PRESET="$X264_PRESET" INGEST_URL="rtmp://127.0.0.1:$INGEST_PORT/live/$STREAM_KEY" \
  OUTPUT_SERVER="$OUTPUT_SERVER" OUTPUT_KEY="$OUTPUT_KEY" WS_PORT="$WS_PORT" WS_PASSWORD="$WS_PASSWORD" \
  INGEST_SOURCE="$INGEST_SOURCE" LIVE_SCENE="$LIVE_SCENE" BRB_SCENE="$BRB_SCENE" \
  python3 - <<'PY'
import json, os
e = os.environ
cfg = e["OBS_CFG"]
w, h, fps = int(e["WIDTH"]), int(e["HEIGHT"]), int(e["FPS"])

def ini(path, sections):
    with open(path, "w") as f:
        for name, kv in sections.items():
            f.write(f"[{name}]\n")
            for k, v in kv.items():
                f.write(f"{k}={v}\n")
            f.write("\n")

general = {
    "General": {"FirstRun": "true", "LastVersion": "2147483647", "EnableAutoUpdates": "false",
                "ConfirmOnExit": "false", "WarnBeforeStartingStream": "false",
                "WarnBeforeStoppingStream": "false"},
    "Basic": {"Profile": "Failover", "ProfileDir": "Failover",
              "SceneCollection": "Failover", "SceneCollectionFile": "Failover"},
}
ini(f"{cfg}/global.ini", general)
ini(f"{cfg}/user.ini", general)

prof = f"{cfg}/basic/profiles/Failover"
ini(f"{prof}/basic.ini", {
    "General": {"Name": "Failover"},
    "Output": {"Mode": "Advanced", "Reconnect": "true", "RetryDelay": "2", "MaxRetries": "50",
               "DelayEnable": "false", "LowLatencyEnable": "false"},
    "AdvOut": {"Encoder": "obs_x264", "ApplyServiceSettings": "false", "Rescale": "false",
               "TrackIndex": "1", "AudioEncoder": "ffmpeg_aac",
               "Track1Bitrate": e["AUDIO_BITRATE_KBPS"], "VodTrackEnabled": "false"},
    "Video": {"BaseCX": w, "BaseCY": h, "OutputCX": w, "OutputCY": h,
              "FPSType": "1", "FPSInt": fps, "FPSCommon": fps, "ScaleType": "bicubic",
              "ColorFormat": "NV12", "ColorSpace": "709", "ColorRange": "Partial"},
    "Audio": {"SampleRate": "48000", "ChannelSetup": "Stereo"},
})
br = int(e["VIDEO_BITRATE_KBPS"])
json.dump({"rate_control": "CBR", "bitrate": br, "use_bufsize": True, "buffer_size": br,
           "keyint_sec": 2, "preset": e["X264_PRESET"], "profile": "high", "tune": "", "x264opts": ""},
          open(f"{prof}/streamEncoder.json", "w"))
json.dump({"type": "rtmp_custom", "settings": {"server": e["OUTPUT_SERVER"], "key": e["OUTPUT_KEY"],
                                               "use_auth": False, "bwtest": False}},
          open(f"{prof}/service.json", "w"))

def source(sid, name, settings, audio=True):
    return {"id": sid, "versioned_id": sid, "name": name, "settings": settings, "enabled": True,
            "flags": 0, "volume": 1.0, "balance": 0.5, "muted": False, "mixers": 1 if audio else 0,
            "monitoring_type": 0, "sync": 0, "deinterlace_mode": 0, "deinterlace_field_order": 0,
            "filters": [], "hotkeys": {}, "private_settings": {}}

def item(name, iid):
    return {"name": name, "id": iid, "visible": True, "locked": True, "rot": 0.0,
            "pos": {"x": 0.0, "y": 0.0}, "scale": {"x": 1.0, "y": 1.0}, "align": 5,
            "bounds_type": 2, "bounds_align": 0, "bounds": {"x": float(w), "y": float(h)},
            "crop_left": 0, "crop_top": 0, "crop_right": 0, "crop_bottom": 0,
            "scale_filter": "disable", "blend_method": "default", "blend_type": "normal",
            "private_settings": {}}

def scene(name, src):
    return source("scene", name, {"id_counter": 1, "custom_size": False, "items": [item(src, 1)]}, audio=False)

ingest = source("ffmpeg_source", e["INGEST_SOURCE"], {
    # Written once and never updated at runtime: any settings update on a network
    # input restarts the connection and waits for the next keyframe.
    "is_local_file": False,
    "input": e["INGEST_URL"],
    "input_format": "",
    "buffering_mb": 4,
    "reconnect_delay_sec": 1,
    "hw_decode": False,
    "close_when_inactive": False,
    "restart_on_activate": False,
    "clear_on_media_end": False,
    "seekable": False,
    "speed_percent": 100,
    "ffmpeg_options": "",
    "log_changes": False,
})
brb = source("ffmpeg_source", "BRB_Loop", {
    "is_local_file": True,
    "local_file": e["BRB_FILE"],
    "looping": True,
    "restart_on_activate": True,
    "close_when_inactive": False,
    "clear_on_media_end": False,
    "hw_decode": False,
    "log_changes": False,
})
collection = {
    "name": "Failover",
    "current_scene": e["BRB_SCENE"],
    "current_program_scene": e["BRB_SCENE"],
    "scene_order": [{"name": e["LIVE_SCENE"]}, {"name": e["BRB_SCENE"]}],
    "sources": [ingest, brb, scene(e["LIVE_SCENE"], e["INGEST_SOURCE"]), scene(e["BRB_SCENE"], "BRB_Loop")],
    "groups": [], "quick_transitions": [], "saved_projectors": [], "transitions": [],
    "current_transition": "Cut", "transition_duration": 0,
    "preview_locked": False, "scaling_enabled": False, "modules": {},
}
json.dump(collection, open(f"{cfg}/basic/scenes/Failover.json", "w"), indent=1)

json.dump({"first_load": False, "server_enabled": True, "server_port": int(e["WS_PORT"]),
           "auth_required": True, "server_password": e["WS_PASSWORD"], "alerts_enabled": False},
          open(f"{cfg}/plugin_config/obs-websocket/config.json", "w"))
PY
  chown -R "$SVC_USER:$SVC_USER" "$BASE"
  chmod 700 "$BASE"
}

write_monitor() {
  info "Installing bitrate monitor"
  mkdir -p /opt/rtmp-failover
  cat > /opt/rtmp-failover/monitor.py <<'PY'
#!/usr/bin/env python3
import base64, hashlib, json, os, time, uuid, urllib.request
import xml.etree.ElementTree as ET
from collections import deque
import websocket

E = os.environ
STAT_URL = f"http://127.0.0.1:{E['STAT_PORT']}/stat"
STREAM_KEY = E["STREAM_KEY"]
LOW = int(E["LOW_BITRATE_KBPS"])
RECOVER = int(E["RECOVER_BITRATE_KBPS"])
LOW_SECS = int(E["LOW_SECS"])
RECOVER_SECS = int(E["RECOVER_SECS"])
BRB_MAX_SECS = int(E["BRB_MAX_SECS"])
AUTO_START = E.get("AUTO_START_STREAM", "true").lower() == "true"
JITTER_S = int(E["JITTER_BUFFER_MS"]) / 1000.0
INGEST, LIVE, BRB = "RTMP_Ingest", "LIVE", "BRB"
POLL_S = 1.0


def log(msg):
    print(time.strftime("%Y-%m-%d %H:%M:%S"), msg, flush=True)


class OBS:
    def __init__(self, url, password):
        self.url, self.password = url, password
        self.ws = websocket.create_connection(url, timeout=10)
        hello = json.loads(self.ws.recv())["d"]
        ident = {"rpcVersion": 1, "eventSubscriptions": 0}
        auth = hello.get("authentication")
        if auth:
            secret = base64.b64encode(hashlib.sha256((password + auth["salt"]).encode()).digest()).decode()
            ident["authentication"] = base64.b64encode(
                hashlib.sha256((secret + auth["challenge"]).encode()).digest()).decode()
        self.ws.send(json.dumps({"op": 1, "d": ident}))
        if json.loads(self.ws.recv()).get("op") != 2:
            raise RuntimeError("obs-websocket identify failed")

    def call(self, rtype, data=None):
        rid = uuid.uuid4().hex
        self.ws.send(json.dumps({"op": 6, "d": {"requestType": rtype, "requestId": rid,
                                                "requestData": data or {}}}))
        while True:
            msg = json.loads(self.ws.recv())
            if msg.get("op") == 7 and msg["d"].get("requestId") == rid:
                status = msg["d"]["requestStatus"]
                if not status.get("result"):
                    raise RuntimeError(f"{rtype} failed: {status.get('code')} {status.get('comment', '')}")
                return msg["d"].get("responseData") or {}

    def close(self):
        try:
            self.ws.close()
        except Exception:
            pass


class BitrateMeter:
    """Incoming kbps from nginx-rtmp's cumulative bytes_in counter, averaged over a short window."""

    def __init__(self, window_s=3):
        self.samples = deque(maxlen=window_s + 1)

    def _bytes_in(self):
        try:
            with urllib.request.urlopen(STAT_URL, timeout=2) as r:
                root = ET.fromstring(r.read())
        except Exception:
            return None
        for app in root.iter("application"):
            if app.findtext("name") != "live":
                continue
            for s in app.iter("stream"):
                if s.findtext("name") != STREAM_KEY:
                    continue
                if not any(c.find("publishing") is not None for c in s.iter("client")):
                    return None
                return int(s.findtext("bytes_in") or 0)
        return None

    def kbps(self):
        now, b = time.monotonic(), self._bytes_in()
        if b is None:
            self.samples.clear()
            return 0.0
        if self.samples and b < self.samples[-1][1]:
            self.samples.clear()
        self.samples.append((now, b))
        if len(self.samples) < 2:
            return 0.0
        (t0, b0), (t1, b1) = self.samples[0], self.samples[-1]
        return (b1 - b0) * 8 / 1000 / (t1 - t0)


def media_action(obs, action):
    obs.call("TriggerMediaInputAction",
             {"inputName": INGEST, "mediaAction": f"OBS_WEBSOCKET_MEDIA_INPUT_ACTION_{action}"})


def prime_jitter_buffer(obs):
    """Pause the ingest briefly so incoming data piles up, then resume.

    OBS paces playback from the moment of resume, so it now runs JITTER_BUFFER_MS
    behind the live edge and late network packets arrive before they are needed,
    instead of being shown late and dropped (the stutter/freeze symptom).
    Done while BRB is on air, so viewers never see the pause.
    """
    deadline = time.monotonic() + 15
    while obs.call("GetMediaInputStatus", {"inputName": INGEST}).get("mediaState") != "OBS_MEDIA_STATE_PLAYING":
        if time.monotonic() > deadline:
            log("ingest is not playing yet, will retry")
            return False
        time.sleep(0.5)
    media_action(obs, "PAUSE")
    time.sleep(JITTER_S)
    media_action(obs, "PLAY")
    time.sleep(0.5)
    return True


def streaming(obs):
    return bool(obs.call("GetStreamStatus").get("outputActive"))


class Health:
    def __init__(self):
        self.prev = None
        self.last = 0.0

    def report(self, obs, kbps, state):
        if time.monotonic() - self.last < 15:
            return
        self.last = time.monotonic()
        s = obs.call("GetStats")
        cur = (s["renderSkippedFrames"], s["renderTotalFrames"], s["outputSkippedFrames"], s["outputTotalFrames"])
        if self.prev:
            rs, rt, os_, ot = (c - p for c, p in zip(cur, self.prev))
            render_pct = 100 * rs / rt if rt > 0 else 0
            enc_pct = 100 * os_ / ot if ot > 0 else 0
            log(f"[{state}] in={kbps:.0f}kbps fps={s['activeFps']:.1f} cpu={s['cpuUsage']:.0f}% "
                f"render-lag={render_pct:.1f}% encoder-lag={enc_pct:.1f}%")
            if render_pct > 1:
                log("WARNING: server cannot render fast enough; use FPS=30 or a bigger VPS")
            if enc_pct > 1:
                log("WARNING: x264 is overloaded; use a faster X264_PRESET, FPS=30 or more CPU cores")
        self.prev = cur


def run():
    obs = OBS(f"ws://127.0.0.1:{E['WS_PORT']}", E["WS_PASSWORD"])
    log("connected to OBS")
    meter, health = BitrateMeter(), Health()
    obs.call("SetCurrentProgramScene", {"sceneName": BRB})
    state = "BRB" if streaming(obs) else "IDLE"
    brb_since = time.monotonic()
    low_since = good_since = None
    timed_out_logged = False

    while True:
        tick = time.monotonic()
        kbps = meter.kbps()
        now = time.monotonic()
        good_since = (good_since or now) if kbps >= RECOVER else None
        low_since = (low_since or now) if kbps < LOW else None

        if state == "LIVE":
            if low_since and now - low_since >= LOW_SECS:
                obs.call("SetCurrentProgramScene", {"sceneName": BRB})
                state, brb_since, timed_out_logged = "BRB", now, False
                log(f"incoming bitrate {kbps:.0f}kbps < {LOW}kbps for {LOW_SECS}s -> BRB")
        elif good_since and now - good_since >= RECOVER_SECS:
            if state == "IDLE" and not AUTO_START:
                pass
            elif prime_jitter_buffer(obs):
                obs.call("SetCurrentProgramScene", {"sceneName": LIVE})
                if not streaming(obs):
                    obs.call("StartStream")
                    log("stream started")
                log(f"feed stable at {kbps:.0f}kbps -> LIVE")
                state = "LIVE"
        elif state == "BRB" and BRB_MAX_SECS > 0 and now - brb_since >= BRB_MAX_SECS and not timed_out_logged:
            log(f"no feed for {BRB_MAX_SECS}s -> ending stream")
            if streaming(obs):
                obs.call("StopStream")
            state, timed_out_logged = "IDLE", True

        health.report(obs, kbps, state)
        time.sleep(max(0.0, POLL_S - (time.monotonic() - tick)))


def main():
    while True:
        try:
            run()
        except (websocket.WebSocketException, OSError, RuntimeError, KeyError, ValueError) as err:
            log(f"OBS connection problem: {err}; retrying in 3s")
            time.sleep(3)


if __name__ == "__main__":
    main()
PY
  chmod 755 /opt/rtmp-failover/monitor.py
}

write_services() {
  info "Installing system services"
  cat > /etc/systemd/system/rtmp-failover-xvfb.service <<'EOF'
[Unit]
Description=Virtual display for headless OBS
After=network.target

[Service]
User=rtmpfail
ExecStart=/usr/bin/Xvfb :99 -screen 0 1920x1080x24 -nolisten tcp
Restart=always

[Install]
WantedBy=multi-user.target
EOF

  cat > /etc/systemd/system/rtmp-failover-obs.service <<EOF
[Unit]
Description=Headless OBS (disconnection protection)
After=rtmp-failover-xvfb.service nginx.service
Requires=rtmp-failover-xvfb.service

[Service]
User=$SVC_USER
Environment=HOME=$BASE
Environment=DISPLAY=:99
Environment=QT_QPA_PLATFORM=xcb
Environment=LP_NUM_THREADS=$(nproc)
ExecStartPre=/bin/sleep 2
ExecStart=/usr/bin/obs --profile Failover --collection Failover --scene $BRB_SCENE --disable-shutdown-check --disable-updater --disable-missing-files-check
Nice=-10
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

  cat > /etc/systemd/system/rtmp-failover-monitor.service <<'EOF'
[Unit]
Description=RTMP bitrate monitor / BRB switcher
After=rtmp-failover-obs.service
Requires=rtmp-failover-obs.service

[Service]
User=rtmpfail
EnvironmentFile=/etc/rtmp-failover.conf
ExecStartPre=/bin/sleep 5
ExecStart=/usr/bin/python3 -u /opt/rtmp-failover/monitor.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
  chgrp "$SVC_USER" "$CONF_FILE"
  chmod 640 "$CONF_FILE"
  systemctl daemon-reload
  systemctl enable rtmp-failover-xvfb rtmp-failover-obs rtmp-failover-monitor >/dev/null
  systemctl restart rtmp-failover-xvfb rtmp-failover-obs rtmp-failover-monitor
}

print_summary() {
  local ip; ip=$(curl -s --max-time 5 https://api.ipify.org || hostname -I | awk '{print $1}')
  cat <<EOF

================ Setup complete ================
Point your desktop OBS / IRL Pro at:
  Server:     rtmp://$ip:$INGEST_PORT/live
  Stream key: $STREAM_KEY

Desktop encoder settings (important for smooth playback):
  ${WIDTH}x${HEIGHT}, ${FPS} fps, rate control CBR, keyframe interval 2 s,
  bitrate no more than ~70% of your upload speed.

Protection: BRB below ${LOW_BITRATE_KBPS} kbps for ${LOW_SECS}s, back live above
${RECOVER_BITRATE_KBPS} kbps for ${RECOVER_SECS}s, BRB loops up to ${BRB_MAX_SECS}s (0 = forever).
Live view runs ${JITTER_BUFFER_MS} ms behind to absorb network hiccups.

Watch it work:  $0 logs
================================================
EOF
}

case "${1:-install}" in
  install)
    need_root; validate; save_conf; install_packages; tune_network; configure_nginx
    prepare_brb_video; write_obs_config; write_monitor; write_services; print_summary ;;
  status)  systemctl --no-pager status nginx rtmp-failover-xvfb rtmp-failover-obs rtmp-failover-monitor ;;
  logs)    journalctl -u rtmp-failover-monitor -f -n 50 ;;
  restart) need_root; systemctl restart rtmp-failover-xvfb rtmp-failover-obs rtmp-failover-monitor ;;
  stop)    need_root; systemctl stop rtmp-failover-monitor rtmp-failover-obs rtmp-failover-xvfb ;;
  *)       echo "usage: $0 [install|status|logs|restart|stop]"; exit 1 ;;
esac
