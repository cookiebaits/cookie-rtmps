#!/bin/bash
set -e

export SERVER_DOMAIN="${SERVER_DOMAIN:-localhost}"

NGINX_TEMPLATE=/etc/nginx/nginx.conf.template
NGINX_CONF=/etc/nginx/nginx.conf
VALIDATOR_LOG=/tmp/validator.log
ENV_OK=0
MAX_WAIT_VALIDATOR_SECONDS=15 # Maximum seconds to wait for validator
VALIDATOR_CHECK_INTERVAL_SECONDS=0.2 # Check every 200ms

echo "Starting stream key validation server..."
export PYTHONPATH=$PYTHONPATH:/app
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

while [ $CURRENT_ATTEMPT -lt $MAX_ATTEMPTS ]; do
    if kill -0 $VALIDATOR_PID 2>/dev/null && curl --fail --silent --connect-timeout 0.1 --max-time 0.4 http://127.0.0.1:8080/health > /dev/null; then
        echo "Validator is running and responding."
        VALIDATOR_READY=1
        break
    fi

    LOG_THROTTLE_ATTEMPTS=$(awk -v interval="$VALIDATOR_CHECK_INTERVAL_SECONDS" 'BEGIN {printf "%.0f", 1 / interval}')
    if [ $((CURRENT_ATTEMPT % LOG_THROTTLE_ATTEMPTS)) -eq 0 ] || [ $CURRENT_ATTEMPT -eq 0 ]; then
        ELAPSED_SECONDS_APPROX=$(awk -v current_attempt="$CURRENT_ATTEMPT" -v interval="$VALIDATOR_CHECK_INTERVAL_SECONDS" 'BEGIN {printf "%.1f", current_attempt * interval}')
        echo "Validator not ready yet, waiting... (${ELAPSED_SECONDS_APPROX}s / ${MAX_WAIT_VALIDATOR_SECONDS}s)"
    fi
    sleep $VALIDATOR_CHECK_INTERVAL_SECONDS
    CURRENT_ATTEMPT=$((CURRENT_ATTEMPT + 1))
done

if [ $VALIDATOR_READY -eq 0 ]; then
    ELAPSED_SECONDS_FINAL=$(awk -v current_attempt="$CURRENT_ATTEMPT" -v interval="$VALIDATOR_CHECK_INTERVAL_SECONDS" 'BEGIN {printf "%.1f", current_attempt * interval}')
    echo "ERROR: Stream key validator failed to start or respond within ${ELAPSED_SECONDS_FINAL}s (max ${MAX_WAIT_VALIDATOR_SECONDS}s)."
    echo "Check validator logs:"
    cat "$VALIDATOR_LOG"
    exit 1
fi
# --- End Validator Check ---

# --- Normalize Push URLs (Auto-route RTMPS via Stunnel & ensure trailing slash) ---
normalize_push_url() {
    local url="$1"
    url="${url//$'\r'/}"
    url="$(echo "$url" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
    [ -z "$url" ] && echo "" && return 0
    [ "$url" = "auto" ] && echo "auto" && return 0

    case "$url" in
        rtmps://a.rtmps.youtube.com*|rtmps://x.rtmps.youtube.com*)
            url="rtmp://127.0.0.1:19355/live2/"
            ;;
        rtmps://b.rtmps.youtube.com*)
            url="rtmp://127.0.0.1:19357/live2?backup=1/"
            ;;
        rtmps://ingest.global-contribute.live-video.net*)
            url="rtmp://127.0.0.1:19353/app/"
            ;;
        rtmps://live-api-s.facebook.com*)
            url="rtmp://127.0.0.1:19350/rtmp/"
            ;;
        rtmps://live-upload.instagram.com*)
            url="rtmp://127.0.0.1:19351/rtmp/"
            ;;
        rtmps://va.pscp.tv*)
            url="rtmp://127.0.0.1:19354/x/"
            ;;
        rtmps://fa723fc1b171.global-contribute.live-video.net*)
            url="rtmp://127.0.0.1:19356/kick/"
            ;;
        rtmps://push.tiktok.com*)
            url="rtmp://127.0.0.1:19358/s_v/"
            ;;
    esac

    if [[ "$url" != *"playpath="* ]] && [[ "$url" != */ ]]; then
        url="${url}/"
    fi
    echo "$url"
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
    local raw_url="${!env_url_var}"
    local key_value="${!env_key_var}"

    key_value="${key_value//$'\r'/}"
    key_value="$(echo "$key_value" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s|^/||')"
    local push_url
    push_url="$(normalize_push_url "$raw_url")"

    if [ -n "$key_value" ]; then
        if [ -z "$push_url" ]; then
            echo "Warning: ${platform_name} key (${env_key_var}) is set, but URL (${env_url_var}) is empty. Skipping push."
            sed -i "s|#${template_marker}\b| |g" "$TMP_TEMPLATE"
        elif [ "$push_url" = "auto" ]; then
            echo "${platform_name} Auto-Pusher activated."
            ENV_OK=1
            sed -i "s|#${template_marker}\b| |g" "$TMP_TEMPLATE"
        else
            echo "${platform_name} activated -> ${push_url}***"
            local full_push="push ${push_url}${key_value};"
            local escaped_push
            escaped_push=$(echo "$full_push" | sed 's/\\/\\\\/g; s/|/\\|/g; s/&/\\&/g')
            sed -i "s|#${template_marker}\b|${escaped_push}|g" "$TMP_TEMPLATE"
            ENV_OK=1
        fi
    else
        sed -i "s|#${template_marker}\b| |g" "$TMP_TEMPLATE"
    fi
}

