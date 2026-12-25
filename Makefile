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

.PHONY: all build install uninstall clean run-password ss-status ss-logs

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

ss-status:
	@systemctl status "$(SERVICE_NAME)" --no-pager -l || true

ss-logs:
	@journalctl -u "$(SERVICE_NAME)" -n 100 --no-pager

clean:
	cargo clean
