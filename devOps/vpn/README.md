# VPN 远程接入方案

## 方案对比

| 方案 | 优点 | 缺点 | 推荐场景 |
|------|------|------|---------|
| WireGuard | 性能高、配置简单、现代化 | 相对较新 | 首选方案 |
| OpenVPN | 成熟稳定、兼容性好 | 性能一般、配置复杂 | 传统企业 |
| Tailscale | 零配置、穿透NAT | 依赖第三方 | 小团队快速部署 |

## WireGuard 部署 (推荐)

### 服务端配置

```bash
# 安装 WireGuard
apt update && apt install -y wireguard

# 生成密钥对
wg genkey | tee /etc/wireguard/server_private.key | wg pubkey > /etc/wireguard/server_public.key
chmod 600 /etc/wireguard/server_private.key
```

### 服务端配置文件

```ini
# /etc/wireguard/wg0.conf
[Interface]
Address = 10.8.0.1/24
ListenPort = 51820
PrivateKey = <server_private_key>

# 开启转发
PostUp = iptables -A FORWARD -i wg0 -j ACCEPT; iptables -t nat -A POSTROUTING -o eth0 -j MASQUERADE
PostDown = iptables -D FORWARD -i wg0 -j ACCEPT; iptables -t nat -D POSTROUTING -o eth0 -j MASQUERADE

# 开发人员 - 张三
[Peer]
PublicKey = <client1_public_key>
AllowedIPs = 10.8.0.2/32

# 运维人员 - 李四
[Peer]
PublicKey = <client2_public_key>
AllowedIPs = 10.8.0.3/32

# 管理层 - 王五
[Peer]
PublicKey = <client3_public_key>
AllowedIPs = 10.8.0.4/32
```

### 启动服务

```bash
# 启动
systemctl enable wg-quick@wg0
systemctl start wg-quick@wg0

# 查看状态
wg show
```

### 客户端配置

```ini
# client.conf
[Interface]
PrivateKey = <client_private_key>
Address = 10.8.0.2/24
DNS = 10.8.0.1

[Peer]
PublicKey = <server_public_key>
Endpoint = vpn.company.com:51820
AllowedIPs = 10.0.0.0/8, 172.16.0.0/12
PersistentKeepalive = 25
```

## Docker 部署 WireGuard

```yaml
# docker-compose.yml
version: '3.8'

services:
  wireguard:
    image: linuxserver/wireguard
    container_name: wireguard
    cap_add:
      - NET_ADMIN
      - SYS_MODULE
    environment:
      - PUID=1000
      - PGID=1000
      - TZ=Asia/Shanghai
      - SERVERURL=vpn.company.com
      - SERVERPORT=51820
      - PEERS=dev1,dev2,ops1,manager1
      - PEERDNS=auto
      - INTERNAL_SUBNET=10.8.0.0
    volumes:
      - ./config:/config
      - /lib/modules:/lib/modules
    ports:
      - 51820:51820/udp
    sysctls:
      - net.ipv4.conf.all.src_valid_mark=1
    restart: unless-stopped
```

## 访问控制矩阵

| 角色 | VPN IP | 可访问资源 |
|------|--------|-----------|
| 开发人员 | 10.8.0.10-50 | GitLab, Jenkins, 开发K8s |
| 测试人员 | 10.8.0.51-70 | GitLab, 测试环境 |
| 运维人员 | 10.8.0.2-9 | 全部资源 |
| 管理层 | 10.8.0.71-80 | Grafana, 报表系统 |

## 防火墙规则

```bash
# 允许 VPN 端口
ufw allow 51820/udp

# VPN 用户访问内网
iptables -A FORWARD -i wg0 -o eth0 -j ACCEPT
iptables -A FORWARD -i eth0 -o wg0 -m state --state RELATED,ESTABLISHED -j ACCEPT

# 限制开发人员只能访问特定服务
iptables -A FORWARD -s 10.8.0.10/28 -d 10.0.0.100 -p tcp --dport 80 -j ACCEPT   # GitLab
iptables -A FORWARD -s 10.8.0.10/28 -d 10.0.0.101 -p tcp --dport 8080 -j ACCEPT # Jenkins
iptables -A FORWARD -s 10.8.0.10/28 -j DROP  # 其他全部拒绝
```

## 自动化脚本

### 添加新用户

```bash
#!/bin/bash
# add-vpn-user.sh

USER_NAME=$1
USER_IP=$2

if [ -z "$USER_NAME" ] || [ -z "$USER_IP" ]; then
    echo "Usage: $0 <username> <ip>"
    exit 1
fi

# 生成密钥
wg genkey | tee /etc/wireguard/clients/${USER_NAME}_private.key | wg pubkey > /etc/wireguard/clients/${USER_NAME}_public.key

PUBLIC_KEY=$(cat /etc/wireguard/clients/${USER_NAME}_public.key)

# 添加到服务端配置
cat >> /etc/wireguard/wg0.conf << EOF

# ${USER_NAME}
[Peer]
PublicKey = ${PUBLIC_KEY}
AllowedIPs = ${USER_IP}/32
EOF

# 重载配置
wg syncconf wg0 <(wg-quick strip wg0)

echo "User ${USER_NAME} added with IP ${USER_IP}"
```

