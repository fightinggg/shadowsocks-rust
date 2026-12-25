#!/usr/bin/env bash
set -euo pipefail

PORT="${PORT:-8388}"
METHOD="${METHOD:-aes-256-gcm}"
PASSWORD="${PASSWORD:-}"
SERVICE_NAME="${SERVICE_NAME:-shadowsocks-rust}"
SERVICE_USER="${SERVICE_USER:-shadowsocks-rust}"
CONFIG_DIR="${CONFIG_DIR:-/etc/shadowsocks-rust}"
CONFIG_FILE="${CONFIG_FILE:-${CONFIG_DIR}/server.json}"
BIN_DIR="${BIN_DIR:-/usr/local/bin}"
SYSTEMD_DIR="${SYSTEMD_DIR:-/etc/systemd/system}"
SS_RUST_VERSION="${SS_RUST_VERSION:-v1.25.0}"
FORCE_INSTALL="${FORCE_INSTALL:-0}"
OPEN_FIREWALL="${OPEN_FIREWALL:-1}"
DEFAULT_VERSION="v1.25.0"
TMP_DIR=""
TMP_CFG=""

cleanup() {
  if [[ -n "${TMP_DIR:-}" ]]; then
    rm -rf "$TMP_DIR"
  fi
  if [[ -n "${TMP_CFG:-}" && -f "${TMP_CFG:-}" ]]; then
    rm -f "$TMP_CFG"
  fi
  return 0
}
trap cleanup EXIT

log() { printf '[ss-rust] %s\n' "$*"; }
die() { printf '[ss-rust] ERROR: %s\n' "$*" >&2; exit 1; }

if [[ ! "$PORT" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
  die "PORT 必须是 1-65535 的数字，当前为: $PORT"
fi
[[ -n "$METHOD" ]] || die "METHOD 不能为空"
[[ "$SERVICE_NAME" =~ ^[A-Za-z0-9_.@-]+$ ]] || die "SERVICE_NAME 含非法字符: $SERVICE_NAME"
[[ "$SERVICE_USER" =~ ^[A-Za-z_][A-Za-z0-9_-]*$ ]] || die "SERVICE_USER 含非法字符: $SERVICE_USER"
if [[ "$PASSWORD" == *$'\n'* || "$PASSWORD" == *$'\r'* ]]; then
  die "PASSWORD 不能包含换行"
fi

# 非 root 时自动用 sudo 重新执行
if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 || die "需要 root 权限，请用 root 运行或先安装 sudo"
  SCRIPT_PATH="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
  exec sudo env \
    PORT="$PORT" METHOD="$METHOD" PASSWORD="$PASSWORD" \
    SERVICE_NAME="$SERVICE_NAME" SERVICE_USER="$SERVICE_USER" \
    CONFIG_DIR="$CONFIG_DIR" CONFIG_FILE="$CONFIG_FILE" \
    BIN_DIR="$BIN_DIR" SYSTEMD_DIR="$SYSTEMD_DIR" \
    SS_RUST_VERSION="$SS_RUST_VERSION" FORCE_INSTALL="$FORCE_INSTALL" \
    OPEN_FIREWALL="$OPEN_FIREWALL" \
    bash "$SCRIPT_PATH" "$@"
fi

export PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:${PATH:-}"

if [[ "$(uname -s)" != "Linux" ]]; then
  die "当前脚本仅支持 Linux（检测到 $(uname -s)）"
fi

detect_target() {
  case "$(uname -m)" in
    x86_64|amd64) echo "x86_64-unknown-linux-musl" ;;
    aarch64|arm64) echo "aarch64-unknown-linux-musl" ;;
    armv7l|armv7) echo "armv7-unknown-linux-musleabihf" ;;
    i386|i686) echo "i686-unknown-linux-musl" ;;
    *) die "不支持的 CPU 架构: $(uname -m)" ;;
  esac
}

