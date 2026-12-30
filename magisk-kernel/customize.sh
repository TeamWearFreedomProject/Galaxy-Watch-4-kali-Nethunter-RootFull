# Magisk sources customize.sh after extraction. No automatic reboot.
ui_print "- SM-R870 Stage 05: experimental kernel installer"
ui_print "- WARNING: this writes boot, not just a systemless overlay."
ui_print "- Removing/disabling this module will NOT restore the previous kernel."
[ "${BOOTMODE:-false}" = true ] || abort "Install from booted Android using Magisk, not recovery."
[ "$(getprop ro.product.model)" = SM-R870 ] || abort "SM-R870 only."
[ "$(getprop ro.bootloader)" = R870XXS2JZG3 ] || abort "Unsupported bootloader."
[ "$(getprop ro.boot.vbmeta.device_state)" != locked ] || abort "Bootloader reports locked."
BB=/data/adb/magisk/busybox
PART=/dev/block/by-name/boot
[ -x "$BB" ] && [ -b "$PART" ] || abort "Required tools or boot partition unavailable."
[ "$("$BB" blockdev --getsize64 "$PART")" = 37748736 ] || abort "Unexpected boot size."
# The existing and hardware-tested Stage 04 builder performs all device guards,
# backup, checksum validation, kernel/ramdisk preparation and roundtrip checks.
ui_print "- Preparing and verifying candidate; this can take a minute."
/system/bin/sh "$MODPATH/prepare-stage04.sh" > "$MODPATH/prepare.log" 2>&1
RC=$?
cat "$MODPATH/prepare.log"
[ "$RC" = 0 ] || abort "Preparation failed; boot was NOT written."
"$BB" grep -q 'PREPARED AND ROUNDTRIP VERIFIED' "$MODPATH/prepare.log" || abort "Missing verification marker."
WORK=$("$BB" sed -n 's/^WORK=//p' "$MODPATH/prepare.log" | "$BB" tail -n 1)
case "$WORK" in /data/local/tmp/gw4-stage04.*) ;; *) abort "Invalid preparation directory.";; esac
[ -d "$WORK" ] && [ ! -L "$WORK" ] || abort "Invalid workspace."
ORIGINAL="$WORK/boot-original.img"
CANDIDATE="$WORK/boot-candidate.img"
[ -f "$ORIGINAL" ] && [ -f "$CANDIDATE" ] || abort "Missing images."
(cd "$WORK" && "$BB" sha256sum -c SHA256SUMS) || abort "Image verification failed."
[ "$("$BB" stat -c %s "$ORIGINAL")" = 37748736 ] || abort "Original image has invalid size."
[ "$("$BB" stat -c %s "$CANDIDATE")" = 37748736 ] || abort "Candidate image has invalid size."
gw4_hash() { "$BB" sha256sum "$1" | "$BB" awk '{print $1}'; }
ORIG_HASH=$(gw4_hash "$ORIGINAL")
NEW_HASH=$(gw4_hash "$CANDIDATE")
[ -n "$ORIG_HASH" ] && [ -n "$NEW_HASH" ] || abort "Cannot calculate image hashes."
[ "$ORIG_HASH" != "$NEW_HASH" ] || abort "Candidate identical to current boot; no write needed."
# Save the exact current boot privately outside MODPATH, so module removal cannot
# discard the backup. This backup is not a substitute for independent recovery.
BACKROOT=/data/adb/gw4-kernel-backups
"$BB" mkdir -p "$BACKROOT" || abort "Cannot create backup directory."
"$BB" chmod 700 "$BACKROOT" || abort "Cannot restrict backup directory."
BACKUP=$("$BB" mktemp -d "$BACKROOT/stage05.XXXXXX") || abort "Cannot allocate backup."
"$BB" cp "$ORIGINAL" "$BACKUP/boot-original.img" || abort "Backup copy failed."
"$BB" chmod 600 "$BACKUP/boot-original.img" || abort "Cannot restrict backup permissions."
[ "$(gw4_hash "$BACKUP/boot-original.img")" = "$ORIG_HASH" ] || abort "Backup checksum mismatch."
printf '%s\n' "$ORIG_HASH  boot-original.img" > "$BACKUP/SHA256SUMS" || abort "Cannot save backup checksum."
printf '%s\n' "backup=$BACKUP" "original_sha256=$ORIG_HASH" "candidate_sha256=$NEW_HASH" > "$MODPATH/boot-install-info.txt" || abort "Cannot save install metadata."
# No kernel payload or installer script needs to persist in the Magisk module.
"$BB" rm -rf "$MODPATH/payload" "$MODPATH/prepare-stage04.sh" || abort "Cannot clean module payload."
# Last-minute check to prevent writing against a different boot than the one audited.
[ "$(gw4_hash "$PART")" = "$ORIG_HASH" ] || abort "Live boot changed since preparation."
[ "$(gw4_hash "$CANDIDATE")" = "$NEW_HASH" ] || abort "Candidate changed since preparation."
ui_print "- Verified local backup: $BACKUP"
ui_print "- Writing only the 36 MiB boot partition. DO NOT disconnect or power off."
gw4_write() {
  "$BB" dd if="$1" of="$PART" bs=1048576 conv=fsync && "$BB" sync
}
if gw4_write "$CANDIDATE" && [ "$(gw4_hash "$PART")" = "$NEW_HASH" ]; then
  ui_print "- BOOT WRITE VERIFIED"
  ui_print "- SHA256: $NEW_HASH"
  ui_print "- Reboot manually only when ready. Actual boot has not been tested."
else
  ui_print "! Boot write or readback failed; attempting to restore original."
  if gw4_write "$BACKUP/boot-original.img" && [ "$(gw4_hash "$PART")" = "$ORIG_HASH" ]; then
    abort "Original boot restored and readback verified. Do not reboot into candidate."
  fi
  abort "CRITICAL: original boot restoration not verified. DO NOT REBOOT; use recovery."
fi
# Do not exit here: allow Magisk's official installer cleanup to complete.
