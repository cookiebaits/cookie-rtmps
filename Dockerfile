FROM buildpack-deps:trixie

# Latest compatible module targets (Nginx 1.31.11 mainline + Debian 13 Trixie)
ENV DEBIAN_FRONTEND=noninteractive \
    PYTHONUNBUFFERED=1 \
    PIP_CACHE_DIR=/root/.cache/pip \
    PIP_PREFER_BINARY=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    PIP_DEFAULT_TIMEOUT=30 \
    PIP_RETRIES=3 \
    PIP_PROGRESS_BAR=off \
    NGINX_VERSION=1.31.11 \
    NGINX_RTMP_MODULE_VERSION=cookie-nginx-rtmp

ARG NGINX_SHA256=70a9423c0adb82c6092ce2aed7b724c0fb5a50ca15749b1be36f5d76eb19915e

# Global IPv4 preference (prevents pip3/curl IPv6 stalls) & fast dpkg/apt caching
RUN rm -f /etc/apt/apt.conf.d/docker-clean \
    && echo 'force-unsafe-io' > /etc/dpkg/dpkg.cfg.d/02apt-speedup \
    && printf 'Binary::apt::APT::Keep-Downloaded-Packages "true";\nAcquire::ForceIPv4 "true";\nAcquire::Languages "none";\nAcquire::http::Timeout "15";\nAcquire::Retries "2";\nDpkg::Use-Pty "0";\n' > /etc/apt/apt.conf.d/99fast \
    && echo 'precedence ::ffff:0:0/96  100' >> /etc/gai.conf

# Layer 1: System packages (BuildKit cached, never committed to image)
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends \
        ca-certificates \
        certbot \
        curl \
        ffmpeg \
        gettext-base \
        libpcre2-dev \
        libssl-dev \
        openssl \
        procps \
        python3 \
        python3-pip \
        stunnel4 \
        zlib1g-dev

# Layer 2: Python dependencies (--ignore-installed avoids Debian dist-packages RECORD errors)
RUN --mount=type=cache,target=/root/.cache/pip \
    pip3 install --break-system-packages --ignore-installed --prefer-binary --timeout 30 --retries 3 --progress-bar off \
        flask \
        gunicorn \
        requests \
        obsws-python \
        flask-session \
        twitchio \
        google-api-python-client \
        eventlet \
        flask-socketio \
        edge-tts

# Layer 3: Compile Nginx 1.31.11 + cookie-nginx-rtmp (cached source tarball + GCC 14 safe flags)
COPY cookie-nginx-rtmp /tmp/build/cookie-nginx-rtmp

RUN --mount=type=cache,target=/tmp/dl-cache \
    mkdir -p /tmp/build/nginx /etc/nginx /var/log/nginx /var/run/nginx /var/lock/nginx /tmp/nginx-client-body \
    && if [ ! -f "/tmp/dl-cache/nginx-${NGINX_VERSION}.tar.gz" ] || ! echo "${NGINX_SHA256}  /tmp/dl-cache/nginx-${NGINX_VERSION}.tar.gz" | sha256sum -c - >/dev/null 2>&1; then \
        curl -4 -fsSL "https://nginx.org/download/nginx-${NGINX_VERSION}.tar.gz" -o "/tmp/dl-cache/nginx-${NGINX_VERSION}.tar.gz"; \
    fi \
    && echo "${NGINX_SHA256}  /tmp/dl-cache/nginx-${NGINX_VERSION}.tar.gz" | sha256sum -c - \
    && tar -zxf "/tmp/dl-cache/nginx-${NGINX_VERSION}.tar.gz" -C /tmp/build/nginx \
    && cd "/tmp/build/nginx/nginx-${NGINX_VERSION}" \
    && ./configure \
        --sbin-path=/usr/local/sbin/nginx \
        --conf-path=/etc/nginx/nginx.conf \
        --error-log-path=/var/log/nginx/error.log \
        --pid-path=/var/run/nginx/nginx.pid \
        --lock-path=/var/lock/nginx/nginx.lock \
        --http-log-path=/var/log/nginx/access.log \
        --http-client-body-temp-path=/tmp/nginx-client-body \
        --with-http_ssl_module \
        --with-http_realip_module \
        --with-stream \
        --with-stream_ssl_module \
        --with-stream_ssl_preread_module \
        --with-threads \
        --with-cc-opt="-O2 -Wno-error -Wno-implicit-fallthrough -Wno-cast-function-type -Wno-incompatible-pointer-types -Wno-int-conversion -Wno-calloc-transposed-args" \
        --add-module=/tmp/build/cookie-nginx-rtmp \
    && make -s -j "$(getconf _NPROCESSORS_ONLN)" \
    && make -s install \
    && cp /tmp/build/cookie-nginx-rtmp/stat.xsl /usr/local/nginx/html/stat.xsl \
    && cp "/tmp/build/nginx/nginx-${NGINX_VERSION}/conf/mime.types" /etc/nginx/mime.types \
    && rm -rf /tmp/build

