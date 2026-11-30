cat << 'NEW_BRIDGE_EOF' > /tmp/new_bridge.sh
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
ENV QT_QPA_PLATFORM=xcb

RUN printf 'Acquire::ForceIPv4 "true";\nAcquire::http::Timeout "15";\nAcquire::Retries "2";\n' > /etc/apt/apt.conf.d/99fast \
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
        libvlc5 \
        nginx-light \
        obs-studio \
        pulseaudio \
        python3 \
        python3-websockets \
        vlc-plugin-base \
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
OBS_BRIDGE_BITRATE = int(os.environ.get("OBS_BRIDGE_BITRATE", "6000"))
OBS_BRIDGE_RES = os.environ.get("OBS_BRIDGE_RES", "1920x1080")
OBS_BRIDGE_FPS = int(os.environ.get("OBS_BRIDGE_FPS", "60"))
OBS_BRIDGE_PRESET = os.environ.get("OBS_BRIDGE_PRESET", "ultrafast")
OBS_BRIDGE_X264_PROFILE = os.environ.get("OBS_BRIDGE_X264_PROFILE", "baseline")
OBS_BRIDGE_THREADS = max(1, int(os.environ.get("OBS_BRIDGE_THREADS", "1")))
INTERNAL_RTMP_PORT = os.environ.get("INTERNAL_RTMP_PORT", "19359")
CHUNK_SIZE = os.environ.get("CHUNK_SIZE", "8192")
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

# 2. OBS Encoding Profile (Advanced Mode -> deterministic obs_x264 CBR)
audio_bitrate = "128" if OBS_BRIDGE_THREADS == 1 else "160"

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
    "LowLatencyEnable": "true",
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

# Lightweight x264 options with 2-second VBV buffer to prevent motion-spike jitter
if OBS_BRIDGE_THREADS == 1:
    x264_opts = [
        "threads=1",
        "sliced-threads=0",
        "sync-lookahead=0",
        "rc-lookahead=0",
        "bframes=0",
        "scenecut=0",
        "aq-mode=0",
        "mbtree=0",
        "subme=0",
        "me=dia",
        "trellis=0",
        "weightp=0",
        "ref=1",
        "partitions=none",
        "8x8dct=0",
        "psy=0",
    ]
else:
    x264_opts = [
        f"threads={OBS_BRIDGE_THREADS}",
        "sync-lookahead=0",
        "rc-lookahead=0",
        "bframes=0",
        "scenecut=0",
        "aq-mode=0",
        "mbtree=0",
        "weightp=0",
    ]

if OBS_BRIDGE_X264_PROFILE == "baseline":
    x264_opts.append("cabac=0")

