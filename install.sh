#!/usr/bin/env bash
set -euo pipefail

# ==============================================================================
# VPS RTMP Server Installer with Zero-Transcode BRB Disconnection Protection
# Compatible with Ubuntu / Debian (CPU-only VPS friendly)
# ==============================================================================

if [[ $EUID -ne 0 ]]; then
    echo "Error: Please run this script as root (sudo bash install.sh)."
    exit 1
fi

INSTALL_DIR="/opt/rtmp-failover"
SERVICE_NAME="rtmp-watchdog"

echo "============================================================"
echo "  VPS RTMP Server & Failover Installer"
echo "============================================================"
echo ""

# 1. Core RTMP Configuration
read -rp "Enter your local ingest stream key (used in Desktop OBS) [default: stream]: " INGEST_KEY
INGEST_KEY="${INGEST_KEY:-stream}"

read -rp "Enable Disconnection Protection (VPS BRB Failover)? [y/N]: " ENABLE_DP
ENABLE_DP="${ENABLE_DP:-N}"

if [[ ! "$ENABLE_DP" =~ ^[Yy]$ ]]; then
    # ==========================================================================
    # STANDARD RTMP MODE (NO DISCONNECTION PROTECTION / NO EXTRA COMPONENTS)
    # ==========================================================================
    echo ""
    echo ">>> Installing standard Nginx-RTMP (Disconnection Protection DISABLED)..."

    read -rp "Optional: Destination RTMP URL + Key to push directly (leave blank for standalone ingest): " DIRECT_PUSH_URL

    # Stop and disable watchdog if it existed from a previous run
    if systemctl list-unit-files | grep -q "^${SERVICE_NAME}.service"; then
        systemctl stop "${SERVICE_NAME}" 2>/dev/null || true
        systemctl disable "${SERVICE_NAME}" 2>/dev/null || true
        rm -f "/etc/systemd/system/${SERVICE_NAME}.service"
        systemctl daemon-reload
    fi

    apt-get update -y
    apt-get install -y nginx libnginx-mod-rtmp

    # Backup existing nginx.conf once
    if [[ -f /etc/nginx/nginx.conf && ! -f /etc/nginx/nginx.conf.bak ]]; then
        cp /etc/nginx/nginx.conf /etc/nginx/nginx.conf.bak
    fi

    PUSH_DIRECTIVE=""
    if [[ -n "$DIRECT_PUSH_URL" ]]; then
        PUSH_DIRECTIVE="            push ${DIRECT_PUSH_URL};"
    fi

    cat << EOF > /etc/nginx/nginx.conf
load_module /usr/lib/nginx/modules/ngx_rtmp_module.so;

worker_processes auto;
events {
    worker_connections 1024;
}

rtmp {
    server {
        listen 1935;
        chunk_size 4096;

        application live {
            live on;
            record off;
${PUSH_DIRECTIVE}
        }
    }
}

http {
    sendfile off;
    tcp_nopush on;
    default_type application/octet-stream;

    server {
        listen 8080;
        location /stat {
            rtmp_stat all;
            allow 127.0.0.1;
            deny all;
        }
    }
}
EOF

    nginx -t
    systemctl enable nginx
    systemctl restart nginx

    if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
        ufw allow 1935/tcp >/dev/null 2>&1 || true
    fi

    VPS_IP=$(curl -s4 ifconfig.me || hostname -I | awk '{print $1}')
    echo ""
    echo "============================================================"
    echo "  Standard RTMP Setup Complete!"
    echo "============================================================"
    echo "  OBS Server URL : rtmp://${VPS_IP}:1935/live"
    echo "  OBS Stream Key : ${INGEST_KEY}"
    echo "  Failover Mode  : DISABLED (Standard RTMP only)"
    echo "============================================================"
    exit 0
fi

# ==============================================================================
# DISCONNECTION PROTECTION MODE (ZERO-TRANSCODE FFMPEG BRIDGE)
# ==============================================================================
echo ""
echo ">>> Configuring Zero-Transcode BRB Disconnection Protection..."
echo ""

read -rp "Destination RTMP URL (e.g. rtmp://live.twitch.tv/app/live_xxxx): " DEST_RTMP_URL
while [[ -z "$DEST_RTMP_URL" ]]; do
    read -rp "Destination RTMP URL cannot be empty. Enter full RTMP URL + Key: " DEST_RTMP_URL
done

