#!/bin/sh
# Builds the AirPods Control WSL2 kernel: the stock Microsoft WSL kernel (same tag, same config) plus
#   * MediaTek USB Bluetooth support (CONFIG_BT_HCIBTUSB_MTK) and the Bluetooth stack built in,
#   * USB IDs that the 6.6 btusb table is missing (kernel/patches/*.patch),
#   * MediaTek MT7921/MT7922/MT7925 Bluetooth firmware embedded in the kernel image,
#   * Intel Bluetooth support (btintel) and the Intel "TLV" firmware family ibt-0040-* / ibt-0041-*
#     (AX211 8087:0033, AX201/AX210 variants) embedded too, so Intel USB radios can start inside WSL,
#     (the WSL kernel cannot read /lib/firmware of a distribution: the loader looks in the VM's root namespace).
# Output (in $OUT): bzImage, modules.vhdx, config, SHA256SUMS, BUILDINFO.
# Usage (inside an Alpine WSL distro, as root):  sh build-kernel.sh <out-dir> [tag]
set -eu

OUT=${1:?output directory}
TAG=${2:-linux-msft-wsl-6.6.114.1}
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=/build/linux
JOBS=$(nproc)

log() { echo "== $(date +%H:%M:%S) $*"; }

apk add --no-cache build-base bc bison flex openssl-dev elfutils-dev perl python3 git linux-headers \
    ncurses-dev pahole zstd xz diffutils findutils tar coreutils e2fsprogs qemu-img util-linux kmod bash curl >/dev/null

if [ ! -d "$SRC/.git" ]; then
    mkdir -p /build
    rm -rf "$SRC"
    # A shallow git clone streams ~250 MB in one connection and dies when it drops; the tag tarball can be resumed.
    log "download $TAG (tarball)"
    TGZ=/build/$TAG.tar.gz
    curl -fL --retry 10 --retry-all-errors --retry-delay 5 -C - -o "$TGZ" \
        "https://github.com/microsoft/WSL2-Linux-Kernel/archive/refs/tags/$TAG.tar.gz"
    mkdir -p "$SRC"
    tar -xzf "$TGZ" -C "$SRC" --strip-components=1
    rm -f "$TGZ"
    # a local repository so the "revert to the tag" step below and git apply keep working
    ( cd "$SRC" && git init -q && git add -A && git -c user.name=build -c user.email=build@localhost commit -q -m "$TAG" )
fi
cd "$SRC"
# revert sources to the tag (build outputs are kept, so a re-run is incremental)
git checkout -q -- .
COMMIT=$(git rev-parse HEAD)