stream_encoder_json = {
    "bitrate": OBS_BRIDGE_BITRATE,
    "buffer_size": OBS_BRIDGE_BITRATE * 2,
    "keyint_sec": 2,
    "preset": OBS_BRIDGE_PRESET,
    "profile": OBS_BRIDGE_X264_PROFILE,
    "rate_control": "CBR",
    "tune": "zerolatency",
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

# 4. OBS Scene Collection: 'main' (RTMP feed) + 'brb' (Native lightweight FFmpeg Media Source, zero Chromium)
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
                "input_format": "flv",
                "ffmpeg_options": "rtmp_live=live",
                "buffering_mb": 2,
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

# 5. Local Nginx-RTMP Ingest Receiver (sync 300ms + 1000ms buffer prevents 60fps/AAC timestamp jitter)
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
        buflen 1000ms;
        timeout 10s;
        ping 5s;
        ping_timeout 5s;

        application {APP_NAME} {{
            live on;
            record off;
            meta copy;
            interleave off;
            wait_key on;
            wait_video on;
            sync 300ms;
            drop_idle_publisher 5s;
{allow_rules}{on_publish_directive}            allow play 127.0.0.1;
            deny play all;
        }}

        application vertical {{
            live on;
            record off;
            meta copy;
            interleave off;
            sync 300ms;
            drop_idle_publisher 5s;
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
LOW_BITRATE = float(os.environ.get("LOW_BITRATE", "1000"))
RESTORE_BITRATE = float(os.environ.get("RESTORE_BITRATE", str(LOW_BITRATE)))
LOW_FPS = float(os.environ.get("LOW_FPS", "15"))
BRB_VIDEO_URL = os.environ.get("BRB_VIDEO_URL", "https://filedn.com/lfh40bKbFfD5um9HDFNrJFR/brb.mp4")
BRB_VIDEO_LOOP = os.environ.get("BRB_VIDEO_LOOP", "true").lower() == "true"
CLOUD_BRB_TIMEOUT = int(os.environ.get("CLOUD_BRB_TIMEOUT", "300"))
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


def get_ingest_stats():
    """Poll Nginx-RTMP /stat XML and return dict with publishing, bitrates, bytes_in, fps, dropped, and name."""
    default = {
        "publishing": False,
        "bw_in_kbps": 0.0,
        "bw_video_kbps": None,
        "bytes_in": None,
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
                        fps_el = stream.find("./meta/video/frame_rate")
                        dropped_el = pub_client.find("dropped") if pub_client is not None else None

                        bw_bps = float(bw_el.text) if (bw_el is not None and bw_el.text) else 0.0
                        bw_video_kbps = (float(bw_vid_el.text) / 1000.0) if (bw_vid_el is not None and bw_vid_el.text) else None
                        bytes_in = int(bytes_el.text) if (bytes_el is not None and bytes_el.text) else None
                        sname = (sname_el.text or "").strip() if sname_el is not None else ""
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
    """Fast bitrate and effective FPS estimator using 1-second byte and drop deltas."""
    def __init__(self):
        self.prev_bytes = None
        self.prev_dropped = None
        self.prev_ts = None
        self.kbps_samples = collections.deque(maxlen=2)

    def reset(self):
        self.prev_bytes = None
        self.prev_dropped = None
        self.prev_ts = None
        self.kbps_samples.clear()

    def update(self, stats):
        now = time.monotonic()
        if not stats["publishing"]:
            self.reset()
            return 0.0, 0.0

        bytes_in = stats["bytes_in"]
        bw_in_kbps = stats["bw_in_kbps"]
        declared_fps = stats["declared_fps"] if stats["declared_fps"] > 0 else 30.0
        dropped = stats["dropped"]

        if self.prev_ts is None or bytes_in is None or (self.prev_bytes is not None and bytes_in < self.prev_bytes):
            self.prev_bytes = bytes_in
            self.prev_dropped = dropped
            self.prev_ts = now
            return bw_in_kbps, declared_fps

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
        return avg_kbps, effective_fps


class OBSClient:
    def __init__(self, host, port, password):
        self.uri = f"ws://{host}:{port}"
        self.password = password
        self.ws = None
        self.brb_mode = None
        self.brb_last_restart_at = 0.0
        self.brb_stall_since = None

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
        await self.call("SetCurrentProgramScene", {"sceneName": scene_name})
        current = await self.get_scene()
        if current != scene_name:
            raise RuntimeError(f"Scene switch verification failed: expected '{scene_name}', got '{current}'")

    async def get_input_kind(self, input_name):
        res = await self.call("GetInputSettings", {"inputName": input_name}, allow_error=True)
        if not res.get("requestStatus", {}).get("result", False):
            return ""
        return res.get("responseData", {}).get("inputKind", "")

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
            "cpu": float(st.get("cpuUsage", 0.0)),
            "render_drop": int(st.get("renderSkippedFrames", 0)),
            "encode_drop": int(st.get("outputSkippedFrames", 0)),
            "net_drop": int(out.get("outputSkippedFrames", 0)),
        }

    async def stop_rtmp_source(self):
        await self.call(
            "TriggerMediaInputAction",
            {
                "inputName": "RTMP_Ingest_Source",
                "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_STOP",
            },
            allow_error=True,
        )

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

    async def prepare_rtmp_source(self, active_stream_name):
        target_url = f"rtmp://127.0.0.1:{PORT_RTMP}/{APP_NAME}"
        if active_stream_name:
            target_url = f"{target_url}/{active_stream_name}"
        elif OBS_KEY:
            target_url = f"{target_url}/{OBS_KEY}"
        await self.call(
            "SetInputSettings",
            {
                "inputName": "RTMP_Ingest_Source",
                "inputSettings": {
                    "is_local_file": False,
                    "input": target_url,
                    "input_format": "flv",
                    "ffmpeg_options": "rtmp_live=live",
                    "buffering_mb": 2,
                    "reconnect_delay_sec": 1,
                    "restart_on_activate": True,
                    "close_when_inactive": True,
                    "clear_on_media_end": False,
                    "hw_decode": False,
                    "linear_alpha": False,
                },
                "overlay": False,
            },
            allow_error=True,
        )

    async def activate_main_scene(self, active_stream_name, wait_for_frame=False):
        """Prepare RTMP ingest cleanly before activating main scene to avoid double-restart flashes."""
        await self.prepare_rtmp_source(active_stream_name)
        current_scene = await self.get_scene()
        if current_scene != OBS_SCENE_LIVE:
            await self.set_scene(OBS_SCENE_LIVE)
        else:
            await self.call(
                "TriggerMediaInputAction",
                {
                    "inputName": "RTMP_Ingest_Source",
                    "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART",
                },
                allow_error=True,
            )

        await self.stop_brb_source()

        if wait_for_frame:
            restarted = False
            for idx in range(6):
                await asyncio.sleep(0.25)
                _, mstate = await self.get_rtmp_cursor()
                if mstate in ("OBS_MEDIA_STATE_PLAYING", "OBS_MEDIA_STATE_BUFFERING"):
                    break
                if idx == 2 and not restarted and mstate not in ("OBS_MEDIA_STATE_OPENING", "OBS_MEDIA_STATE_BUFFERING", "OBS_MEDIA_STATE_PLAYING"):
                    restarted = True
                    await self.call(
                        "TriggerMediaInputAction",
                        {
                            "inputName": "RTMP_Ingest_Source",
                            "mediaAction": "OBS_WEBSOCKET_MEDIA_INPUT_ACTION_RESTART",
                        },
                        allow_error=True,
                    )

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
        """Apply clean non-overlay ffmpeg_source settings for BRB MP4 playback."""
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
                "buffering_mb": 2,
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
        """Stop dead RTMP ingest, configure BRB MP4 cleanly, switch to BRB scene, and verify playback."""
        await self.stop_rtmp_source()
        preferred_mode = "local_cache" if has_cached_brb_file() else "remote_stream"
        input_kind = await self.get_input_kind(BRB_SOURCE_NAME)

        if input_kind == "ffmpeg_source":
            await self.configure_brb_source(preferred_mode)
            await self.set_scene(OBS_SCENE_BRB)
            await self.ensure_streaming()
            await asyncio.sleep(0.4)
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
            print(f"[NOALBS] BRB scene active (kind=ffmpeg_source, mode={preferred_mode}, state={mstate or 'starting'}, loop={BRB_VIDEO_LOOP}).", flush=True)
        else:
            await self.set_scene(OBS_SCENE_BRB)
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
            await obs.stop_rtmp_source()
            await obs.stop_brb_source()
            await obs.set_scene(OBS_SCENE_LIVE)
            print(
                f"[NOALBS] Connected to OBS WebSocket (STANDBY on '{OBS_SCENE_LIVE}'). "
                f"BRB='{OBS_SCENE_BRB}', Low=<={LOW_BITRATE:.0f}kbps, Restore>{RESTORE_BITRATE:.0f}kbps, "
                f"LowFPS<={LOW_FPS:.0f}, Loop={BRB_VIDEO_LOOP}, Timeout={CLOUD_BRB_TIMEOUT}s, "
                f"RawCacheReady={has_cached_brb_file()}",
                flush=True,
            )
            break
        except Exception as exc:
            print(f"[NOALBS] Waiting for OBS WebSocket ({exc})...", flush=True)
            await asyncio.sleep(2)

    tracker = IngestHealthTracker()
    state = "IDLE"  # IDLE (Standby on main) -> LIVE (main) <-> BRB (brb) -> IDLE (Offline Standby on main)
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

    while True:
        try:
            stats = get_ingest_stats()
            publishing = stats["publishing"]
            active_name = stats["name"]
            bw_video_kbps = stats["bw_video_kbps"]
            kbps, eff_fps = tracker.update(stats)
            now = time.monotonic()

            if state == "IDLE":
                if now < cooldown_until:
                    pass
                elif publishing:
                    print(
                        f"[NOALBS] RTMP/RTMPS signal received (stream='{active_name}', {kbps:.0f} kbps, {eff_fps:.0f} fps). "
                        f"Projecting on '{OBS_SCENE_LIVE}' and going ONLINE...",
                        flush=True,
                    )
                    await obs.activate_main_scene(active_name, wait_for_frame=True)
                    await obs.ensure_streaming()
                    state = "LIVE"
                    live_started_at = now
                    last_live_log_at = now
                    low_streak = 0
                    restore_streak = 0
                    zombie_streak = 0
                    brb_started_at = None
                    last_cursor = None
                    cursor_stall_streak = 0

            elif state == "LIVE":
                in_warmup = (now - (live_started_at or 0.0)) < 5.0
                low_fps_hit = (LOW_FPS > 0.0) and (eff_fps <= LOW_FPS)
                video_dead = (bw_video_kbps is not None) and (bw_video_kbps <= 100.0)

                if now - last_live_log_at >= 15.0:
                    tel = await obs.get_live_telemetry()
                    print(
                        f"[NOALBS] LIVE stats | ingest={kbps:.0f}kbps {eff_fps:.0f}fps | "
                        f"OBS={tel['fps']:.1f}fps cpu={tel['cpu']:.1f}% "
                        f"render_drop={tel['render_drop']} encode_drop={tel['encode_drop']} net_drop={tel['net_drop']}",
                        flush=True,
                    )
                    last_live_log_at = now

                media_dead = False
                if not in_warmup and publishing:
                    cursor, mstate = await obs.get_rtmp_cursor()
                    if mstate in ("OBS_MEDIA_STATE_ENDED", "OBS_MEDIA_STATE_STOPPED", "OBS_MEDIA_STATE_ERROR"):
                        media_dead = True
                        cursor_stall_streak += 1
                    elif cursor is not None and last_cursor is not None and (cursor - last_cursor) <= 50 and mstate == "OBS_MEDIA_STATE_PLAYING":
                        cursor_stall_streak += 1
                    else:
                        cursor_stall_streak = 0
                    last_cursor = cursor
                else:
                    cursor_stall_streak = 0

                if not publishing:
                    low_streak += 1
                    needed_streak = 2
                    reason = "stream disconnected"
                elif (not in_warmup) and (kbps <= LOW_BITRATE or low_fps_hit or video_dead or media_dead or cursor_stall_streak >= 3):
                    low_streak += 1
                    needed_streak = 3
                    if kbps <= LOW_BITRATE:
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

            elif state == "BRB":
                elapsed = now - (brb_started_at or now)
                fps_ok = (LOW_FPS <= 0.0) or (eff_fps > LOW_FPS)
                video_ok = (bw_video_kbps is None) or (bw_video_kbps > 100.0)

                # Drop dead half-open TCP publisher sockets so PC OBS can reconnect immediately
                if publishing and kbps < 10.0:
                    zombie_streak += 1
                    if zombie_streak >= 4:
                        print("[NOALBS] Dropping stalled/zombie ingest socket to allow clean reconnect.", flush=True)
                        drop_ingest_publisher()
                        zombie_streak = 0
                else:
                    zombie_streak = 0

                if publishing and (kbps > RESTORE_BITRATE) and fps_ok and video_ok:
                    restore_streak += 1
                    if restore_streak >= 2:
                        print(
                            f"[NOALBS] Connection/speed restored ({kbps:.0f} kbps, {eff_fps:.0f} fps). "
                            f"Switching back to '{OBS_SCENE_LIVE}'.",
                            flush=True,
                        )
                        await obs.activate_main_scene(active_name, wait_for_frame=False)
                        await obs.ensure_streaming()
                        state = "LIVE"
                        live_started_at = now
                        last_live_log_at = now
                        low_streak = 0
                        restore_streak = 0
                        zombie_streak = 0
                        brb_started_at = None
                else:
                    restore_streak = 0
                    if elapsed >= CLOUD_BRB_TIMEOUT:
                        print(
                            f"[NOALBS] BRB timeout ({CLOUD_BRB_TIMEOUT}s) expired. "
                            f"Disconnecting OBS stream, resetting to '{OBS_SCENE_LIVE}', and entering STANDBY.",
                            flush=True,
                        )
                        await obs.ensure_stopped()
                        await obs.stop_rtmp_source()
                        await obs.stop_brb_source()
                        drop_ingest_publisher()
                        await obs.set_scene(OBS_SCENE_LIVE)
                        tracker.reset()
                        state = "IDLE"
                        live_started_at = None
                        low_streak = 0
                        restore_streak = 0
                        zombie_streak = 0
                        brb_started_at = None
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

        scenes_data, _ = await call("GetSceneList")
        scene_names = [s["sceneName"] for s in scenes_data.get("scenes", [])]
        assert SCENE_LIVE in scene_names, f"Missing live scene '{SCENE_LIVE}' in {scene_names}"
        assert SCENE_BRB in scene_names, f"Missing brb scene '{SCENE_BRB}' in {scene_names}"
        print(f"OK:SCENES_VERIFIED:{SCENE_LIVE},{SCENE_BRB}")

        main_items, _ = await call("GetSceneItemList", {"sceneName": SCENE_LIVE})
        main_sources = [i["sourceName"] for i in main_items.get("sceneItems", [])]
        assert "RTMP_Ingest_Source" in main_sources, f"Missing RTMP_Ingest_Source in {main_sources}"
        print("OK:MAIN_SOURCE_VERIFIED")

        brb_items, _ = await call("GetSceneItemList", {"sceneName": SCENE_BRB})
        brb_sources = [i["sourceName"] for i in brb_items.get("sceneItems", [])]
        assert BRB_SOURCE_NAME in brb_sources, f"Missing {BRB_SOURCE_NAME} in {brb_sources}"
        brb_info, _ = await call("GetInputSettings", {"inputName": BRB_SOURCE_NAME})
        brb_kind = brb_info.get("inputKind", "unknown")
        print(f"OK:BRB_SOURCE_VERIFIED:{brb_kind}")

        svc, _ = await call("GetStreamServiceSettings")
        server_url = svc.get("streamServiceSettings", {}).get("server", "")
        assert f":{INTERNAL_PORT}/{APP_NAME}" in server_url, f"Unexpected OBS output server: {server_url}"
        print(f"OK:OBS_OUTPUT_RELAY:{server_url}")

        stats, _ = await call("GetStats")
        fps = stats.get("activeFps", 0.0)
        cpu = stats.get("cpuUsage", 0.0)
        render_skipped = stats.get("renderSkippedFrames", 0)
        print(f"OK:OBS_STATS:fps={fps:.1f},cpu={cpu:.1f}%,render_skipped={render_skipped}")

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
                        "buffering_mb": 2,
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

# Tune LLVMpipe software rendering threads to eliminate context switching on 1-core VPS
CPU_CORES=$(nproc 2>/dev/null || echo 1)
BRIDGE_THREADS="${OBS_BRIDGE_THREADS:-1}"
if [ "$CPU_CORES" -le 1 ] || [ "$BRIDGE_THREADS" -le 1 ]; then
    export LP_NUM_THREADS=0
elif [ "$CPU_CORES" -ge 4 ]; then
    export LP_NUM_THREADS=2
else
    export LP_NUM_THREADS=1
fi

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

# Ensure no stale OBS sentinel folder triggers Safe Mode prompt
rm -rf /root/.config/obs-studio/.sentinel

# Start Nginx-RTMP Ingest Receiver
nginx

# Start lightweight Xvfb virtual screen & PulseAudio
rm -f /tmp/.X99-lock /tmp/.X11-unix/X99
Xvfb :99 -screen 0 640x360x24 -ac +extension GLX +render -noreset >/tmp/xvfb.log 2>&1 &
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
NEW_BRIDGE_EOF
