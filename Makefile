PREFIX ?= /usr/local/bin
TARGET ?= debug

# 一键安装并启动密码认证 Shadowsocks 服务：
#   make run-password PORT=8388
# 也支持小写 port=8388、自定义 PASSWORD/METHOD/SERVICE_NAME 等，详见 ONE-CLICK.md
PORT ?= 8388
ifdef port
PORT := $(port)
endif
METHOD ?= aes-256-gcm
PASSWORD ?=
SERVICE_NAME ?= shadowsocks-rust
SERVICE_USER ?= shadowsocks-rust
CONFIG_DIR ?= /etc/shadowsocks-rust
CONFIG_FILE ?=
BIN_DIR ?= $(PREFIX)
SS_RUST_VERSION ?= v1.25.0
FORCE_INSTALL ?= 0
OPEN_FIREWALL ?= 1

export PORT METHOD PASSWORD SERVICE_NAME SERVICE_USER CONFIG_DIR CONFIG_FILE BIN_DIR
export SS_RUST_VERSION FORCE_INSTALL OPEN_FIREWALL

.PHONY: all build install uninstall clean run-password stop ss-status ss-logs help

all: build

build:
ifeq (${TARGET}, release)
	cargo build --release --features "full"
else
	cargo build --features "full"
endif

install:
	install -d ${DESTDIR}${PREFIX}
	install -m 755 target/${TARGET}/sslocal ${DESTDIR}${PREFIX}/sslocal
	install -m 755 target/${TARGET}/ssserver ${DESTDIR}${PREFIX}/ssserver
	install -m 755 target/${TARGET}/ssurl ${DESTDIR}${PREFIX}/ssurl
	install -m 755 target/${TARGET}/ssmanager ${DESTDIR}${PREFIX}/ssmanager
	install -m 755 target/${TARGET}/ssservice ${DESTDIR}${PREFIX}/ssservice

uninstall:
	rm ${DESTDIR}${PREFIX}/sslocal
	rm ${DESTDIR}${PREFIX}/ssserver
	rm ${DESTDIR}${PREFIX}/ssurl
	rm ${DESTDIR}${PREFIX}/ssmanager
	rm ${DESTDIR}${PREFIX}/ssservice

run-password:
	bash scripts/run-password.sh

stop:
	bash scripts/stop.sh

ss-status:
	@systemctl status "$(SERVICE_NAME)" --no-pager -l || true

ss-logs:
	@journalctl -u "$(SERVICE_NAME)" -n 100 --no-pager

help:
	@printf '%s\n' 'Shadowsocks Rust 常用命令:'
	@printf '%s\n' '  make run-password PORT=8388             一键安装并启动密码认证 SS 服务（默认 8388）'
	@printf '%s\n' '  make run-password PORT=8443 METHOD=chacha20-ietf-poly1305'
	@printf '%s\n' '  make run-password PORT=8388 PASSWORD=xxx'
	@printf '%s\n' '  make stop                               停止当前 SS 服务（systemd / nohup 自动识别）'
	@printf '%s\n' '  make ss-status                          查看 systemd 服务状态'
	@printf '%s\n' '  make ss-logs                            查看最近 100 行服务日志'
	@printf '%s\n' '  make build [TARGET=release]             编译 shadowsocks-rust'
	@printf '%s\n' '  make install [PREFIX=/usr/local/bin]    安装编译产物'
	@printf '%s\n' '  make uninstall                          卸载编译产物'
	@printf '%s\n' '  make clean                              清理编译缓存'
	@printf '%s\n' '  make help                               查看本帮助'
	@printf '\n%s\n' '常用变量:'
	@printf '%s\n' '  PORT=8388  METHOD=aes-256-gcm  PASSWORD=xxx  SERVICE_NAME=shadowsocks-rust'
	@printf '%s\n' '  SERVICE_USER=shadowsocks-rust  CONFIG_DIR=/etc/shadowsocks-rust'
	@printf '%s\n' '  SS_RUST_VERSION=v1.25.0  FORCE_INSTALL=0  OPEN_FIREWALL=1'
	@printf '\n%s\n' '示例: make run-password PORT=8388   /   make stop   /   make help'

clean:
	cargo clean
