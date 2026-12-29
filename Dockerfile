#!/bin/bash
set -e

export SERVER_DOMAIN="${SERVER_DOMAIN:-localhost}"
export APP_NAME="${APP_NAME:-live}"
export YOUTUBE_DUAL_PUSH="${YOUTUBE_DUAL_PUSH:-true}"

# Cap CHUNK_SIZE at 4096 for strict YouTube Live stability
if [[ "${CHUNK_SIZE:-4096}" =~ ^[0-9]+$ ]] && [ "${CHUNK_SIZE:-4096}" -gt 4096 ]; then
    export CHUNK_SIZE="4096"
else
    export CHUNK_SIZE="${CHUNK_SIZE:-4096}"
fi

NGINX_TEMPLATE=/etc/nginx/nginx.conf.template
NGINX_CONF=/etc/nginx/nginx.conf
VALIDATOR_LOG=/tmp/validator.log
ENV_OK=0
MAX_WAIT_VALIDATOR_SECONDS=15
VALIDATOR_CHECK_INTERVAL_SECONDS=0.2

mkdir -p /var/run/nginx /var/lock/nginx /tmp/nginx-client-body /etc/stunnel/conf.d

echo "Starting stream key validation server..."
export PYTHONPATH="${PYTHONPATH:+${PYTHONPATH}:}/app"
gunicorn \
    --workers 1 \
    --bind 127.0.0.1:8080 \
    --log-level info \
    --access-logfile "$VALIDATOR_LOG" \
    --error-logfile "$VALIDATOR_LOG" \
    --chdir /app \
    stream_validator:app &
VALIDATOR_PID=$!
echo "Validator PID: $VALIDATOR_PID"

# --- Robust Validator Check ---
echo "Waiting for validator to be ready..."
VALIDATOR_READY=0
MAX_ATTEMPTS=$(awk -v max_wait="$MAX_WAIT_VALIDATOR_SECONDS" -v interval="$VALIDATOR_CHECK_INTERVAL_SECONDS" 'BEGIN {printf "%.0f", max_wait / interval}')
CURRENT_ATTEMPT=0

while [ "$CURRENT_ATTEMPT" -lt "$MAX_ATTEMPTS" ]; do
    if kill -0 "$VALIDATOR_PID" 2>/dev/null && curl -4 --fail --silent --connect-timeout 0.1 --max-time 0.4 http://127.0.0.1:8080/health > /dev/null; then
        echo "Validator is running and responding."
        VALIDATOR_READY=1
        break
    fi

    LOG_THROTTLE_ATTEMPTS=$(awk -v interval="$VALIDATOR_CHECK_INTERVAL_SECONDS" 'BEGIN {printf "%.0f", 1 / interval}')
    if [ $((CURRENT_ATTEMPT % LOG_THROTTLE_ATTEMPTS)) -eq 0 ] || [ "$CURRENT_ATTEMPT" -eq 0 ]; then
        ELAPSED_SECONDS_APPROX=$(awk -v current_attempt="$CURRENT_ATTEMPT" -v interval="$VALIDATOR_CHECK_INTERVAL_SECONDS" 'BEGIN {printf "%.1f", current_attempt * interval}')
        echo "Validator not ready yet, waiting... (${ELAPSED_SECONDS_APPROX}s / ${MAX_WAIT_VALIDATOR_SECONDS}s)"
    fi
    sleep "$VALIDATOR_CHECK_INTERVAL_SECONDS"
    CURRENT_ATTEMPT=$((CURRENT_ATTEMPT + 1))
done

if [ "$VALIDATOR_READY" -eq 0 ]; then
    ELAPSED_SECONDS_FINAL=$(awk -v current_attempt="$CURRENT_ATTEMPT" -v interval="$VALIDATOR_CHECK_INTERVAL_SECONDS" 'BEGIN {printf "%.1f", current_attempt * interval}')
    echo "ERROR: Stream key validator failed to start or respond within ${ELAPSED_SECONDS_FINAL}s (max ${MAX_WAIT_VALIDATOR_SECONDS}s)."
    echo "Check validator logs:"
    cat "$VALIDATOR_LOG"
    exit 1