read -rp "Direct URL to your BRB video (.mp4/.mkv/.mov): " BRB_VIDEO_URL
while [[ -z "$BRB_VIDEO_URL" ]]; do
    read -rp "BRB video URL cannot be empty. Enter direct video URL: " BRB_VIDEO_URL
done

echo ""
echo "--- Match Your Desktop OBS Output Settings (for seamless zero-CPU switching) ---"
read -rp "Desktop OBS Resolution (WxH) [default: 1920x1080]: " STREAM_RES
STREAM_RES="${STREAM_RES:-1920x1080}"
RES_W="${STREAM_RES%x*}"
RES_H="${STREAM_RES#*x}"

read -rp "Desktop OBS Framerate (FPS) [default: 30]: " STREAM_FPS
STREAM_FPS="${STREAM_FPS:-30}"

read -rp "Desktop OBS Audio Sample Rate (Hz) [default: 48000]: " AUDIO_RATE
AUDIO_RATE="${AUDIO_RATE:-48000}"

echo ""
echo "--- Disconnection & Timeout Parameters ---"
read -rp "Minimum bitrate threshold in kbps before triggering BRB [default: 400]: " MIN_BITRATE_KBPS
MIN_BITRATE_KBPS="${MIN_BITRATE_KBPS:-400}"

read -rp "Seconds below threshold/disconnected before switching to BRB [default: 5]: " DROP_GRACE_SEC
DROP_GRACE_SEC="${DROP_GRACE_SEC:-5}"

read -rp "Seconds of healthy bitrate required to switch back to Live [default: 3]: " RECOVER_SEC
RECOVER_SEC="${RECOVER_SEC:-3}"

read -rp "BRB Timeout in seconds before ending the stream completely [default: 300]: " BRB_TIMEOUT_SEC
BRB_TIMEOUT_SEC="${BRB_TIMEOUT_SEC:-300}"

echo ""
echo ">>> Installing dependencies (nginx, rtmp module, ffmpeg, python3, curl)..."
apt-get update -y
apt-get install -y nginx libnginx-mod-rtmp ffmpeg python3 curl

mkdir -p "${INSTALL_DIR}"

# Download and pre-encode BRB video ONCE so live failover uses almost 0% CPU
BRB_RAW="${INSTALL_DIR}/brb_raw.video"
BRB_TS="${INSTALL_DIR}/brb.ts"

echo ""
echo ">>> Downloading BRB video from URL..."
if ! curl -fSL --connect-timeout 20 "$BRB_VIDEO_URL" -o "$BRB_RAW"; then
    echo "Error: Failed to download BRB video from ${BRB_VIDEO_URL}"
    exit 1
fi

echo ">>> Pre-encoding BRB video to match ${RES_W}x${RES_H} @ ${STREAM_FPS}fps (${AUDIO_RATE}Hz AAC)..."
HAS_AUDIO=$(ffprobe -v error -select_streams a -show_entries stream=index -of csv=p=0 "$BRB_RAW" || true)
GOP_SIZE=$((STREAM_FPS * 2))

if [[ -n "$HAS_AUDIO" ]]; then
    ffmpeg -y -hide_banner -loglevel error -i "$BRB_RAW" \
        -vf "scale=${RES_W}:${RES_H}:force_original_aspect_ratio=decrease,pad=${RES_W}:${RES_H}:(ow-iw)/2:(oh-ih)/2,fps=${STREAM_FPS}" \
        -c:v libx264 -preset veryfast -profile:v main -pix_fmt yuv420p \
        -b:v 2500k -maxrate 2500k -bufsize 5000k \
        -g "${GOP_SIZE}" -keyint_min "${GOP_SIZE}" -sc_threshold 0 \
        -c:a aac -ar "${AUDIO_RATE}" -ac 2 -b:a 128k \
        -mpegts_flags +resend_headers -f mpegts "$BRB_TS"
else
    echo ">>> No audio track detected in BRB video. Injecting silent AAC track for RTMP stability..."
    ffmpeg -y -hide_banner -loglevel error -i "$BRB_RAW" \
        -f lavfi -i "anullsrc=channel_layout=stereo:sample_rate=${AUDIO_RATE}" \
        -shortest \
        -vf "scale=${RES_W}:${RES_H}:force_original_aspect_ratio=decrease,pad=${RES_W}:${RES_H}:(ow-iw)/2:(oh-ih)/2,fps=${STREAM_FPS}" \
        -c:v libx264 -preset veryfast -profile:v main -pix_fmt yuv420p \
        -b:v 2500k -maxrate 2500k -bufsize 5000k \
        -g "${GOP_SIZE}" -keyint_min "${GOP_SIZE}" -sc_threshold 0 \
        -c:a aac -ar "${AUDIO_RATE}" -ac 2 -b:a 128k \
        -mpegts_flags +resend_headers -f mpegts "$BRB_TS"