# Forward logs to Docker
RUN ln -sf /dev/stdout /var/log/nginx/access.log \
    && ln -sf /dev/stderr /var/log/nginx/error.log

# Static web & Nginx template assets (copied after Nginx build for instant rebuilds)
COPY chat.html /usr/local/nginx/html/chat.html
COPY nginx/nginx.conf.template /etc/nginx/nginx.conf.template

# Copy the validation server and supporting scripts
COPY stream_validator.py /app/stream_validator.py
COPY update_titles.py /app/update_titles.py
COPY tiktok_pusher.py /app/tiktok_pusher.py
COPY test_noalbs.py /app/test_noalbs.py
COPY noalbs /app/noalbs

# Config Stunnel
RUN mkdir -p /etc/stunnel/conf.d /var/run/stunnel4 /var/log/stunnel4 \
    && chown -R stunnel4:stunnel4 /var/run/stunnel4 /var/log/stunnel4
COPY stunnel/stunnel.conf /etc/stunnel/stunnel.conf
COPY stunnel/stunnel4 /etc/default/stunnel4

# Facebook Stunnel Port 19350
COPY stunnel/facebook.conf /etc/stunnel/conf.d/facebook.conf

# Instagram Stunnel Port 19351
COPY stunnel/instagram.conf /etc/stunnel/conf.d/instagram.conf

# TikTok Stunnel Port 19358
COPY stunnel/tiktok.conf /etc/stunnel/conf.d/tiktok.conf

# Kick Stunnel Port 19356
COPY stunnel/kick.conf /etc/stunnel/conf.d/kick.conf

# X Stunnel Port 19354
COPY stunnel/x.conf /etc/stunnel/conf.d/x.conf

# Define generic non-sensitive environment variables
ENV YOUTUBE_URL=rtmp://a.rtmp.youtube.com/live2/ \
    YOUTUBE_DUAL_PUSH=true \
    FACEBOOK_URL=rtmp://127.0.0.1:19350/rtmp/ \
    INSTAGRAM_URL=rtmp://127.0.0.1:19351/rtmp/ \
    TIKTOK_URL=rtmp://127.0.0.1:19358/s_v/ \
    TWITCH_URL=rtmp://ingest.global-contribute.live-video.net/app/ \
    TROVO_URL=rtmp://livepush.trovo.live/live/ \
    KICK_URL=rtmp://127.0.0.1:19356/kick/ \
    X_URL=rtmp://127.0.0.1:19354/x/ \
    APP_NAME=live \
    CHUNK_SIZE=4096

COPY docker-entrypoint.sh /docker-entrypoint.sh
RUN chmod +x /docker-entrypoint.sh

EXPOSE 1935 80 8081

ENTRYPOINT ["/docker-entrypoint.sh"]

CMD ["nginx", "-g", "daemon off;"]