fi
# --- End Validator Check ---

# --- URL Normalization & YouTube Backup Derivation ---
normalize_push_target() {
    local base_url="$1"
    local stream_key="$2"
    # Strip trailing slashes from URL and leading slashes from stream key, then join cleanly
    base_url="${base_url%/}"
    stream_key="${stream_key#/}"
    echo "${base_url}/${stream_key}"
}

derive_youtube_backup_url() {
    local primary_url="$1"
    case "$primary_url" in
        *a.rtmp.youtube.com*|*x.rtmp.youtube.com*)
            echo "rtmp://b.rtmp.youtube.com/live2?backup=1/"
            ;;
        *b.rtmp.youtube.com*)
            echo "rtmp://a.rtmp.youtube.com/live2/"
            ;;
        *127.0.0.1:19355*)
            echo "rtmp://127.0.0.1:19357/live2?backup=1/"
            ;;
        *127.0.0.1:19357*)
            echo "rtmp://127.0.0.1:19355/live2/"
            ;;
        *)
            echo ""
            ;;
    esac
}

escape_sed_replacement() {
    printf '%s' "$1" | sed 's/\\/\\\\/g; s/|/\\|/g; s/&/\\&/g'
}

replace_template_marker() {
    local template_file="$1"
    local marker="$2"
    local replacement="$3"
    if grep -qE "^[[:space:]]*#${marker}[[:space:]]*$" "$template_file"; then
        sed -i -E "s|^([[:space:]]*)#${marker}[[:space:]]*$|\1${replacement}|g" "$template_file"
    else
        sed -i -E "s|#${marker}([^A-Za-z0-9_]|$)|${replacement}\1|g" "$template_file"
    fi
}

# --- Configure Nginx based on Environment Variables ---
TMP_TEMPLATE=$(mktemp)
cp "$NGINX_TEMPLATE" "$TMP_TEMPLATE"

echo "Configuring Nginx push destinations..."

add_push() {
    local platform_name="$1"
    local env_key_var="$2"
    local env_url_var="$3"
    local template_marker="$4"
    local push_url="${!env_url_var}"
    local key_value="${!env_key_var}"

    if [ -n "$key_value" ]; then
        if [ -z "$push_url" ]; then
            echo "Warning: ${platform_name} key (${env_key_var}) is set, but URL (${env_url_var}) is empty. Skipping push."
            replace_template_marker "$TMP_TEMPLATE" "$template_marker" " "
        elif [ "$push_url" = "auto" ]; then
            echo "${platform_name} Auto-Pusher activated."
            ENV_OK=1
            replace_template_marker "$TMP_TEMPLATE" "$template_marker" " "
        else
            local normalized_target full_push escaped_push
            normalized_target=$(normalize_push_target "$push_url" "$key_value")
            full_push="push ${normalized_target};"
            escaped_push=$(escape_sed_replacement "$full_push")

            # Optional YouTube Dual-Ingest Redundancy (Primary + Backup simultaneously)
            if [ "$template_marker" = "youtube" ] && [ "$(echo "$YOUTUBE_DUAL_PUSH" | tr '[:upper:]' '[:lower:]')" = "true" ]; then
                local backup_base
                backup_base=$(derive_youtube_backup_url "$push_url")
                if [ -n "$backup_base" ]; then
                    local backup_target backup_push escaped_backup
                    backup_target=$(normalize_push_target "$backup_base" "$key_value")
                    backup_push="push ${backup_target};"
                    escaped_backup=$(escape_sed_replacement "$backup_push")
                    echo "${platform_name} activated (Dual-Ingest Primary + Backup)."
                    if grep -qE "^[[:space:]]*#${template_marker}[[:space:]]*$" "$TMP_TEMPLATE"; then
                        sed -i -E "s|^([[:space:]]*)#${template_marker}[[:space:]]*$|\1${escaped_push}\n\1${escaped_backup}|g" "$TMP_TEMPLATE"
                    else
                        sed -i -E "s|#${template_marker}([^A-Za-z0-9_]|$)|${escaped_push}\n${escaped_backup}\1|g" "$TMP_TEMPLATE"
                    fi
                    ENV_OK=1
                    return 0
                fi
            fi

            echo "${platform_name} activated."
            replace_template_marker "$TMP_TEMPLATE" "$template_marker" "$escaped_push"
            ENV_OK=1
        fi
    else
        replace_template_marker "$TMP_TEMPLATE" "$template_marker" " "
    fi
}

