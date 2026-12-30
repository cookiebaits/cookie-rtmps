#!/bin/bash
set -e

export SERVER_DOMAIN="${SERVER_DOMAIN:-localhost}"
export APP_NAME="${APP_NAME:-live}"

# Cap CHUNK_SIZE at 4096 for strict YouTube Live stability
if [[ "${CHUNK_SIZE:-4096}" =~ ^[0-9]+$ ]] && [ "${CHUNK_SIZE:-4096}" -gt 4096 ]; then
    export CHUNK_SIZE="4096"
else
    export CHUNK_SIZE="${CHUNK_SIZE:-4096}"
fi

NGINX_TEMPLATE=/etc/nginx/nginx.conf.template
NGINX_CONF=/etc/nginx/nginx.conf
VALIDATOR_LOG=/tmp/validator.log

mkdir -p /var/run/nginx /var/lock/nginx /tmp/nginx-client-body /etc/stunnel/conf.d /var/run/stunnel4 /var/log/stunnel4
chown -R stunnel4:stunnel4 /var/run/stunnel4 /var/log/stunnel4

# Ensure SSL cert exists before nginx -t runs
if [ -n "$SERVER_DOMAIN" ]; then
    CERT_DIR="/etc/letsencrypt/live/${SERVER_DOMAIN}"
    if [ ! -f "${CERT_DIR}/fullchain.pem" ]; then
        echo "Generating dummy SSL certificate for ${SERVER_DOMAIN}..."
        mkdir -p "${CERT_DIR}"
        openssl req -x509 -nodes -days 1 -newkey rsa:2048 \
            -keyout "${CERT_DIR}/privkey.pem" \
            -out "${CERT_DIR}/fullchain.pem" \
            -subj "/CN=${SERVER_DOMAIN}" 2>/dev/null
        chmod 600 "${CERT_DIR}/privkey.pem" "${CERT_DIR}/fullchain.pem"
    fi
fi

# Start Stunnel and Stream Key Validator concurrently
echo "Starting Stunnel & stream key validator..."
stunnel4 /etc/stunnel/stunnel.conf

export PYTHONPATH="${PYTHONPATH:+${PYTHONPATH}:}/app"
gunicorn \
    --workers 1 \
    --threads 2 \
    --preload \
    --bind 127.0.0.1:8080 \
    --log-level warning \
    --error-logfile "$VALIDATOR_LOG" \
    --chdir /app \
    stream_validator:app &
VALIDATOR_PID=$!

# Render nginx.conf in a single fast pass while gunicorn boots
python3 - "$NGINX_TEMPLATE" "$NGINX_CONF" << 'PY_RENDER'
import os
import pathlib
import re
import sys

tpl_path, out_path = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
text = tpl_path.read_text(encoding="utf-8", errors="ignore")

PLATFORMS = [
    ("Youtube", "YOUTUBE_KEY", "YOUTUBE_URL", "youtube"),
    ("Facebook", "FACEBOOK_KEY", "FACEBOOK_URL", "facebook"),
    ("Instagram", "INSTAGRAM_KEY", "INSTAGRAM_URL", "instagram"),
    ("TikTok", "TIKTOK_KEY", "TIKTOK_URL", "tiktok"),
    ("Twitch", "TWITCH_KEY", "TWITCH_URL", "twitch"),
    ("Kick", "KICK_KEY", "KICK_URL", "kick"),
    ("X (Twitter)", "X_KEY", "X_URL", "x"),
    ("Trovo", "TROVO_KEY", "TROVO_URL", "trovo"),
    ("RTMP1", "RTMP1_KEY", "RTMP1_URL", "rtmp1"),
    ("RTMP2", "RTMP2_KEY", "RTMP2_URL", "rtmp2"),
    ("RTMP3", "RTMP3_KEY", "RTMP3_URL", "rtmp3"),
    ("V-Youtube", "V_YOUTUBE_KEY", "V_YOUTUBE_URL", "v_youtube"),
    ("V-Facebook", "V_FACEBOOK_KEY", "V_FACEBOOK_URL", "v_facebook"),
    ("V-Instagram", "V_INSTAGRAM_KEY", "V_INSTAGRAM_URL", "v_instagram"),
    ("V-TikTok", "V_TIKTOK_KEY", "V_TIKTOK_URL", "v_tiktok"),
    ("V-Twitch", "V_TWITCH_KEY", "V_TWITCH_URL", "v_twitch"),
    ("V-Kick", "V_KICK_KEY", "V_KICK_URL", "v_kick"),
    ("V-X (Twitter)", "V_X_KEY", "V_X_URL", "v_x"),
    ("V-Trovo", "V_TROVO_KEY", "V_TROVO_URL", "v_trovo"),
    ("V-RTMP1", "V_RTMP1_KEY", "V_RTMP1_URL", "v_rtmp1"),
]

