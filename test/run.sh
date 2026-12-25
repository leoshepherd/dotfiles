#!/usr/bin/env bash
# Builds a bare Arch container, runs install.sh in it and serves the resulting
# desktop over RDP on this machine only. The first build takes a while, because
# Caelestia is compiled from source.
#
#   test/run.sh        build, start and connect with xfreerdp3 if installed
#   test/run.sh stop   remove the container
#
# Keys: Alt+Return terminal, Alt+P Pear Desktop, Alt+W random wallpaper,
# Alt+Q close window
set -e

name=dotfiles-test
port=${RDP_PORT:-3389}
# GPU to render with: the first one that doesn't need the NVIDIA driver, which
# the container doesn't have
gpu=$RDP_GPU
for dev in /sys/class/drm/renderD*; do
    [ -n "$gpu" ] && break
    [ "$(basename "$(realpath "$dev/device/driver")")" = nvidia ] || gpu=/dev/dri/${dev##*/}
done

docker rm -f "$name" >/dev/null 2>&1 || true
[ "$1" = stop ] && exit

cd "$(dirname "$(realpath "$0")")/.."
docker build -t "$name" -f test/Dockerfile .

# Only on localhost, because this RDP server accepts any password
docker run -d --name "$name" --hostname archtest --device "$gpu" --shm-size 1g \
    -p "127.0.0.1:$port:3389" "$name" >/dev/null
echo "RDP is on 127.0.0.1:$port (any user and password, TLS security)"

if command -v xfreerdp3 >/dev/null; then
    sleep 3
    exec xfreerdp3 "/v:127.0.0.1:$port" /u:tester /p:tester /cert:ignore /sec:tls /size:1280x800
fi
