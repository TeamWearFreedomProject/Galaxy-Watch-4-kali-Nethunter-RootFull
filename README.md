# Galaxy Watch 4 — NetHunter Fresh

Ueeeeei

Community experiment for the Samsung Galaxy Watch4 SM-R870 (freshbl), rooted with Magisk, One UI 6 Watch / Android 14 and the existing NoszonyLab-derived Linux 4.19 kernel. Not an official Kali-supported device.

## Stage 01: rooted NetHunter installer (experimental)

A GitHub Actions workflow builds a Wear OS installer using the official [Kali NetHunter installer builder](https://gitlab.com/kalilinux/nethunter/build-scripts/kali-nethunter-installer). It uses `--no-installer --no-branding` to omit the kernel installer and branding. It does not intentionally include a replacement boot image. This is a Lite-equivalent first stage, not yet a Full NetHunter kernel port.

### Build without a PC
1. Open [Actions](../../actions).
2. Select **Build NetHunter Fresh (experimental)** and **Run workflow**.
3. Choose `armhf` and `minimal` for the first run; `arm64` is experimental until actual 64-bit ELF execution is confirmed.
4. Download the ZIP and SHA256SUMS from [Releases](../../releases). No Actions artifact or cache is retained by this workflow. The ZIP must be under 2 GiB.

The workflow records the upstream revisions and checks the ZIP structure and checksum. These checks do **not** validate installation or boot on real hardware.

### Before installing
- Confirm the exact device model and firmware; back up data, boot and recovery, and verify the known working Wi-Fi recovery route.
- Inspect the installer for unexpected partition writes. Do not assume generic Wear OS support means SM-R870 compatibility.
- Confirm enough free space on /data for the extracted Kali filesystem, in addition to the ZIP.
- Prefer testing a minimal rootfs. Keep the current working kernel and Magisk.
- The intended installation method is Magisk > Modules > Install from storage; not ADB sideload. The official upstream installer supports Magisk, but Watch4 compatibility is unverified.
- Do not disable encryption, format partitions, flash a foreign kernel, or relock the bootloader to make the installer work.

### Roadmap
- [ ] Build and inspect upstream installer output
- [ ] Validate SM-R870 ABI and free space
- [ ] Test Magisk installation and rooted Kali chroot
- [ ] Test NetHunter UI compatibility on Wear OS
- [ ] Audit kernel config and identify needed device-specific features
- [ ] Build and test a dedicated NetHunter kernel against the existing 4.19 source, with an independently tested rollback path

Use only your own systems or networks with explicit authorization.

Official documentation: https://www.kali.org/docs/nethunter/installing-nethunter/

Kernel base: https://github.com/NoszonyLab/gw4-oneui6-downgrade