# Horizontal Pushes
add_push "Youtube"     "YOUTUBE_KEY"    "YOUTUBE_URL"    "youtube"
add_push "Facebook"    "FACEBOOK_KEY"   "FACEBOOK_URL"   "facebook"
add_push "Instagram"   "INSTAGRAM_KEY"  "INSTAGRAM_URL"  "instagram"
add_push "TikTok"      "TIKTOK_KEY"     "TIKTOK_URL"     "tiktok"
add_push "Twitch"      "TWITCH_KEY"     "TWITCH_URL"     "twitch"
add_push "Kick"        "KICK_KEY"       "KICK_URL"       "kick"
add_push "X (Twitter)" "X_KEY"          "X_URL"          "x"
add_push "Trovo"       "TROVO_KEY"      "TROVO_URL"      "trovo"
add_push "RTMP1"       "RTMP1_KEY"      "RTMP1_URL"      "rtmp1"
add_push "RTMP2"       "RTMP2_KEY"      "RTMP2_URL"      "rtmp2"
add_push "RTMP3"       "RTMP3_KEY"      "RTMP3_URL"      "rtmp3"

# Vertical Pushes
add_push "V-Youtube"     "V_YOUTUBE_KEY"   "V_YOUTUBE_URL"   "v_youtube"
add_push "V-Facebook"    "V_FACEBOOK_KEY"  "V_FACEBOOK_URL"  "v_facebook"
add_push "V-Instagram"   "V_INSTAGRAM_KEY" "V_INSTAGRAM_URL" "v_instagram"
add_push "V-TikTok"      "V_TIKTOK_KEY"    "V_TIKTOK_URL"    "v_tiktok"
add_push "V-Twitch"      "V_TWITCH_KEY"    "V_TWITCH_URL"    "v_twitch"
add_push "V-Kick"        "V_KICK_KEY"      "V_KICK_URL"      "v_kick"
add_push "V-X (Twitter)" "V_X_KEY"         "V_X_URL"         "v_x"
add_push "V-Trovo"       "V_TROVO_KEY"     "V_TROVO_URL"     "v_trovo"
add_push "V-RTMP1"       "V_RTMP1_KEY"     "V_RTMP1_URL"     "v_rtmp1"

EXPORT_VARS=$(compgen -e | sed 's/^/${/; s/$/}/' | tr '\n' ' ')
if [ "$ENV_OK" -eq 1 ]; then
    echo "Generating final Nginx configuration..."
else
    echo "Warning: No destination stream keys provided. Nginx will start, but no streams will be pushed, and no incoming streams will be accepted."
fi
envsubst "$EXPORT_VARS" < "$TMP_TEMPLATE" > "$NGINX_CONF"
rm -f "$TMP_TEMPLATE"

# --- Harden Nginx Config for Nginx 1.31.11 + YouTube Stability + Multi-IP Whitelists ---
python3 - "$NGINX_CONF" "$APP_NAME" << 'PY_NGINX_HARDEN'
import pathlib
import re
import subprocess
import sys

conf_path = pathlib.Path(sys.argv[1])
app_name = sys.argv[2]
orig = conf_path.read_text(encoding="utf-8", errors="ignore")

def normalize_rtmp_url(url):
    m = re.match(r"^(rtmps?://)(.*)$", url.strip())
    if not m:
        return url
    scheme, rest = m.group(1), m.group(2)
    rest = re.sub(r"/{2,}", "/", rest)
    rest = re.sub(r"(live2\?backup=1)([^/\s;])", r"\1/\2", rest)
    return scheme + rest

