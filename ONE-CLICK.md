# 一键安装并启动密码认证 Shadowsocks 服务

在 Linux 服务器上执行：

```bash
make run-password PORT=8388
```

> GNU Make 的传参写法是 `变量=值`，不要写成 `-port 8388`，否则会被 make 当成它自己的命令行选项。
> 同时也兼容小写：`make run-password port=8388`。

执行后会：

1. 从官方 GitHub Release 下载对应架构的 `shadowsocks-rust`（默认 `v1.25.0`，musl 静态版）并做 sha256 校验；
2. 安装 `ssserver`（及 `sslocal`、`ssurl`、`ssmanager`、`ssservice`）到 `/usr/local/bin`；
3. 生成 `/etc/shadowsocks-rust/server.json` 配置，未传 `PASSWORD` 时自动生成随机密码；
4. 创建系统用户 `shadowsocks-rust`，写入并启用 `shadowsocks-rust.service`，设置为开机自启并立即启动；
5. 如果检测到运行中的 `ufw` 或 `firewalld`，自动放行对应端口的 TCP 和 UDP；
6. 输出端口、加密方式、密码和服务管理命令。

## 常用参数

| 变量 | 默认值 | 说明 |
|---|---|---|
| `PORT` / `port` | `8388` | 监听端口（TCP+UDP） |
| `METHOD` | `aes-256-gcm` | 加密方式 |
| `PASSWORD` | 随机生成 | 指定密码；不传则复用已有配置里的密码，首次运行自动生成 |
| `SERVICE_NAME` | `shadowsocks-rust` | systemd 服务名，例如设为 `shadowsocks` 时单元名为 `shadowsocks.service` |
| `SERVICE_USER` | `shadowsocks-rust` | 运行服务的系统用户 |
| `SS_RUST_VERSION` | `v1.25.0` | 版本号，支持 `latest` 或 `vX.Y.Z` |
| `FORCE_INSTALL` | `0` | 设为 `1` 强制重新下载安装二进制 |
| `OPEN_FIREWALL` | `1` | 设为 `0` 跳过 ufw/firewalld 自动放行 |

示例：

```bash
# 指定端口和加密方式
make run-password PORT=8443 METHOD=chacha20-ietf-poly1305

# 指定密码
make run-password PORT=8388 PASSWORD='my-strong-password'

# 强制重装并使用最新 release
make run-password FORCE_INSTALL=1 SS_RUST_VERSION=latest

# 查看服务状态和日志
make ss-status
make ss-logs

# 停止当前服务
make stop

# 查看全部可用命令
make help
```

## 注意

- 如果服务器启用了云厂商安全组（如腾讯云/阿里云），还需要在控制台放行对应的 TCP 和 UDP 端口。
- 默认使用独立服务名 `shadowsocks-rust` 和配置目录 `/etc/shadowsocks-rust`，不会覆盖已有的 `shadowsocks.service`。
- 在没有 systemd 的容器环境中，脚本会退回用 `nohup` 后台启动，此时不会配置开机自启。