def normalize_url(url):
    m = re.match(r"^(rtmps?://)(.*)$", url.strip())
    if not m:
        return url.strip()
    scheme, rest = m.group(1), re.sub(r"/{2,}", "/", m.group(2))
    rest = re.sub(r"(live2\?backup=1)([^/\s;])", r"\1/\2", rest)
    return scheme + rest

active = []
for label, key_var, url_var, marker in PLATFORMS:
    key_val = os.environ.get(key_var, "").strip()
    url_val = os.environ.get(url_var, "").strip()
    replacement = ""
    if key_val:
        if url_val == "auto":
            active.append(f"{label} (auto)")
        elif url_val:
            target = normalize_url(f"{url_val.rstrip('/')}/{key_val.lstrip('/')}")
            replacement = f"push {target};"
            active.append(label)
        else:
            print(f"Warning: {label} key set but {url_var} is empty; skipping.")

    line_pat = re.compile(rf"^([ \t]*)#{re.escape(marker)}[ \t]*$", re.M)
    if line_pat.search(text):
        text = line_pat.sub((lambda m, r=replacement: f"{m.group(1)}{r}" if r else ""), text)
    else:
        text = re.sub(rf"#{re.escape(marker)}(?![A-Za-z0-9_])", lambda _, r=replacement: r, text)

# Substitute ${VAR} placeholders cleanly without touching Nginx $variables
text = re.sub(r"\$\{([A-Za-z_][A-Za-z0-9_]*)\}", lambda m: os.environ.get(m.group(1), ""), text)

# Normalize push lines & expand multi-IP allow publish entries
out_lines = []
for line in text.splitlines():
    s = line.strip()
    indent = line[:len(line) - len(line.lstrip())]
    if re.match(r"^allow\s+publish\s*;$", s):
        continue
    m_allow = re.match(r"^allow\s+publish\s+([^;]+);$", s)
    if m_allow:
        parts = [tok.strip() for tok in m_allow.group(1).replace(",", " ").split() if tok.strip()]
        if len(parts) > 1:
            out_lines.extend(f"{indent}allow publish {ip};" for ip in parts)
            continue
    m_push = re.match(r"^push\s+(rtmps?://[^\s;]+)(.*);$", s)
    if m_push:
        out_lines.append(f"{indent}push {normalize_url(m_push.group(1))}{m_push.group(2)};")
        continue
    out_lines.append(line)

out_path.write_text("\n".join(out_lines) + "\n", encoding="utf-8")
if active:
    print("Active push targets: " + ", ".join(active))
else:
    print("Warning: No destination stream keys provided.")
PY_RENDER

# Wait for validator readiness (pure bash, 75 * 0.2s = 15s max)
VALIDATOR_READY=0
for _ in $(seq 1 75); do
    if kill -0 "$VALIDATOR_PID" 2>/dev/null && curl -4 -fsS --connect-timeout 0.1 --max-time 0.4 http://127.0.0.1:8080/health >/dev/null 2>&1; then
        VALIDATOR_READY=1
        break
    fi
    sleep 0.2
done

if [ "$VALIDATOR_READY" -eq 0 ]; then
    echo "ERROR: Stream key validator failed to start within 15s."
    cat "$VALIDATOR_LOG" 2>/dev/null || true
    exit 1
fi
echo "Validator ready."

if [ -n "${DEBUG}" ]; then
    echo "--- Final Nginx Configuration (${NGINX_CONF}) ---"
    cat "$NGINX_CONF"
    echo "-------------------------------------------------"
fi

if [ -n "$SERVER_DOMAIN" ] && [ "$SERVER_DOMAIN" != "localhost" ]; then
    mkdir -p /var/www/certbot
    (
        while true; do
            FULLCHAIN="/etc/letsencrypt/live/${SERVER_DOMAIN}/fullchain.pem"
            IS_DUMMY=0
            if [ -f "$FULLCHAIN" ]; then
                ISSUER=$(openssl x509 -noout -issuer -in "$FULLCHAIN" 2>/dev/null || true)
                [[ "$ISSUER" == *"/CN=${SERVER_DOMAIN}"* || "$ISSUER" == *"CN = ${SERVER_DOMAIN}"* ]] && IS_DUMMY=1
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

if [ "${NOALBS_ENABLED,,}" = "true" ]; then
    echo "Starting NOALBS background process..."
    python3 /app/noalbs/noalbs.py 2>&1 | tee -a /tmp/noalbs.log &
fi

echo "Starting Nginx..."
nginx -t
exec "$@"
