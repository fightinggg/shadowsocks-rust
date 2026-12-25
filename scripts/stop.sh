#!/usr/bin/env bash
set -euo pipefail

SERVICE_NAME="${SERVICE_NAME:-shadowsocks-rust}"
PID_FILE="${PID_FILE:-/run/${SERVICE_NAME}.pid}"

log() { printf '[ss-rust] %s\n' "$*"; }

if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 || { echo "[ss-rust] ERROR: 需要 root 权限，请用 root 运行或先安装 sudo" >&2; exit 1; }
  SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
  exec sudo env SERVICE_NAME="$SERVICE_NAME" PID_FILE="$PID_FILE" bash "$SCRIPT_PATH" "$@"
fi

stopped=0

if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then
  if systemctl is-active --quiet "${SERVICE_NAME}.service" 2>/dev/null; then
    systemctl stop "${SERVICE_NAME}.service"
    log "已停止 systemd 服务 ${SERVICE_NAME}.service"
    stopped=1
  elif systemctl cat "${SERVICE_NAME}.service" >/dev/null 2>&1; then
    log "systemd 服务 ${SERVICE_NAME}.service 当前未运行"
    stopped=1
  fi
fi

if [[ -f "$PID_FILE" ]]; then
  pid="$(cat "$PID_FILE" 2>/dev/null || true)"
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null || true
    for _ in 1 2 3 4 5; do
      kill -0 "$pid" 2>/dev/null || break
      sleep 0.2
    done
    if kill -0 "$pid" 2>/dev/null; then
      kill -9 "$pid" 2>/dev/null || true
    fi
    log "已停止后台进程 PID ${pid}"
    stopped=1
  fi
  rm -f "$PID_FILE"
fi

if (( stopped == 0 )); then
  log "未发现正在运行的 ${SERVICE_NAME} 服务或进程"
fi