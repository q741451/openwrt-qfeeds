# openwrt-qfeeds

Zero-compile static OpenWrt package feed + cross-version package selector (`profiles/resolve.sh`) + Cloudflare Pages binary repository (`https://op.oooe.top/`).

## 1. Use as a Source Feed (in OpenWrt / Forked Source Trees)

Add to `feeds.conf.default`:

```text
src-git qfeeds https://github.com/q741451/openwrt-qfeeds.git
```

Then:

```sh
./scripts/feeds update qfeeds
./scripts/feeds install -a -p qfeeds
feeds/qfeeds/profiles/resolve.sh --ver 25 --format dotcfg "CPKG_TCPTUN=1,CPKG_NET_SERVICE=1,CPKG_TOOLS=1" >> .config
make defconfig
```

## 2. Use as a Binary Feed (`https://op.oooe.top/`)

- **OpenWrt 25.x+ (`apk`)**:
  ```sh
  . /etc/openwrt_release
  wget -O /etc/apk/keys/qfeeds.pem https://op.oooe.top/keys/qfeeds.pem
  echo "https://op.oooe.top/apk/${DISTRIB_ARCH}/packages.adb" > /etc/apk/repositories.d/qfeeds.list
  apk update
  ```
- **OpenWrt 18.06 ~ 24.10 (`opkg`)**:
  ```sh
  wget -O /etc/opkg/keys/8ecefce8e3a52868 https://op.oooe.top/keys/8ecefce8e3a52868
  echo "src/gz qfeeds https://op.oooe.top/ipk/<arch>" >> /etc/opkg/customfeeds.conf
  opkg update
  ```

## 3. Package Selector (`profiles/resolve.sh`)

```sh
profiles/resolve.sh --ver 25 --feed 2 --format ib "CPKG_LUCI=1,CPKG_DIY_BASE=1,CPKG_SS=2,CPKG_TCPTUN=1,CPKG_NET_SERVICE=1"
profiles/resolve.sh --ver 25 --feed 2 --format dotcfg "CPKG_LUCI=1,CPKG_DIY_BASE=1,CPKG_SS=2,CPKG_TCPTUN=1,CPKG_NET_SERVICE=1"
profiles/resolve.sh --ver 25 --feed 1 --format apk "CPKG_DIY_BASE=1,CPKG_TCPTUN=1,CPKG_NET_SERVICE=1"
profiles/resolve.sh --ver 25 --feed 0 --format apk "CPKG_DIY_BASE=1,CPKG_TCPTUN=1,CPKG_NET_SERVICE=1"
profiles/resolve.sh --ver 24 --feed 2 --format opkg "CPKG_LUCI=1,CPKG_DIY_BASE=1,CPKG_SS=2,CPKG_TCPTUN=1,CPKG_NET_SERVICE=1"
```