log "patches"
for p in "$HERE"/patches/*.patch; do
    # newer kernels may already carry these USB IDs: skip a patch that no longer applies instead of failing
    if git apply --check "$p" 2>/dev/null; then git apply --verbose "$p"; else echo "skip (does not apply): $(basename "$p")"; fi
done

log "firmware"
FW=/build/firmware
# APC_FIRMWARE: space-separated vendors to embed, or "all" (default) / "share" (= intel realtek).
# Use "share" for a kernel you give to others: MediaTek's licence forbids shipping its firmware as part of the
# Linux kernel; Intel's and Realtek's allow unmodified binary redistribution (their licence files are copied
# next to the kernel).
APC_FIRMWARE=${APC_FIRMWARE:-all}
[ "$APC_FIRMWARE" = share ] && APC_FIRMWARE="intel realtek"
want() { case " $APC_FIRMWARE " in *" all "*|*" $1 "*) return 0 ;; esac; return 1; }
rm -rf "$FW" && mkdir -p "$FW"
EXTRA=""; FWPKG=""
if want mediatek; then
mkdir -p "$FW/mediatek/mt7925"
# Alpine's linux-firmware-mediatek (files from linux-firmware.git, zstd-compressed). Only used as a build input here.
apk add --no-cache linux-firmware-mediatek >/dev/null
FWPKG=$(apk info -v 2>/dev/null | grep '^linux-firmware-mediatek-' | head -1)
for f in mediatek/BT_RAM_CODE_MT7922_1_1_hdr.bin mediatek/BT_RAM_CODE_MT7961_1_2_hdr.bin \
         mediatek/mt7925/BT_RAM_CODE_MT7925_1_1_hdr.bin; do
    src=/lib/firmware/$f
    if [ -f "$src.zst" ]; then zstd -q -d -f "$src.zst" -o "$FW/$f"
    elif [ -f "$src" ]; then cp "$src" "$FW/$f"
    else echo "missing firmware $f" >&2; exit 1; fi
    EXTRA="$EXTRA $f"
done
fi
if want intel; then
# Intel: btintel requests intel/ibt-<cnvi>-<cnvr>.sfi + .ddc. The exact pair depends on the CPU platform
# (AX211 on Alder/Raptor Lake is ibt-0040-0041), so the whole 0040/0041 family is embedded (~10 MB).
apk add --no-cache linux-firmware-intel >/dev/null
mkdir -p "$FW/intel"
n=0
# ibt-19-* / ibt-20-* cover AX201 / AX200 / 9560 (legacy bootloader parts) for other PCs.
for src in /lib/firmware/intel/ibt-0040-* /lib/firmware/intel/ibt-0041-* /lib/firmware/intel/ibt-19-* /lib/firmware/intel/ibt-20-*; do
    [ -e "$src" ] || continue
    base=$(basename "$src" .zst)
    case "$base" in *.sfi|*.ddc) ;; *) continue ;; esac
    case "$src" in *.zst) zstd -q -d -f "$src" -o "$FW/intel/$base" ;; *) cp "$src" "$FW/intel/$base" ;; esac
    EXTRA="$EXTRA intel/$base"; n=$((n+1))
done
[ "$n" -gt 0 ] || { echo "no Intel ibt-0040/0041 firmware found in linux-firmware-intel" >&2; exit 1; }
FWPKG="$FWPKG $(apk info -v 2>/dev/null | grep '^linux-firmware-intel-' | head -1)"
fi
if want realtek; then
# Realtek: btrtl requests rtl_bt/<chip>_fw.bin + <chip>_config.bin (e.g. rtl8852cu for 13d3:3612 / RTL8852CE).
# The whole rtl_bt family is small (a few MB), so all of it is embedded.
apk add --no-cache linux-firmware-rtl_bt >/dev/null 2>&1 || apk add --no-cache linux-firmware-realtek >/dev/null
mkdir -p "$FW/rtl_bt"
n=0
for src in /lib/firmware/rtl_bt/*; do
    [ -f "$src" ] || continue
    base=$(basename "$src" .zst)
    case "$base" in *.bin) ;; *) continue ;; esac
    case "$src" in *.zst) zstd -q -d -f "$src" -o "$FW/rtl_bt/$base" ;; *) cp "$src" "$FW/rtl_bt/$base" ;; esac
    EXTRA="$EXTRA rtl_bt/$base"; n=$((n+1))
done
[ "$n" -gt 0 ] || { echo "no Realtek rtl_bt firmware found" >&2; exit 1; }
FWPKG="$FWPKG $(apk info -v 2>/dev/null | grep -E '^linux-firmware-(rtl_bt|realtek)-' | head -1)"
fi
EXTRA=${EXTRA# }

log "config"
cp Microsoft/config-wsl .config
# Stock config-wsl builds USB, usbip and Bluetooth as modules (CONFIG_USB=m), so btusb/btmtk stay modules too
# (shipped in modules.vhdx). Only the MediaTek part is switched on; firmware is built into the image.
./scripts/config --file .config \
    --set-str LOCALVERSION "-microsoft-standard-WSL2-btmtk-intel" \
    --module BT --enable BT_BREDR --enable BT_LE --module BT_RFCOMM \
    --module BT_HCIBTUSB --enable BT_HCIBTUSB_MTK --module BT_MTK --module BT_INTEL \
    --enable BT_HCIBTUSB_RTL --module BT_RTL \
    --enable FW_LOADER_COMPRESS_ZSTD \
    --set-str EXTRA_FIRMWARE "$EXTRA" --set-str EXTRA_FIRMWARE_DIR "$FW"
make olddefconfig >/dev/null
for s in BT BT_BREDR BT_LE BT_RFCOMM BT_HCIBTUSB BT_HCIBTUSB_MTK BT_MTK BT_INTEL BT_HCIBTUSB_RTL BT_RTL; do
    v=$(grep -E "^CONFIG_$s=[ym]" .config || true)
    [ -n "$v" ] || { echo "config check failed for $s" >&2; exit 1; }
done
grep -q '^CONFIG_BT_HCIBTUSB_MTK=y' .config || { echo "BT_HCIBTUSB_MTK not enabled" >&2; exit 1; }

log "build ($JOBS jobs)"
make -j"$JOBS" >/build/make.log 2>&1 || { tail -40 /build/make.log; exit 1; }
RELEASE=$(make -s kernelrelease)

log "modules ($RELEASE)"
rm -rf /build/modules
# stripped: with debug info the modules are ~2 GB, stripped they are about the size of Microsoft's modules.vhd
make INSTALL_MOD_PATH=/build/modules INSTALL_MOD_STRIP=1 modules_install >/build/modules.log 2>&1
rm -f /build/modules.vhdx
# the Microsoft script reads $SUDO_USER under 'set -u'; define it when not running via sudo
if [ -f Microsoft/scripts/gen_modules_vhdx.sh ]; then
    SUDO_USER="${SUDO_USER:-}" bash Microsoft/scripts/gen_modules_vhdx.sh /build/modules "$RELEASE" /build/modules.vhdx >/build/vhdx.log 2>&1 \
        || { tail -5 /build/vhdx.log; exit 1; }
else
    # 6.18+ trees: one "artifacts" VHDX with <release>/{modules,linux-headers,perf}. perf is optional here,
    # so an empty folder is passed instead of building tools/perf.
    rm -rf /build/headers /build/perf && mkdir -p /build/perf
    make headers_install INSTALL_HDR_PATH=/build/headers >/build/headers.log 2>&1 || { tail -5 /build/headers.log; exit 1; }
    bash Microsoft/scripts/gen_artifacts_vhdx.sh /build/modules /build/headers /build/perf "$RELEASE" /build/modules.vhdx >/build/vhdx.log 2>&1 \
        || { tail -5 /build/vhdx.log; exit 1; }
fi

log "output"
mkdir -p "$OUT"
cp arch/x86/boot/bzImage "$OUT/bzImage"
cp /build/modules.vhdx "$OUT/modules.vhdx"
cp .config "$OUT/config"
case "$EXTRA" in *intel/*) cp "$HERE/LICENCE.ibt_firmware" "$OUT/LICENCE.ibt_firmware" ;; esac
case "$EXTRA" in *rtl_bt/*) cp "$HERE/LICENCE.rtlwifi_firmware.txt" "$OUT/LICENCE.rtlwifi_firmware.txt" ;; esac
cat > "$OUT/BUILDINFO" <<EOF
release=$RELEASE
source=https://github.com/microsoft/WSL2-Linux-Kernel
tag=$TAG
commit=$COMMIT
patches=$(cd "$HERE/patches" && ls *.patch | tr '\n' ' ')
firmware=$EXTRA
firmware_package=$FWPKG
built=$(date -u +%Y-%m-%dT%H:%M:%SZ)
EOF
( cd "$OUT" && sha256sum bzImage modules.vhdx config > SHA256SUMS )
cat "$OUT/BUILDINFO"
log "done"
