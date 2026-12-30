#!/system/bin/sh
# Stage 04: construct and audit an experimental boot image, NEVER flash it.
set -eu
umask 077
fail() { echo "ERROR: $*" >&2; exit 1; }
[ "$(id -u)" = 0 ] || fail "run with Magisk su"
BB=/data/adb/magisk/busybox
MB=/data/adb/magisk/magiskboot
[ -x "$BB" ] && [ -x "$MB" ] || fail "Magisk busybox/magiskboot not found"
BASE=$(cd "$(dirname "$0")" && pwd)
PAYLOAD="$BASE/payload"
PART=/dev/block/by-name/boot
[ "$(getprop ro.product.model)" = SM-R870 ] || fail "SM-R870 only"
[ "$(getprop ro.bootloader)" = R870XXS2JZG3 ] || fail "unexpected bootloader"
case "$(uname -r)" in 4.19.325-cip137-st21*) ;; *) fail "unexpected running kernel";; esac
[ -b "$PART" ] || fail "boot partition not found"
SIZE=$("$BB" blockdev --getsize64 "$PART")
[ "$SIZE" = 37748736 ] || fail "unexpected partition size: $SIZE"
[ -d "$PAYLOAD" ] || fail "payload missing"
(cd "$PAYLOAD" && "$BB" sha256sum -c SHA256SUMS)
# Use a fresh private workspace, never overwrite a previous boot backup.
WORK=$("$BB" mktemp -d /data/local/tmp/gw4-stage04.XXXXXX)
echo "WORK=$WORK"
mkdir "$WORK/original" "$WORK/verify"
# The only operation on a block device in this script is READING current boot.
"$BB" dd if="$PART" of="$WORK/boot-original.img" bs=1048576
[ "$("$BB" stat -c %s "$WORK/boot-original.img")" = "$SIZE" ] || fail "short boot read"
ORIG_HASH=$("$BB" sha256sum "$WORK/boot-original.img" | "$BB" awk '{print $1}')
PART_HASH=$("$BB" sha256sum "$PART" | "$BB" awk '{print $1}')
[ "$ORIG_HASH" = "$PART_HASH" ] || fail "boot changed while reading"
cd "$WORK/original"
"$MB" unpack -n -h "$WORK/boot-original.img" > "$WORK/unpack-original.log" 2>&1 || fail "original unpack failed; see log"
[ -s kernel ] && [ -s ramdisk.cpio ] && [ -s dtb ] && [ -s header ] || fail "unexpected boot layout"
"$BB" gzip -t kernel || fail "original kernel is not gzip"
"$BB" gzip -t ramdisk.cpio || fail "original ramdisk is not gzip"
"$BB" gzip -dc ramdisk.cpio > "$WORK/ramdisk-original.raw"
for entry in overlay.d/sbin/kmod-ifxdhd.ko overlay.d/sbin/kmod-lcd.ko; do
  "$MB" cpio "$WORK/ramdisk-original.raw" "exists $entry" || fail "expected downgrade overlay missing: $entry"
done
"$MB" cpio "$WORK/ramdisk-original.raw" "ls -r overlay.d" > "$WORK/overlay-before.txt"
"$BB" grep -q 'tee-jzg3-' "$WORK/overlay-before.txt" || fail "expected TEE overlay not found"
# Preserve all original boot components other than the kernel and two modules.
cp "$WORK/ramdisk-original.raw" "$WORK/ramdisk-new.raw"
"$MB" cpio "$WORK/ramdisk-new.raw" \
  "add 0644 overlay.d/sbin/kmod-ifxdhd.ko $PAYLOAD/ifxdhd.ko" \
  "add 0644 overlay.d/sbin/kmod-lcd.ko $PAYLOAD/lcd.ko"
"$MB" cpio "$WORK/ramdisk-new.raw" "ls -r overlay.d" > "$WORK/overlay-after.txt"
"$BB" gzip -9 -c "$WORK/ramdisk-new.raw" > ramdisk.cpio
cp "$PAYLOAD/Image" "$WORK/kernel.raw"
# Match the already-rooted upstream R870 build's kernel adjustment and compression.
"$MB" hexpatch "$WORK/kernel.raw" 821B8012 E2FF8F12 || fail "upstream kernel pattern not found"
"$BB" gzip -9 -c "$WORK/kernel.raw" > kernel
"$MB" repack -n "$WORK/boot-original.img" "$WORK/boot-candidate.img" > "$WORK/repack.log" 2>&1 || fail "repack failed; see log"
[ -s "$WORK/boot-candidate.img" ] || fail "empty candidate"
NEW_SIZE=$("$BB" stat -c %s "$WORK/boot-candidate.img")
[ "$NEW_SIZE" -le "$SIZE" ] || fail "candidate larger than boot partition"
# Upstream's R870 image is a zero-padded 36 MiB boot with no AVB footer.
for f in "$WORK/boot-original.img" "$WORK/boot-candidate.img"; do
  [ "$("$BB" tail -c 64 "$f" | "$BB" head -c 4)" != AVBf ] || fail "unexpected AVB footer"
done
"$BB" truncate -s "$SIZE" "$WORK/boot-candidate.img"
cd "$WORK/verify"
"$MB" unpack -n -h "$WORK/boot-candidate.img" > "$WORK/unpack-candidate.log" 2>&1 || fail "candidate unpack failed"
for component in header dtb kernel_dtb second extra recovery_dtbo; do
  if [ -e "$WORK/original/$component" ] || [ -e "$component" ]; then
    "$BB" cmp "$WORK/original/$component" "$component" || fail "unexpected change in $component"
  fi
done
"$BB" gzip -dc kernel > "$WORK/verify-kernel.raw"
"$BB" cmp "$WORK/kernel.raw" "$WORK/verify-kernel.raw" || fail "kernel roundtrip mismatch"
"$BB" gzip -dc ramdisk.cpio > "$WORK/verify-ramdisk.raw"
"$BB" cmp "$WORK/ramdisk-new.raw" "$WORK/verify-ramdisk.raw" || fail "ramdisk roundtrip mismatch"
for module in ifxdhd lcd; do
  "$MB" cpio "$WORK/verify-ramdisk.raw" "extract overlay.d/sbin/kmod-$module.ko $WORK/verify-$module.ko"
  "$BB" cmp "$PAYLOAD/$module.ko" "$WORK/verify-$module.ko" || fail "module mismatch: $module"
done
(cd "$WORK" && "$BB" sha256sum boot-original.img boot-candidate.img > SHA256SUMS)
echo "PREPARED AND ROUNDTRIP VERIFIED — NOT FLASHED"
echo "WORK=$WORK"
cat "$WORK/SHA256SUMS"
echo "Do not flash before reviewing output and confirming recovery."