# Horizontal Pushes
add_push "Youtube"       "YOUTUBE_KEY"    "YOUTUBE_URL"    "youtube"
add_push "Facebook"      "FACEBOOK_KEY"   "FACEBOOK_URL"   "facebook"
add_push "Instagram"     "INSTAGRAM_KEY"  "INSTAGRAM_URL"  "instagram"
add_push "TikTok"        "TIKTOK_KEY"     "TIKTOK_URL"     "tiktok"
add_push "Twitch"        "TWITCH_KEY"     "TWITCH_URL"     "twitch"
add_push "Kick"          "KICK_KEY"       "KICK_URL"       "kick"
add_push "X (Twitter)"   "X_KEY"          "X_URL"          "x"
add_push "Trovo"         "TROVO_KEY"      "TROVO_URL"      "trovo"
add_push "RTMP1"         "RTMP1_KEY"      "RTMP1_URL"      "rtmp1"
add_push "RTMP2"         "RTMP2_KEY"      "RTMP2_URL"      "rtmp2"
add_push "RTMP3"         "RTMP3_KEY"      "RTMP3_URL"      "rtmp3"

# Vertical Pushes
add_push "V-Youtube"     "V_YOUTUBE_KEY"   "V_YOUTUBE_URL"   "v_youtube"
add_push "V-Facebook"    "V_FACEBOOK_KEY"  "V_FACEBOOK_URL"  "v_facebook"
add_push "V-Instagram"   "V_INSTAGRAM_KEY" "V_INSTAGRAM_URL" "v_instagram"
add_push "V-TikTok"      "V_TIKTOK_KEY"    "V_TIKTOK_URL"    "v_tiktok"
add_push "V-Twitch"      "V_TWITCH_KEY"    "V_TWITCH_URL"    "v_twitch"
add_push "V-Kick"        "V_KICK_KEY"      "V_KICK_URL"      "v_kick"
add_push "V-X (Twitter)" "V_X_KEY"         "V_X_URL"         "v_x"
add_push "V-RTMP1"       "V_RTMP1_KEY"     "V_RTMP1_URL"     "v_rtmp1"

if [ $ENV_OK -eq 1 ]; then
    echo "Generating final Nginx configuration..."
else
    echo "Warning: No destination stream keys provided. Nginx will start, but no streams will be pushed, and no incoming streams will be accepted."
fi

EXPORT_VARS=$(printf '${%s} ' $(env | cut -d= -f1))
envsubst "$EXPORT_VARS" < "$TMP_TEMPLATE" > "$NGINX_CONF"
rm -f "$TMP_TEMPLATE"

if [ -n "${DEBUG}" ]; then
    echo "--- Final Nginx Configuration (${NGINX_CONF}) ---"
    cat "$NGINX_CONF"
    echo "-------------------------------------------------"
fi

# --- Ensure Stunnel RTMPS Service Definitions (including YouTube Primary/Backup & Twitch with SNI) ---
echo "Configuring Stunnel RTMPS tunnels..."
mkdir -p /var/run/stunnel4 /var/log/stunnel4 /etc/stunnel/conf.d
rm -f /var/run/stunnel4/stunnel.pid
chown -R stunnel4:stunnel4 /var/run/stunnel4 /var/log/stunnel4 2>/dev/null || true

