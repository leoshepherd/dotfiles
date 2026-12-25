#!/usr/bin/env bash
# Runs inside the test container: serves a Hyprland desktop over RDP
set -e

cd "$(dirname "$(realpath "$0")")"
export XDG_RUNTIME_DIR=/tmp/runtime
rm -rf "$XDG_RUNTIME_DIR"
mkdir -m 700 "$XDG_RUNTIME_DIR"

keys=$(mktemp -d)
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=dotfiles-test \
    -keyout "$keys/key.pem" -out "$keys/cert.pem" 2>/dev/null

weston --backend=rdp --renderer=gl --shell=kiosk --socket=rdp --idle-time=0 \
    --width=1280 --height=800 --no-resizeable \
    --rdp-tls-key="$keys/key.pem" --rdp-tls-cert="$keys/cert.pem" &
until [ -S "$XDG_RUNTIME_DIR/rdp" ]; do sleep 0.2; done

export WAYLAND_DISPLAY=rdp HYPRLAND_CONFIG=$PWD/hyprland.lua
exec dbus-run-session labwc -C "$PWD/labwc" -s Hyprland
