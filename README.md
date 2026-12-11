# openwrt-qfeeds

Zero-compile static OpenWrt package feed + cross-version package selector (`profiles/resolve.sh`) + Cloudflare Pages binary repository.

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

## 2. Use as a Binary Feed

Set the GitHub Actions repository variable `FEED_BASE_URL` (e.g. `https://op.example.com`) so CI injects your domain into `dist/install.sh` and `dist/index.html` at publish time.

- **One-liner installer**:
  ```sh
  wget -qO- https://<your-feed-url>/install.sh | sh -s -- -p DEF_MINI
  ```
- **Manual OpenWrt 25.x+ (`apk`)**:
  ```sh
  . /etc/openwrt_release
  wget -O /etc/apk/keys/qfeeds.pem https://<your-feed-url>/keys/qfeeds.pem
  echo "https://<your-feed-url>/apk/${DISTRIB_ARCH}/packages.adb" > /etc/apk/repositories.d/qfeeds.list
  apk update
  ```
- **Manual OpenWrt 18.06 ~ 24.10 (`opkg`)**:
  ```sh
  wget -O /etc/opkg/keys/<usign-key-id> https://<your-feed-url>/keys/<usign-key-id>
  echo "src/gz qfeeds https://<your-feed-url>/ipk/<arch>" >> /etc/opkg/customfeeds.conf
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