fi

rm -f "$BRB_RAW"
echo ">>> Pre-encoded BRB asset saved to ${BRB_TS}"

# Configure Nginx-RTMP (local ingest + localhost XML stats endpoint)
if [[ -f /etc/nginx/nginx.conf && ! -f /etc/nginx/nginx.conf.bak ]]; then
    cp /etc/nginx/nginx.conf /etc/nginx/nginx.conf.bak
fi

cat << 'EOF' > /etc/nginx/nginx.conf
load_module /usr/lib/nginx/modules/ngx_rtmp_module.so;

worker_processes auto;
events {
    worker_connections 1024;
}

rtmp {
    server {
        listen 1935;
        chunk_size 4096;

        application live {
            live on;
            record off;
            drop_idle_publisher 10s;
        }
    }
}

http {
    sendfile off;
    tcp_nopush on;
    default_type application/octet-stream;

    server {
        listen 127.0.0.1:8080;
        location /stat {
            rtmp_stat all;
            allow 127.0.0.1;
            deny all;
        }
    }
}
EOF

# Write JSON configuration safely via Python
INGEST_KEY="$INGEST_KEY" \
DEST_RTMP_URL="$DEST_RTMP_URL" \
BRB_TS="$BRB_TS" \
MIN_BITRATE_KBPS="$MIN_BITRATE_KBPS" \
DROP_GRACE_SEC="$DROP_GRACE_SEC" \
RECOVER_SEC="$RECOVER_SEC" \
BRB_TIMEOUT_SEC="$BRB_TIMEOUT_SEC" \
python3 - << 'PYEOF'
import json, os

config = {
    "ingest_key": os.environ["INGEST_KEY"],
    "dest_rtmp_url": os.environ["DEST_RTMP_URL"],
    "brb_ts_path": os.environ["BRB_TS"],
    "stat_url": "http://127.0.0.1:8080/stat",
    "local_udp_port": 10000,
    "min_bitrate_kbps": int(os.environ["MIN_BITRATE_KBPS"]),
    "drop_grace_sec": int(os.environ["DROP_GRACE_SEC"]),
    "recover_sec": int(os.environ["RECOVER_SEC"]),
    "brb_timeout_sec": int(os.environ["BRB_TIMEOUT_SEC"]),
}

with open("/opt/rtmp-failover/config.json", "w") as f:
    json.dump(config, f, indent=2)
PYEOF

# Write the lightweight Python Failover Watchdog
cat << 'EOF' > "${INSTALL_DIR}/watchdog.py"
#!/usr/bin/env python3
import json
import logging
import signal
import subprocess
import sys
import time
import urllib.request
import xml.etree.ElementTree as ET

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    stream=sys.stdout,
)
log = logging.getLogger("rtmp-watchdog")

CONFIG_PATH = "/opt/rtmp-failover/config.json"