download_bin() {
  command -v curl >/dev/null 2>&1 || die "缺少 curl，无法下载 shadowsocks-rust"
  command -v tar >/dev/null 2>&1 || die "缺少 tar，无法解压安装包"
  command -v xz >/dev/null 2>&1 || die "缺少 xz，请先安装 xz-utils / xz"
  command -v sha256sum >/dev/null 2>&1 || die "缺少 sha256sum，无法校验安装包"

  local target tmpdir base expected actual bin
  target="$(detect_target)"

  if [[ "$SS_RUST_VERSION" == "latest" ]]; then
    local latest
    latest="$(curl -fsSL --retry 3 --connect-timeout 10 \
      https://api.github.com/repos/shadowsocks/shadowsocks-rust/releases/latest \
      | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' \
      | head -n1 || true)"
    if [[ -n "$latest" ]]; then
      SS_RUST_VERSION="$latest"
    else
      log "无法查询 latest release，回退到 ${DEFAULT_VERSION}"
      SS_RUST_VERSION="$DEFAULT_VERSION"
    fi
  fi
  if [[ "$SS_RUST_VERSION" != v* ]]; then
    SS_RUST_VERSION="v${SS_RUST_VERSION}"
  fi

  log "下载 shadowsocks-rust ${SS_RUST_VERSION} (${target})"
  TMP_DIR="$(mktemp -d)"
  tmpdir="$TMP_DIR"

  base="https://github.com/shadowsocks/shadowsocks-rust/releases/download/${SS_RUST_VERSION}/shadowsocks-${SS_RUST_VERSION}.${target}.tar.xz"
  curl -fL --retry 3 --connect-timeout 15 -o "$tmpdir/ss.tar.xz" "$base" \
    || die "下载失败: $base"
  curl -fL --retry 3 --connect-timeout 15 -o "$tmpdir/ss.tar.xz.sha256" "${base}.sha256" \
    || die "下载校验文件失败: ${base}.sha256"

  expected="$(awk 'NR==1 {print $1}' "$tmpdir/ss.tar.xz.sha256")"
  actual="$(sha256sum "$tmpdir/ss.tar.xz" | awk '{print $1}')"
  [[ -n "$expected" && "$expected" == "$actual" ]] || die "安装包 sha256 校验失败"

  tar -xJf "$tmpdir/ss.tar.xz" -C "$tmpdir"
  mkdir -p "$BIN_DIR"
  for bin in ssserver sslocal ssurl ssmanager ssservice; do
    if [[ -f "$tmpdir/$bin" ]]; then
      install -m 0755 "$tmpdir/$bin" "$BIN_DIR/$bin"
    fi
  done
  [[ -x "$BIN_DIR/ssserver" ]] || die "安装失败：未找到 ssserver"
}

if [[ "$FORCE_INSTALL" == "1" || ! -x "$BIN_DIR/ssserver" ]]; then
  download_bin
else
  log "检测到已有 $BIN_DIR/ssserver，跳过下载（FORCE_INSTALL=1 可强制重装）"
fi
log "版本: $("$BIN_DIR/ssserver" --version 2>&1 | head -n1)"

# 复用已有密码（未显式指定 PASSWORD 且配置文件已存在时）
if [[ -z "$PASSWORD" && -f "$CONFIG_FILE" ]]; then
  PASSWORD="$(sed -n 's/^[[:space:]]*"password"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$CONFIG_FILE" | head -n1 || true)"
  if [[ -n "$PASSWORD" ]]; then
    log "复用现有配置中的密码: $CONFIG_FILE"
  fi
fi

if [[ -z "$PASSWORD" ]]; then
  if command -v openssl >/dev/null 2>&1; then
    PASSWORD="$(openssl rand -hex 16)"
  else
    PASSWORD="$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
  fi
  log "已生成随机密码"
fi

json_escape() {
  printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'
}

systemd_available=0
if [[ -d /run/systemd/system ]] && command -v systemctl >/dev/null 2>&1; then
  systemd_available=1
fi

mkdir -p "$CONFIG_DIR" "$(dirname "$CONFIG_FILE")"

SERVICE_GROUP=""
if (( systemd_available )); then
  if ! id -u "$SERVICE_USER" >/dev/null 2>&1; then
    command -v useradd >/dev/null 2>&1 || die "缺少 useradd，无法创建服务用户 ${SERVICE_USER}"
    nologin_bin="$(command -v nologin || true)"
    [[ -n "$nologin_bin" ]] || nologin_bin="/sbin/nologin"
    if ! getent group "$SERVICE_USER" >/dev/null 2>&1 && command -v groupadd >/dev/null 2>&1; then
      groupadd --system "$SERVICE_USER" || true
    fi
    if getent group "$SERVICE_USER" >/dev/null 2>&1; then
      useradd --system --no-create-home --shell "$nologin_bin" --gid "$SERVICE_USER" "$SERVICE_USER" \
        || die "创建服务用户 ${SERVICE_USER} 失败"
    else
      useradd --system --no-create-home --shell "$nologin_bin" "$SERVICE_USER" \
        || die "创建服务用户 ${SERVICE_USER} 失败"
    fi
  fi
  SERVICE_GROUP="$(id -gn "$SERVICE_USER")"
  chown "root:${SERVICE_GROUP}" "$CONFIG_DIR"
  chmod 0750 "$CONFIG_DIR"
fi

TMP_CFG="$(mktemp "${CONFIG_DIR}/.server.json.XXXXXX")"
PW_JSON="$(json_escape "$PASSWORD")"
METHOD_JSON="$(json_escape "$METHOD")"
cat > "$TMP_CFG" <<EOF
{
  "server": "0.0.0.0",
  "server_port": ${PORT},
  "password": "${PW_JSON}",
  "method": "${METHOD_JSON}",
  "mode": "tcp_and_udp",
  "timeout": 300
}
EOF

if (( systemd_available )); then
  chown "root:${SERVICE_GROUP}" "$TMP_CFG"
  chmod 0640 "$TMP_CFG"