new_lines = []
for line in orig.splitlines():
    s = line.strip()
    indent = line[:len(line) - len(line.lstrip())]

    # Expand multi-IP/comma-separated allow publish directives and remove empty ones
    if re.match(r"^allow\s+publish\s*;$", s):
        continue
    m_allow = re.match(r"^allow\s+publish\s+([^;]+);$", s)
    if m_allow:
        parts = [tok.strip() for tok in m_allow.group(1).replace(",", " ").split() if tok.strip()]
        if len(parts) > 1:
            for ip in parts:
                new_lines.append(f"{indent}allow publish {ip};")
            continue

    # Enforce YouTube-safe RTMP server thresholds
    m_cs = re.match(r"^chunk_size\s+(\d+)\s*;$", s)
    if m_cs and int(m_cs.group(1)) > 4096:
        new_lines.append(f"{indent}chunk_size 4096;")
        continue

    m_to = re.match(r"^timeout\s+(\d+)s\s*;$", s)
    if m_to and int(m_to.group(1)) < 60:
        new_lines.append(f"{indent}timeout 60s;")
        continue

    m_ping = re.match(r"^ping\s+(\d+)s\s*;$", s)
    if m_ping and int(m_ping.group(1)) < 30:
        new_lines.append(f"{indent}ping 30s;")
        continue

    m_pt = re.match(r"^ping_timeout\s+(\d+)s\s*;$", s)
    if m_pt and int(m_pt.group(1)) < 15:
        new_lines.append(f"{indent}ping_timeout 15s;")
        continue

    m_dip = re.match(r"^drop_idle_publisher\s+(\d+)s\s*;$", s)
    if m_dip and int(m_dip.group(1)) < 60:
        new_lines.append(f"{indent}drop_idle_publisher 60s;")
        continue

    m_push = re.match(r"^push\s+(rtmps?://[^\s;]+)(.*);$", s)
    if m_push:
        fixed = normalize_rtmp_url(m_push.group(1))
        new_lines.append(f"{indent}push {fixed}{m_push.group(2)};")
        continue

    new_lines.append(line)

text = "\n".join(new_lines) + "\n"

# Ensure rtmp { server { ... } } contains anti-drop directives
m_srv = re.search(r"(rtmp\s*\{[^{}]*server\s*\{)", text, re.S)
if m_srv:
    srv_start = m_srv.end()
    next_app = text.find("application ", srv_start)
    srv_head = text[srv_start:next_app] if next_app != -1 else text[srv_start:srv_start + 500]
    srv_add = []
    for key_re, directive in [
        (r"\btimeout\s+\d+s\s*;", "timeout 60s;"),
        (r"\bping\s+\d+s\s*;", "ping 30s;"),
        (r"\bping_timeout\s+\d+s\s*;", "ping_timeout 15s;"),
        (r"\back_window\s+\d+\s*;", "ack_window 5000000;"),
        (r"\bmax_message\s+\S+\s*;", "max_message 16M;"),
    ]:
        if not re.search(key_re, srv_head):
            srv_add.append(f"        {directive}")
    if srv_add:
        text = text[:srv_start] + "\n" + "\n".join(srv_add) + text[srv_start:]

# Ensure primary & vertical applications enforce interleave, meta copy, and 1s push_reconnect
for target_app in (app_name, "vertical"):
    pat = re.compile(rf"(application\s+{re.escape(target_app)}\s*\{{)([^}}]*)\}}", re.S)
    m = pat.search(text)
    if not m:
        continue
    header, body = m.group(1), m.group(2)
    adds = []
    for key_re, directive in [
        (r"\binterleave\s+on\s*;", "interleave on;"),
        (r"\bmeta\s+copy\s*;", "meta copy;"),
        (r"\bpush_reconnect\s+\S+\s*;", "push_reconnect 1s;"),
    ]:
        if not re.search(key_re, body):
            adds.append(f"            {directive}")
    if adds:
        patched = header + body.rstrip() + "\n" + "\n".join(adds) + "\n        }"
        text = text[:m.start()] + patched + text[m.end():]

