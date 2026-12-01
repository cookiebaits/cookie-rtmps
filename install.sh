python3 - << 'VIDEO_PATCH_PY'
import pathlib, shutil, sys

p = pathlib.Path("install.sh")
if not p.exists():
    sys.exit("ERROR: install.sh not found in current directory.")

text = p.read_text(encoding="utf-8")
shutil.copy2(p, "install.sh.bak")

replacements = [
    # 1. Disable jerky LowLatency/NewSocketLoop so kernel BBR paces outgoing video smoothly
    (
        '''basic_ini["Output"] = {
    "Mode": "Advanced",
    "Reconnect": "true",
    "RetryDelay": "2",
    "MaxRetries": "25",
    "NewSocketLoopEnable": "true",
    "LowLatencyEnable": "true",
}''',
        '''basic_ini["Output"] = {
    "Mode": "Advanced",
    "Reconnect": "true",
    "RetryDelay": "2",
    "MaxRetries": "25",
    "NewSocketLoopEnable": "false",
    "LowLatencyEnable": "false",
}''',
        "OBS basic.ini socket pacing",
    ),
    # 2. Remove zerolatency stalls, enable async x264 frame pipeline + force-cfr + auto core scaling
    (
        '''# Lightweight x264 options with 2-second VBV buffer to prevent motion-spike jitter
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
}''',
        '''# Smooth CFR x264 options: async frame threading + 2s VBV buffer without zerolatency stalls
host_cores = os.cpu_count() or 1
effective_x264_threads = max(2, OBS_BRIDGE_THREADS, min(host_cores * 2, 6))
if host_cores <= 1:
    x264_opts = [
        f"threads={effective_x264_threads}",
        "sliced-threads=0",
        "sync-lookahead=2",
        "rc-lookahead=0",
        "force-cfr=1",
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
        f"threads={effective_x264_threads}",
        "sliced-threads=0",
        "sync-lookahead=2",
        "rc-lookahead=0",
        "force-cfr=1",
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
    "tune": "",
    "use_bufsize": True,
    "x264opts": " ".join(x264_opts),
}''',
        "OBS x264 anti-jitter encoder settings",
    ),
    # 3. Non-blocking Mesa llvmpipe threading + disable synthetic GLX VSync beat jitter
    (
        '''# Tune LLVMpipe software rendering threads to eliminate context switching on 1-core VPS
CPU_CORES=$(nproc 2>/dev/null || echo 1)
BRIDGE_THREADS="${OBS_BRIDGE_THREADS:-1}"
if [ "$CPU_CORES" -le 1 ] || [ "$BRIDGE_THREADS" -le 1 ]; then
    export LP_NUM_THREADS=0
elif [ "$CPU_CORES" -ge 4 ]; then
    export LP_NUM_THREADS=2
else
    export LP_NUM_THREADS=1
fi''',
        '''# Tune LLVMpipe software rendering for smooth non-blocking video cadence (no VSync jitter)
export vblank_mode=0
export MESA_NO_ERROR=1
export LP_PERF=no_mipmap
CPU_CORES=$(nproc 2>/dev/null || echo 1)
if [ "$CPU_CORES" -le 1 ]; then
    export LP_NUM_THREADS=1
elif [ "$CPU_CORES" -ge 4 ]; then
    export LP_NUM_THREADS=4
else
    export LP_NUM_THREADS=2
fi''',
        "Mesa llvmpipe video rendering",
    ),
]

for old, new, label in replacements:
    if old not in text:
        sys.exit(f"ERROR: Could not find expected block for '{label}'.")
    text = text.replace(old, new, 1)

# 4. Smooth RTMP video ingest buffering & PTS timestamps (both setup_obs.py and prepare_rtmp_source)
old_opt = '"ffmpeg_options": "rtmp_live=live",'
new_opt = '"ffmpeg_options": "rtmp_live=live rtmp_buffer=500 fflags=+genpts+discardcorrupt",'
if text.count(old_opt) != 2:
    sys.exit(f"ERROR: Expected 2 RTMP ffmpeg_options occurrences, found {text.count(old_opt)}.")
text = text.replace(old_opt, new_opt)

old_buf_block = '"ffmpeg_options": "rtmp_live=live rtmp_buffer=500 fflags=+genpts+discardcorrupt",\n                "buffering_mb": 2,'
new_buf_block = '"ffmpeg_options": "rtmp_live=live rtmp_buffer=500 fflags=+genpts+discardcorrupt",\n                "buffering_mb": 4,'
text = text.replace(old_buf_block, new_buf_block)

old_buf_block2 = '"ffmpeg_options": "rtmp_live=live rtmp_buffer=500 fflags=+genpts+discardcorrupt",\n                    "buffering_mb": 2,'
new_buf_block2 = '"ffmpeg_options": "rtmp_live=live rtmp_buffer=500 fflags=+genpts+discardcorrupt",\n                    "buffering_mb": 4,'
text = text.replace(old_buf_block2, new_buf_block2)

p.write_text(text, encoding="utf-8")
print("Patched install.sh video pipeline successfully (backup: install.sh.bak).")
VIDEO_PATCH_PY
bash -n install.sh && echo "SYNTAX_OK"