class FailoverController:
    def __init__(self, cfg):
        self.cfg = cfg
        self.state = "IDLE"  # IDLE | LIVE | BRB
        self.publisher_proc = None
        self.feeder_proc = None
        self.session_start_mono = 0.0
        self.brb_start_mono = 0.0
        self.low_bw_streak = 0
        self.healthy_streak = 0
        self.running = True

    def stop_proc(self, proc, name):
        if proc and proc.poll() is None:
            log.info("Stopping %s (PID %d)...", name, proc.pid)
            proc.terminate()
            try:
                proc.wait(timeout=2)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait()

    def shutdown_all(self):
        self.stop_proc(self.feeder_proc, "feeder")
        self.feeder_proc = None
        self.stop_proc(self.publisher_proc, "publisher")
        self.publisher_proc = None

    def start_publisher(self):
        if self.publisher_proc and self.publisher_proc.poll() is None:
            return
        port = self.cfg["local_udp_port"]
        cmd = [
            "ffmpeg", "-hide_banner", "-loglevel", "warning",
            "-fflags", "+genpts+discardcorrupt",
            "-err_detect", "ignore_err",
            "-i", f"udp://127.0.0.1:{port}?overrun_nonfatal=1&fifo_size=50000000",
            "-c", "copy",
            "-f", "flv",
            self.cfg["dest_rtmp_url"],
        ]
        log.info("Starting persistent RTMP output publisher...")
        self.publisher_proc = subprocess.Popen(cmd)

    def current_ts_offset(self):
        return f"{max(0.0, time.monotonic() - self.session_start_mono):.3f}"

    def start_live_feeder(self):
        self.stop_proc(self.feeder_proc, "previous feeder")
        port = self.cfg["local_udp_port"]
        key = self.cfg["ingest_key"]
        offset = self.current_ts_offset()
        cmd = [
            "ffmpeg", "-hide_banner", "-loglevel", "warning",
            "-rw_timeout", "5000000",
            "-i", f"rtmp://127.0.0.1:1935/live/{key}",
            "-c", "copy",
            "-bsf:v", "dump_extra",
            "-mpegts_flags", "+resend_headers",
            "-output_ts_offset", offset,
            "-f", "mpegts",
            f"udp://127.0.0.1:{port}?pkt_size=1316",
        ]
        log.info("Switching to LIVE desktop feed (ts_offset=%ss)...", offset)
        self.feeder_proc = subprocess.Popen(cmd)

    def start_brb_feeder(self):
        self.stop_proc(self.feeder_proc, "previous feeder")
        port = self.cfg["local_udp_port"]
        offset = self.current_ts_offset()
        cmd = [
            "ffmpeg", "-hide_banner", "-loglevel", "warning",
            "-re", "-stream_loop", "-1",
            "-i", self.cfg["brb_ts_path"],
            "-c", "copy",
            "-bsf:v", "dump_extra",
            "-mpegts_flags", "+resend_headers",
            "-output_ts_offset", offset,
            "-f", "mpegts",
            f"udp://127.0.0.1:{port}?pkt_size=1316",
        ]
        log.info("Switching to BRB failover video (ts_offset=%ss)...", offset)
        self.feeder_proc = subprocess.Popen(cmd)

    def get_ingest_status(self):
        """Returns (is_publishing: bool, bitrate_kbps: float)"""
        try:
            with urllib.request.urlopen(self.cfg["stat_url"], timeout=2) as resp:
                xml_data = resp.read()
            root = ET.fromstring(xml_data)
            target_key = self.cfg["ingest_key"]
            for app in root.findall("./server/application"):
                name_el = app.find("name")
                if name_el is None or name_el.text != "live":
                    continue
                for stream in app.findall("./live/stream"):
                    s_name = stream.find("name")
                    if s_name is not None and s_name.text == target_key:
                        publishing = stream.find("publishing") is not None
                        bw_el = stream.find("bw_in")
                        bw_kbps = (int(bw_el.text) / 1000.0) if (bw_el is not None and bw_el.text) else 0.0
                        return publishing, bw_kbps
        except Exception as exc:
            log.warning("Failed to poll Nginx stat endpoint: %s", exc)
        return False, 0.0

    def run(self):
        min_bw = self.cfg["min_bitrate_kbps"]
        drop_grace = self.cfg["drop_grace_sec"]
        recover_sec = self.cfg["recover_sec"]
        brb_timeout = self.cfg["brb_timeout_sec"]

        log.info(
            "Watchdog started. Ingest key='%s', min_bitrate=%dkbps, drop_grace=%ds, recover=%ds, timeout=%ds",
            self.cfg["ingest_key"], min_bw, drop_grace, recover_sec, brb_timeout
        )

        while self.running:
            publishing, bw_kbps = self.get_ingest_status()
            is_healthy = publishing and (bw_kbps >= min_bw)

            if self.state == "IDLE":
                if is_healthy:
                    log.info("Desktop stream detected (%.0f kbps). Starting broadcast.", bw_kbps)
                    self.session_start_mono = time.monotonic()
                    self.low_bw_streak = 0
                    self.healthy_streak = 0
                    self.start_publisher()
                    time.sleep(0.5)
                    self.start_live_feeder()
                    self.state = "LIVE"

            elif self.state == "LIVE":
                # Restart publisher or live feeder if either crashed unexpectedly
                if self.publisher_proc and self.publisher_proc.poll() is not None:
                    log.warning("Output publisher exited unexpectedly. Restarting...")
                    self.start_publisher()

                if is_healthy:
                    self.low_bw_streak = 0
                    if self.feeder_proc and self.feeder_proc.poll() is not None:
                        log.warning("Live feeder exited while stream is healthy. Restarting...")
                        self.start_live_feeder()
                else:
                    self.low_bw_streak += 1
                    log.info(
                        "Degraded/missing ingest (publishing=%s, %.0f kbps) [%d/%ds]",
                        publishing, bw_kbps, self.low_bw_streak, drop_grace
                    )
                    if self.low_bw_streak >= drop_grace:
                        self.brb_start_mono = time.monotonic()
                        self.healthy_streak = 0
                        self.start_brb_feeder()
                        self.state = "BRB"

            elif self.state == "BRB":
                if self.publisher_proc and self.publisher_proc.poll() is not None:
                    log.warning("Output publisher exited during BRB. Restarting...")
                    self.start_publisher()

                if self.feeder_proc and self.feeder_proc.poll() is not None:
                    log.warning("BRB feeder exited unexpectedly. Restarting...")
                    self.start_brb_feeder()

                brb_elapsed = time.monotonic() - self.brb_start_mono

                if is_healthy:
                    self.healthy_streak += 1
                    log.info(
                        "Desktop stream recovering (%.0f kbps) [%d/%ds]",
                        bw_kbps, self.healthy_streak, recover_sec
                    )
                    if self.healthy_streak >= recover_sec:
                        self.low_bw_streak = 0
                        self.start_live_feeder()
                        self.state = "LIVE"
                else:
                    self.healthy_streak = 0
                    if brb_elapsed >= brb_timeout:
                        log.info(
                            "BRB timeout reached (%ds). Stopping BRB and ending stream.",
                            brb_timeout
                        )
                        self.shutdown_all()
                        self.low_bw_streak = 0
                        self.healthy_streak = 0
                        self.state = "IDLE"

            time.sleep(1)

        self.shutdown_all()
        log.info("Watchdog stopped cleanly.")