python3 - << 'PY_STUNNEL_EOF'
import pathlib
import re

conf_dir = pathlib.Path("/etc/stunnel/conf.d")
conf_dir.mkdir(parents=True, exist_ok=True)

services = {
    "19350": ("fb-live", "live-api-s.facebook.com", "443"),
    "19351": ("ig-live", "live-upload.instagram.com", "443"),
    "19353": ("twitch-live", "ingest.global-contribute.live-video.net", "443"),
    "19354": ("x-live", "va.pscp.tv", "443"),
    "19355": ("youtube-primary", "a.rtmps.youtube.com", "443"),
    "19356": ("kick-live", "fa723fc1b171.global-contribute.live-video.net", "443"),
    "19357": ("youtube-backup", "b.rtmps.youtube.com", "443"),
    "19358": ("tiktok-live", "push.tiktok.com", "443"),
}

existing_ports = set()

for conf_file in sorted(conf_dir.glob("*.conf")):
    text = conf_file.read_text(encoding="utf-8", errors="ignore")
    lines = text.splitlines()
    out = []
    cur_connect_host = None
    cur_has_sni = False
    cur_has_verify = False
    in_section = False

    def flush_missing_opts():
        if in_section and cur_connect_host:
            if not cur_has_sni:
                out.append(f"sni = {cur_connect_host}")
            if not cur_has_verify:
                out.append("verifyChain = no")

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            flush_missing_opts()
            in_section = True
            cur_connect_host = None
            cur_has_sni = False
            cur_has_verify = False
            out.append(line)
            continue

        m_accept = re.match(r"^accept\s*=\s*(?:[^:]+:)?(\d+)\s*$", stripped)
        if m_accept:
            existing_ports.add(m_accept.group(1))

        m_connect = re.match(r"^connect\s*=\s*([^:\s]+):(\d+)\s*$", stripped)
        if m_connect:
            cur_connect_host = m_connect.group(1)

        if re.match(r"^sni\s*=", stripped, re.IGNORECASE):
            cur_has_sni = True
        if re.match(r"^verifyChain\s*=", stripped, re.IGNORECASE):
            cur_has_verify = True

        out.append(line)

    flush_missing_opts()
    new_text = "\n".join(out) + "\n"
    if new_text != text:
        conf_file.write_text(new_text, encoding="utf-8")

missing_blocks = []
for port, (name, host, rport) in services.items():
    if port not in existing_ports:
        missing_blocks.append(
            f"[{name}]\n"
            f"client = yes\n"
            f"accept = 127.0.0.1:{port}\n"
            f"connect = {host}:{rport}\n"
            f"sni = {host}\n"
            f"verifyChain = no\n"
        )

auto_conf = conf_dir / "99-auto-rtmps.conf"
if missing_blocks:
    auto_conf.write_text("\n".join(missing_blocks), encoding="utf-8")
elif auto_conf.exists():
    auto_conf.unlink()
PY_STUNNEL_EOF

echo "Starting Stunnel..."
if ! stunnel4 /etc/stunnel/stunnel.conf; then
    echo "ERROR: Stunnel failed to start. Stunnel log:"
    cat /var/log/stunnel4/stunnel.log 2>/dev/null || true
    exit 1
fi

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
                ISSUER=$(openssl x509 -noout -issuer -in "$FULLCHAIN")
                if [[ "$ISSUER" == *"/CN=${SERVER_DOMAIN}"* ]] || [[ "$ISSUER" == *"CN = ${SERVER_DOMAIN}"* ]]; then
                    IS_DUMMY=1
                fi
            fi

            if [ $IS_DUMMY -eq 1 ]; then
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
                certbot renew --webroot -w /var/www/certbot --quiet --post-hook "nginx -s reload"
            fi
            sleep 12h
        done
    ) &
fi

# --- Start NOALBS (only if explicitly enabled inside relay container) ---
if [ "$(echo "${NOALBS_ENABLED:-false}" | tr '[:upper:]' '[:lower:]')" = "true" ]; then
    echo "Starting NOALBS background process..."
    python3 /app/noalbs/noalbs.py 2>&1 | tee -a /tmp/noalbs.log &
fi

echo "Validating Nginx configuration..."
nginx -t

echo "Starting Nginx..."
exec "$@"
