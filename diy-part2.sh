#!/bin/bash
#
# File name: diy-part2.sh
# Description: Pure OpenWrt + Shadowsocks + Whitelist Split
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

function drop_package(){
    if [ "$1" != "golang" ]; then
        find package/ -follow -name $1 -not -path "package/custom/*" | xargs -rt rm -rf
        find feeds/ -follow -name $1 -not -path "feeds/base/custom/*" | xargs -rt rm -rf
    fi
}

function clean_packages(){
    path=$1
    dir=$(ls -l ${path} | awk '/^d/ {print $NF}')
    for item in ${dir}; do
        drop_package ${item}
    done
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

# 1. 仅保留 CMCC XR30 / RX30 机型（大幅加快编译速度）
config_device_keep_only "cmcc_xr30"

# 2. 拉取最新 PassWall 及 Shadowsocks 依赖包
mkdir -p package/custom
git clone --depth 1 https://github.com/217heidai/OpenWrt-Packages.git package/custom
clean_packages package/custom

# 更新 golang 以匹配最新编译依赖
rm -rf feeds/packages/lang/golang
mv package/custom/golang feeds/packages/lang/
rm -rf feeds/packages/net/sing-box
rm -rf feeds/packages/net/xray-core
rm -rf package/custom/sing-box
rm -rf package/custom/xray-core

# 3. 启用纯净版 PassWall + Shadowsocks + 白名单分流核心
config_package_add dnsmasq-full
config_package_del dnsmasq
config_package_add curl
config_package_add ca-bundle
config_package_add chinadns-ng
config_package_add shadowsocks-rust-sslocal
config_package_add shadowsocks-libev-ss-local
config_package_add shadowsocks-libev-ss-redir
config_package_add simple-obfs
config_package_add luci-app-passwall
config_package_add luci-i18n-passwall-zh-cn
config_package_add luci-app-passwall_INCLUDE_Shadowsocks_Rust_Client
config_package_add luci-app-passwall_INCLUDE_Shadowsocks_Libev_Client
config_package_add luci-app-passwall_INCLUDE_Simple_Obfs

# 4. 精简掉 PassWall 中用不到的其他重型代理内核（保持固件极致纯净小巧）
config_package_del luci-app-passwall_INCLUDE_Xray
config_package_del luci-app-passwall_INCLUDE_SingBox
config_package_del luci-app-passwall_INCLUDE_Hysteria
config_package_del luci-app-passwall_INCLUDE_Trojan_Plus
config_package_del luci-app-passwall_INCLUDE_V2ray_Geodata