else
  chmod 0600 "$TMP_CFG"
fi
mv -f "$TMP_CFG" "$CONFIG_FILE"
TMP_CFG=""

open_firewall() {
  [[ "$OPEN_FIREWALL" == "1" ]] || return 0
  if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
    ufw allow "${PORT}/tcp" >/dev/null || true
    ufw allow "${PORT}/udp" >/dev/null || true
    log "已放行 ufw 端口 ${PORT}/tcp 和 ${PORT}/udp"
  elif command -v firewall-cmd >/dev/null 2>&1 && firewall-cmd --state >/dev/null 2>&1; then
    firewall-cmd --permanent --add-port="${PORT}/tcp" >/dev/null || true
    firewall-cmd --permanent --add-port="${PORT}/udp" >/dev/null || true
    firewall-cmd --reload >/dev/null || true
    log "已放行 firewalld 端口 ${PORT}/tcp 和 ${PORT}/udp"
  else
    log "未检测到运行中的 ufw/firewalld；如果启用了本机防火墙或云安全组，请手动放行 ${PORT} TCP+UDP"
  fi
}

RUN_MODE=""
if (( systemd_available )); then
  unit_file="${SYSTEMD_DIR}/${SERVICE_NAME}.service"
  mkdir -p "$SYSTEMD_DIR"
  cat > "$unit_file" <<EOF
[Unit]
Description=Shadowsocks Rust Server (port ${PORT})
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
User=${SERVICE_USER}
Group=${SERVICE_GROUP}
ExecStart="${BIN_DIR}/ssserver" -c "${CONFIG_FILE}"
Restart=on-failure
RestartSec=3
LimitNOFILE=65535
AmbientCapabilities=CAP_NET_BIND_SERVICE
CapabilityBoundingSet=CAP_NET_BIND_SERVICE
NoNewPrivileges=true
PrivateTmp=true
ProtectSystem=full
ProtectHome=true

[Install]
WantedBy=multi-user.target
EOF
  chmod 0644 "$unit_file"

  systemctl daemon-reload
  systemctl enable "${SERVICE_NAME}.service" >/dev/null
  systemctl restart "${SERVICE_NAME}.service"
  sleep 1
  if ! systemctl is-active --quiet "${SERVICE_NAME}.service"; then
    systemctl status "${SERVICE_NAME}.service" --no-pager -l || true
    die "服务启动失败，查看日志: journalctl -u ${SERVICE_NAME} -n 50 --no-pager"
  fi
  RUN_MODE="systemd"
else
  PID_FILE="/run/${SERVICE_NAME}.pid"
  LOG_FILE="/var/log/${SERVICE_NAME}.log"
  if [[ -f "$PID_FILE" ]]; then
    old_pid="$(cat "$PID_FILE" 2>/dev/null || true)"
    if [[ -n "$old_pid" ]] && kill -0 "$old_pid" 2>/dev/null; then
      kill "$old_pid" 2>/dev/null || true
      sleep 1
    fi
  fi
  mkdir -p "$(dirname "$LOG_FILE")"
  nohup "$BIN_DIR/ssserver" -c "$CONFIG_FILE" >"$LOG_FILE" 2>&1 &
  new_pid=$!
  echo "$new_pid" > "$PID_FILE"
  sleep 1
  if ! kill -0 "$new_pid" 2>/dev/null; then
    cat "$LOG_FILE" || true
    die "ssserver 启动失败"
  fi
  log "当前环境没有运行 systemd，已用 nohup 后台启动（PID ${new_pid}，日志 ${LOG_FILE}）"
  RUN_MODE="nohup"
fi

open_firewall

if command -v ss >/dev/null 2>&1; then
  if ss -lntu 2>/dev/null | awk '{print $5}' | grep -Eq "[:.]${PORT}$"; then
    log "端口 ${PORT} 已在监听"
  else
    log "警告：未在 ss 输出中看到端口 ${PORT} 在监听，请检查服务日志"
  fi
fi

printf '\n'
printf 'Shadowsocks Rust 已安装并启动\n'
printf '  监听：0.0.0.0:%s（TCP + UDP）\n' "$PORT"
printf '  加密：%s\n' "$METHOD"
printf '  密码：%s\n' "$PASSWORD"
printf '  配置文件：%s\n' "$CONFIG_FILE"
if [[ "$RUN_MODE" == "systemd" ]]; then
  printf '  服务：%s.service（已设置开机自启）\n' "$SERVICE_NAME"
  printf '  状态：systemctl status %s --no-pager\n' "$SERVICE_NAME"
  printf '  日志：journalctl -u %s -f\n' "$SERVICE_NAME"
else
  printf '  进程：后台运行（PID 文件 /run/%s.pid）\n' "$SERVICE_NAME"
fi
printf '  客户端：填写服务器公网 IP、端口 %s、上述密码、加密方式 %s，并开启 UDP 转发\n' "$PORT" "$METHOD"