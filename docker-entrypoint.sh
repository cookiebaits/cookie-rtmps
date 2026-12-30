#!/bin/bash
set -e

export SERVER_DOMAIN="${SERVER_DOMAIN:-localhost}"
export APP_NAME="${APP_NAME:-live}"
export YOUTUBE_DUAL_PUSH="${YOUTUBE_DUAL_PUSH:-false}"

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

mkdir -p /var/run/nginx /var/lock/nginx /tmp/nginx-client-body /etc/stunnel/conf.d /var/run/stunnel4 /var/log/stunnel4
chown -R stunnel4:stunnel4 /var/run/stunnel4 /var/log/stunnel4

# Ensure SSL cert exists before nginx -t runs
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
    sleep "$VALIDATOR_CHECK_INTERVAL_SECONDS"
    CURRENT_ATTEMPT=$((CURRENT_ATTEMPT + 1))
done

if [ "$VALIDATOR_READY" -eq 0 ]; then
    echo "ERROR: Stream key validator failed to start within ${MAX_WAIT_VALIDATOR_SECONDS}s."
    cat "$VALIDATOR_LOG"
    exit 1
fi

normalize_push_target() {
    local base_url="${1%/}"
    local stream_key="${2#/}"
    echo "${base_url}/${stream_key}"
}

derive_youtube_backup_url() {
    case "$1" in
        *a.rtmp.youtube.com*|*x.rtmp.youtube.com*) echo "rtmp://b.rtmp.youtube.com/live2?backup=1/" ;;
        *b.rtmp.youtube.com*) echo "rtmp://a.rtmp.youtube.com/live2/" ;;
        *127.0.0.1:19355*) echo "rtmp://127.0.0.1:19357/live2?backup=1/" ;;
        *127.0.0.1:19357*) echo "rtmp://127.0.0.1:19355/live2/" ;;
        *) echo "" ;;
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
        sed -i -E "s|^([[:space:]]*)#${marker}[[:space:]]*$|\1${replacement}\vert{}g" "$template_file"
    else
        sed -i -E "s|#${marker}([^A-Za-z0-9_]\vert{}$)|${replacement}\1\vert{}g" "$template_file"
    fi
}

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
                        sed -i -E "s|^([[:space:]]*)#${template_marker}[[:space:]]*$\vert{}\1${escaped_push}\n\1${escaped_backup}\vert{}g" "$TMP_TEMPLATE"
                    else
                        sed -i -E "s|#${template_marker}([^A-Za-z0-9_]|$)\vert{}${escaped_push}\n${escaped_backup}\1\vert{}g" "$TMP_TEMPLATE"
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
[ "$ENV_OK" -eq 0 ] && echo "Warning: No destination stream keys provided."
envsubst "$EXPORT_VARS" < "$TMP_TEMPLATE" > "$NGINX_CONF"
rm -f "$TMP_TEMPLATE"

# Expand space/comma-separated allow publish lines cleanly if present
python3 - "$NGINX_CONF" << 'PY_CLEAN'
import pathlib, re, sys
p = pathlib.Path(sys.argv[1])
lines = []
for line in p.read_text(encoding="utf-8", errors="ignore").splitlines():
    s = line.strip()
    indent = line[:len(line) - len(line.lstrip())]
    if re.match(r"^allow\s+publish\s*;$", s):
        continue
    m = re.match(r"^allow\s+publish\s+([^;]+);$", s)
    if m:
        parts = [tok.strip() for tok in m.group(1).replace(",", " ").split() if tok.strip()]
        if len(parts) > 1:
            for ip in parts:
                lines.append(f"{indent}allow publish {ip};")
            continue
    lines.append(line)
p.write_text("\n".join(lines) + "\n", encoding="utf-8")
PY_CLEAN

if [ -n "${DEBUG}" ]; then
    echo "--- Final Nginx Configuration (${NGINX_CONF}) ---"
    cat "$NGINX_CONF"
    echo "-------------------------------------------------"
fi

echo "Starting Stunnel..."
stunnel4 /etc/stunnel/stunnel.conf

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
                if certbot certonly --webroot -w /var/www/certbot -d "${SERVER_DOMAIN}" --non-interactive --agree-tos --register-unsafely-without-email; then
                    nginx -s reload
                else
                    sleep 1h
                    continue
                fi
            else
                certbot renew --webroot -w /var/www/certbot --quiet --post-hook "nginx -s reload" || true
            fi
            sleep 12h
        done
    ) &
fi

if [ "$(echo "${NOALBS_ENABLED:-false}" | tr '[:upper:]' '[:lower:]')" = "true" ]; then
    echo "Starting NOALBS background process..."
    python3 /app/noalbs/noalbs.py 2>&1 | tee -a /tmp/noalbs.log &
fi

echo "Starting Nginx..."
nginx -t
exec "$@"
