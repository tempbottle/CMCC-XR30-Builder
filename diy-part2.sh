#!/bin/bash
#
# File name: diy-part2.sh
# Description: Pure OpenWrt + Shadowsocks-Rust + Whitelist Split (Optimized)
#

function config_del(){
    yes="CONFIG_$1=y"
    no="# CONFIG_$1 is not set"
    sed -i "s/$yes/$no/" .config
}

function config_add(){
    yes="CONFIG_$1=y"
    no="# CONFIG_$1 is not set"
    sed -i "s/${no}/${yes}/" .config
    if ! grep -q "$yes" .config; then
        echo "$yes" >> .config
    fi
}

function config_package_del(){
    config_del "PACKAGE_$1"
}

function config_package_add(){
    config_add "PACKAGE_$1"
}

function config_device_del(){
    device="TARGET_DEVICE_$1"
    packages_list="CONFIG_TARGET_DEVICE_PACKAGES_$1="""
    deleted_packages_list="# CONFIG_TARGET_DEVICE_PACKAGES_$1 is not set"
    config_del $device
    sed -i "s/$packages_list/$deleted_packages_list/" .config
}

function config_device_keep_only(){
    local keep_devices=("$@")
    grep -E 'CONFIG_TARGET_DEVICE_|CONFIG_TARGET_DEVICE_PACKAGES_' .config | while read -r line; do
        if [[ $line =~ CONFIG_TARGET_DEVICE_([^=]+)=y ]]; then
            chipset_device=${BASH_REMATCH[1]}
            device=${chipset_device#*_DEVICE_}
            if [[ ! " ${keep_devices[@]} " =~ " ${device} " ]]; then
                config_device_del $chipset_device
            fi
        fi
    done
}

# 1. 仅保留 CMCC XR30 / RX30 机型（大幅缩短编译耗时）
config_device_keep_only "cmcc_xr30"

# 2. 仅拉取 PassWall 官方权威源（避免拉取无关重型软件包导致编译冲突）
rm -rf package/custom
mkdir -p package/custom
git clone --depth 1 https://github.com package/custom/passwall-packages
git clone --depth 1 https://github.com package/custom/passwall-luci

# 删除官方依赖包中可能存在的多余 sing-box/xray 源码，防止低版本环境触发 Go 编译报错
rm -rf package/custom/passwall-packages/sing-box
rm -rf package/custom/passwall-packages/xray-core
rm -rf feeds/packages/net/sing-box
rm -rf feeds/packages/net/xray-core

# 3. 补齐透明代理完整内核模块（彻底消除 iptables-mod-socket 缺失警告）
config_package_add dnsmasq-full
config_package_del dnsmasq
config_package_add ipset
config_package_add iptables-mod-tproxy
config_package_add iptables-mod-socket
config_package_add iptables-mod-nat-extra
config_package_add curl
config_package_add ca-bundle
config_package_add chinadns-ng

# 4. 启用纯净版 PassWall + 纯 Shadowsocks-Rust（剔除冗余内核与插件）
config_package_add shadowsocks-rust-sslocal
config_package_add luci-app-passwall
config_package_add luci-i18n-passwall-zh-cn
config_package_add luci-app-passwall_INCLUDE_Shadowsocks_Rust_Client

config_package_del simple-obfs
config_package_del luci-app-passwall_INCLUDE_Simple_Obfs
config_package_del shadowsocks-libev-ss-local
config_package_del shadowsocks-libev-ss-redir
config_package_del luci-app-passwall_INCLUDE_Shadowsocks_Libev_Client
config_package_del luci-app-passwall_INCLUDE_Xray
config_package_del luci-app-passwall_INCLUDE_SingBox
config_package_del luci-app-passwall_INCLUDE_Hysteria
config_package_del luci-app-passwall_INCLUDE_Trojan_Plus
config_package_del luci-app-passwall_INCLUDE_V2ray_Geodata

# 5. 默认关闭用不到的 Samba 文件共享服务（开机即省 60MB 内存）
mkdir -p files/etc/uci-defaults
cat << 'EOF' > files/etc/uci-defaults/99-custom-optimize
/etc/init.d/samba4 disable 2>/dev/null
/etc/init.d/avahi-daemon disable 2>/dev/null
exit 0
EOF
chmod +x files/etc/uci-defaults/99-custom-optimize