def main():
    with open(CONFIG_PATH, "r") as f:
        cfg = json.load(f)

    controller = FailoverController(cfg)

    def handle_sig(signum, frame):
        log.info("Received signal %d. Shutting down...", signum)
        controller.running = False

    signal.signal(signal.SIGTERM, handle_sig)
    signal.signal(signal.SIGINT, handle_sig)

    controller.run()


if __name__ == "__main__":
    main()
EOF

chmod +x "${INSTALL_DIR}/watchdog.py"

# Create systemd service
cat << EOF > "/etc/systemd/system/${SERVICE_NAME}.service"
[Unit]
Description=Zero-Transcode RTMP Disconnection Protection Watchdog
After=network.target nginx.service
Requires=nginx.service

[Service]
Type=simple
ExecStart=/usr/bin/python3 ${INSTALL_DIR}/watchdog.py
Restart=always
RestartSec=3
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF

# Validate and start services
nginx -t
systemctl daemon-reload
systemctl enable nginx "${SERVICE_NAME}"
systemctl restart nginx
systemctl restart "${SERVICE_NAME}"

# Open firewall port 1935 if UFW is active
if command -v ufw >/dev/null 2>&1 && ufw status | grep -q "Status: active"; then
    ufw allow 1935/tcp >/dev/null 2>&1 || true
fi

VPS_IP=$(curl -s4 ifconfig.me || hostname -I | awk '{print $1}')

echo ""
echo "============================================================"
echo "  RTMP Server + BRB Disconnection Protection Ready!"
echo "============================================================"
echo "  Desktop OBS Server : rtmp://${VPS_IP}:1935/live"
echo "  Desktop OBS Key    : ${INGEST_KEY}"
echo "  Destination RTMP   : ${DEST_RTMP_URL}"
echo "  Trigger Threshold  : < ${MIN_BITRATE_KBPS} kbps for ${DROP_GRACE_SEC}s"
echo "  Recovery Window    : >= ${MIN_BITRATE_KBPS} kbps for ${RECOVER_SEC}s"
echo "  BRB Timeout        : ${BRB_TIMEOUT_SEC}s (auto-ends stream)"
echo ""
echo "  Useful Commands:"
echo "    View live logs        : journalctl -u ${SERVICE_NAME} -f"
echo "    Force end stream now  : systemctl restart ${SERVICE_NAME}"
echo "    Edit settings         : nano ${INSTALL_DIR}/config.json"
echo "============================================================"
