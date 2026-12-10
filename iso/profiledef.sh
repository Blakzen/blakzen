#!/usr/bin/env bash
# shellcheck disable=SC2034

iso_name="blakzen"
iso_label="BLAKZEN_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="Blakzen OS"
iso_application="Blakzen OS"
iso_version="$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="blakzen"
bootmodes=('bios.syslinux'
           'uefi.grub')
pacman_conf="pacman.conf"
# zstd: construye rápido mientras se desarrolla; para publicar conviene xz.
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15' '-b' '1M')
bootstrap_tarball_compression=(zstd -c -T0 -19)
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/usr/local/bin/"]="0:0:755"
  ["/etc/sudoers.d/10-live"]="0:0:440"
  ["/home/blakzen/"]="1000:1000:750"
)