conf_path.write_text(text, encoding="utf-8")
res = subprocess.run(["nginx", "-t"], capture_output=True, text=True)
if res.returncode != 0:
    conf_path.write_text(orig, encoding="utf-8")
    sys.stderr.write(f"Warning: Reverted Nginx stability patch because nginx -t failed:\n{res.stderr}\n")
PY_NGINX_HARDEN

if [ -n "${DEBUG}" ]; then
    echo "--- Final Nginx Configuration (${NGINX_CONF}) ---"
    cat "$NGINX_CONF"
    echo "-------------------------------------------------"
fi

# --- Harden Stunnel (Ensure YouTube RTMPS 19355/19357 + Live DNS + TCP Keepalives) ---
python3 - << 'PY_STUNNEL_SETUP'
import pathlib
import re

stunnel_main = pathlib.Path("/etc/stunnel/stunnel.conf")
conf_d = pathlib.Path("/etc/stunnel/conf.d")
if not stunnel_main.exists():
    raise SystemExit(0)

main_text = stunnel_main.read_text(encoding="utf-8", errors="ignore")
uses_conf_d = bool(re.search(r"^\s*include\s*=\s*/etc/stunnel/conf\.d", main_text, re.M))

all_files = [stunnel_main]
if conf_d.is_dir():
    all_files.extend(sorted(conf_d.glob("*.conf")))

combined_text = "\n".join(p.read_text(encoding="utf-8", errors="ignore") for p in all_files)

# Ensure live DNS re-resolution (delay = yes) & TCP keepalives in existing client sections
for fpath in all_files:
    orig = fpath.read_text(encoding="utf-8", errors="ignore")
    parts = re.split(r"(?m)^(?=\[[^\]]+\])", orig)
    updated_parts = []
    modified = False
    for part in parts:
        if re.match(r"^\[[^\]]+\]", part) and re.search(r"^\s*client\s*=\s*yes\b", part, re.M):
            adds = []
            for key_re, line_val in [
                (r"^\s*delay\s*=", "delay = yes"),
                (r"^\s*TIMEOUTconnect\s*=", "TIMEOUTconnect = 15"),
                (r"^\s*TIMEOUTbusy\s*=", "TIMEOUTbusy = 600"),
                (r"^\s*socket\s*=\s*l:TCP_NODELAY", "socket = l:TCP_NODELAY=1"),
                (r"^\s*socket\s*=\s*r:TCP_NODELAY", "socket = r:TCP_NODELAY=1"),
                (r"^\s*socket\s*=\s*l:SO_KEEPALIVE", "socket = l:SO_KEEPALIVE=1"),
                (r"^\s*socket\s*=\s*r:SO_KEEPALIVE", "socket = r:SO_KEEPALIVE=1"),
            ]:
                if not re.search(key_re, part, re.M):
                    adds.append(line_val)
            if adds:
                part = part.rstrip() + "\n" + "\n".join(adds) + "\n\n"
                modified = True
        updated_parts.append(part)
    if modified:
        fpath.write_text("".join(updated_parts), encoding="utf-8")

# Add YouTube Primary (19355) and Backup (19357) RTMPS tunnels if not already present
yt_blocks = []
if not re.search(r"accept\s*=\s*(?:127\.0\.0\.1:)?19355\b", combined_text):
    yt_blocks.append(
        "[youtube-live]\n"
        "client = yes\n"
        "delay = yes\n"
        "accept = 127.0.0.1:19355\n"
        "connect = a.rtmps.youtube.com:443\n"
        "sni = a.rtmps.youtube.com\n"
        "verifyChain = no\n"
        "TIMEOUTconnect = 15\n"
        "TIMEOUTbusy = 600\n"
        "TIMEOUTidle = 43200\n"
        "socket = l:TCP_NODELAY=1\n"
        "socket = r:TCP_NODELAY=1\n"
        "socket = l:SO_KEEPALIVE=1\n"
        "socket = r:SO_KEEPALIVE=1\n"
    )
