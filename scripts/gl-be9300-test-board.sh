#!/bin/sh
# Build a test board file for the GL-BE9300. Never select or load it.
set -eu
umask 077

fail() {
	echo "$*" >&2
	exit 1
}

check() {
	local sum
	sum=$(sha256sum "$1") || exit 1
	[ "${sum%% *}" = "$2" ] || fail "Unexpected SHA-256 for $1"
}

case $# in
0)
	[ "$(cat /tmp/sysinfo/board_name)" = gl.inet,gl-be9300 ] ||
		fail "This script is for the GL-BE9300"
	template=/lib/firmware/ath12k/IPQ5332/hw1.0/board-2.bin
	dev=
	for f in /sys/class/block/mmcblk0p*/uevent; do
		grep -qx 'PARTNAME=0:WIFIFW' "$f" || continue
		[ -z "$dev" ] || fail "More than one 0:WIFIFW partition"
		part=${f%/uevent}
		dev=/dev/${part##*/}
	done
	[ -b "$dev" ] || fail "Missing 0:WIFIFW partition"
	;;
1)
	# From the root of the source tree, using a saved 0:WIFIFW image.
	dev=$1
	[ -f "$dev" ] || fail "Missing image: $dev"
	template=package/firmware/ipq-wifi/src/board-glinet_gl-be9300.ipq5332
	;;
*)
	fail "Usage: $0 [wifi_fw.img]"
	;;
esac

command -v unsquashfs >/dev/null ||
	fail "Need unsquashfs with XZ support (squashfs-tools-unsquashfs on OpenWrt)"
check "$template" 2e4b8de1d9be48f1cf2e6969c2ed919376cf874ad963cad94a8ef9c014032ac4
work=$(mktemp -d /tmp/be9300-bdf.XXXXXX)
out=$work/board-2.bin
bdf=$work/bdwlan.b12
keep=0
cleanup() {
	rm -f "$bdf"
	if [ "$keep" -eq 0 ]; then
		rm -f "$out"
		rmdir "$work"
	fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

unsquashfs -processors 1 -cat "$dev" bdwlan.b12 > "$bdf"
check "$bdf" 93548746d39d8a5cbf97356c5ba44692b69ae4601cfdc36bf7440c634c3eedd2

# In this exact template the board payload occupies bytes [84, 63572).
# Both payloads are 63488 bytes. Preserve the name and the entire regdb.
{
	head -c 84 "$template"
	cat "$bdf"
	tail -c +63573 "$template"
} > "$out"
check "$out" 874f498cdde33cf1b0c791ab484e6af6455296f9b6d532bfd51337c213759f73
keep=1
echo "$out"
