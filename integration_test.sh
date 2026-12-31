#!/bin/bash
# integration_test.sh - Integration testing for CookieRTMPS

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

CONTAINER_NAME="cookie-rtmps"
FAILOVER_CONTAINER="cookie-rtmps-failover"
FAILURES=0

echo -e "${BLUE}=====================================${NC}"
echo -e "${BLUE}     CookieRTMPS Integration Test     ${NC}"
echo -e "${BLUE}=====================================${NC}"

echo -e "${YELLOW}Waiting 3 seconds for services to settle...${NC}"
sleep 3

pass() {
    echo -e "[${GREEN}PASSED${NC}]"
}

fail() {
    echo -e "[${RED}FAILED${NC}]"
    FAILURES=$((FAILURES + 1))
}

# 1. Check if core relay Docker container is running
echo -n "Checking Docker container '$CONTAINER_NAME'... "
if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null)" == "true" ]; then
    pass
else
    fail
    echo -e "${RED}Error: Container '$CONTAINER_NAME' is not running.${NC}"
    exit 1
fi

# 2. Check internal processes
check_process() {
    local proc=$1
    echo -n "Checking process '$proc' inside $CONTAINER_NAME... "
    if docker exec "$CONTAINER_NAME" pgrep -x "$proc" > /dev/null 2>&1 ||
       docker exec "$CONTAINER_NAME" pgrep -f "$proc" > /dev/null 2>&1; then
        pass
    else
        fail
    fi
}

check_process "nginx"
check_process "gunicorn"
check_process "stunnel4"

# 3. Validate Nginx config syntax
echo -n "Validating Nginx configuration syntax... "
if docker exec "$CONTAINER_NAME" nginx -t > /dev/null 2>&1; then
    pass
else
    fail
fi

# 4. Check Flask Health Endpoint
echo -n "Checking Flask Validator health endpoint... "
if docker exec "$CONTAINER_NAME" curl -s --fail http://127.0.0.1:8080/health > /dev/null; then
    pass
else
    fail
fi

# 5. Check Stunnel RTMPS listeners for Twitch & YouTube
for entry in "19353:Twitch" "19355:YouTube Primary" "19357:YouTube Backup"; do
    port="${entry%%:*}"
    label="${entry#*:}"
    echo -n "Checking Stunnel RTMPS listener ${port} (${label})... "
    if docker exec "$CONTAINER_NAME" python3 -c "import socket; s=socket.create_connection(('127.0.0.1', ${port}), 1); s.close()" 2>/dev/null; then
        pass
    else
        fail
    fi
done

# 6. Check Disconnection Protection (Failover Bridge or legacy NOALBS)
if [ "$(docker inspect -f '{{.State.Running}}' "$FAILOVER_CONTAINER" 2>/dev/null)" == "true" ]; then
    echo -n "Checking Failover Bridge controller ('$FAILOVER_CONTAINER')... "
    if docker exec "$FAILOVER_CONTAINER" test -f /tmp/failover.ready 2>/dev/null &&
       docker exec "$FAILOVER_CONTAINER" pgrep -f "failover_controller.py" > /dev/null 2>&1; then
        pass
    else
        fail
    fi

    echo -n "Checking Failover BRB asset (H.264 + AAC)... "
    BRB_TRACKS=$(docker exec "$FAILOVER_CONTAINER" ffprobe -v error -show_entries stream=codec_name -of csv=p=0 /app/data/failover/brb.mp4 2>/dev/null || true)
    if echo "$BRB_TRACKS" | grep -qx "h264" && echo "$BRB_TRACKS" | grep -qx "aac"; then
        pass
    else
        fail
    fi
else
    NOALBS_ENABLED=$(docker exec "$CONTAINER_NAME" printenv NOALBS_ENABLED 2>/dev/null || echo "false")
    if [ "$NOALBS_ENABLED" == "true" ]; then
        echo -n "Checking NOALBS process... "
        if docker exec "$CONTAINER_NAME" pgrep -f "noalbs.py" > /dev/null 2>&1; then
            pass
        else
            fail
        fi
    else
        echo -e "Disconnection protection is ${YELLOW}DISABLED${NC} (pure relay mode)."
    fi
fi

# 7. Run optional NOALBS Unit Tests only if present
if docker exec "$CONTAINER_NAME" test -f /app/test_noalbs.py 2>/dev/null; then
    echo -n "Running NOALBS component tests... "
    if docker exec "$CONTAINER_NAME" python3 /app/test_noalbs.py > /tmp/noalbs_test.log 2>&1; then
        pass
    else
        fail
        cat /tmp/noalbs_test.log 2>/dev/null || true
    fi
elif [ -f ./test_noalbs.py ]; then
    echo -n "Running local NOALBS component tests... "
    if python3 ./test_noalbs.py > /tmp/noalbs_test.log 2>&1; then
        pass
    else
        fail
        cat /tmp/noalbs_test.log 2>/dev/null || true
    fi
fi

# 8. Check Host RTMP Port
echo -n "Checking host port 1935 (RTMP)... "
if command -v ss &> /dev/null; then
    if ss -tuln | grep -qE ":1935(\s|$)"; then
        pass
    else
        fail
    fi
else
    echo -e "[${YELLOW}SKIPPED${NC}] (ss command not found)"
fi

echo -e "${BLUE}=====================================${NC}"
if [ "$FAILURES" -eq 0 ]; then
    echo -e "${GREEN}Integration Test Completed: ALL CHECKS PASSED.${NC}"
    echo -e "${BLUE}=====================================${NC}"
    exit 0
else
    echo -e "${RED}Integration Test Completed with ${FAILURES} failure(s).${NC}"
    echo -e "${BLUE}=====================================${NC}"
    exit 1
fi