if not re.search(r"accept\s*=\s*(?:127\.0\.0\.1:)?19357\b", combined_text):
    yt_blocks.append(
        "[youtube-backup]\n"
        "client = yes\n"
        "delay = yes\n"
        "accept = 127.0.0.1:19357\n"
        "connect = b.rtmps.youtube.com:443\n"
        "sni = b.rtmps.youtube.com\n"
        "verifyChain = no\n"
        "TIMEOUTconnect = 15\n"
        "TIMEOUTbusy = 600\n"
        "TIMEOUTidle = 43200\n"
        "socket = l:TCP_NODELAY=1\n"
        "socket = r:TCP_NODELAY=1\n"
        "socket = l:SO_KEEPALIVE=1\n"
        "socket = r:SO_KEEPALIVE=1\n"
    )

if yt_blocks:
    payload = "\n".join(yt_blocks)
    if uses_conf_d:
        conf_d.mkdir(parents=True, exist_ok=True)
        (conf_d / "youtube.conf").write_text(payload, encoding="utf-8")
    else:
        stunnel_main.write_text(
            stunnel_main.read_text(encoding="utf-8", errors="ignore").rstrip() + "\n\n" + payload,
            encoding="utf-8",
        )
PY_STUNNEL_SETUP

echo "Starting Stunnel..."
stunnel4 /etc/stunnel/stunnel.conf

# --- SSL Initialization (Dummy Certificates) ---
if [ -n "$SERVER_DOMAIN" ]; then
    CERT_DIR="/etc/letsencrypt/live/${SERVER_DOMAIN}"
    if [ ! -f "${CERT_DIR}/fullchain.pem" ]; then
        echo "SSL certificate not found for ${SERVER_DOMAIN}. Generating dummy certificate..."
        mkdir -p "${CERT_DIR}"
        openssl req -x509 -nodes -days 1 -newkey rsa:2048 \
            -keyout "${CERT_DIR}/privkey.pem" \
            -out "${CERT_DIR}/fullchain.pem" \
            -subj "/CN=${SERVER_DOMAIN}"
        chmod 600 "${CERT_DIR}/privkey.pem" "${CERT_DIR}/fullchain.pem"
    fi
fi

# --- Certbot Renewal Loop ---
if [ -n "$SERVER_DOMAIN" ] && [ "$SERVER_DOMAIN" != "localhost" ]; then
    mkdir -p /var/www/certbot
    echo "Starting Certbot renewal background loop..."
    (
        while true; do
            FULLCHAIN="/etc/letsencrypt/live/${SERVER_DOMAIN}/fullchain.pem"
            IS_DUMMY=0
            if [ -f "$FULLCHAIN" ]; then
                ISSUER=$(openssl x509 -noout -issuer -in "$FULLCHAIN" 2>/dev/null || true)
                if [[ "$ISSUER" == *"/CN=${SERVER_DOMAIN}"* ]] || [[ "$ISSUER" == *"CN = ${SERVER_DOMAIN}"* ]]; then
                    IS_DUMMY=1
                fi
            fi

            if [ "$IS_DUMMY" -eq 1 ]; then
                echo "Dummy certificate detected. Attempting to obtain real certificate..."
                if certbot certonly --webroot -w /var/www/certbot -d "${SERVER_DOMAIN}" --non-interactive --agree-tos --register-unsafely-without-email; then
                    echo "Real certificate obtained successfully. Reloading Nginx."
                    nginx -s reload
                else
                    echo "Failed to obtain real certificate. Will retry in 1 hour."
                    sleep 1h
                    continue
                fi
            else
                echo "Checking for certificate renewal..."
                certbot renew --webroot -w /var/www/certbot --quiet --post-hook "nginx -s reload" || true
            fi
            sleep 12h
        done
    ) &
fi

# --- Start NOALBS ---
if [ "$(echo "${NOALBS_ENABLED:-true}" | tr '[:upper:]' '[:lower:]')" = "true" ]; then
    echo "Starting NOALBS background process..."
    python3 /app/noalbs/noalbs.py 2>&1 | tee -a /tmp/noalbs.log &
fi

echo "Starting Nginx..."
nginx -t
exec "$@"
