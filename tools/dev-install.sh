#!/bin/sh
# Copy the page into the running KoLmafia and say what changed.
#
# The relay folder takes the page, its stylesheet and its script; the test goes in scripts/ where
# KoLmafia's CLI looks for it, and the committed copy of showconsumption.php goes in data/ as
# ccb_fixture.html, which is the name the test reads.
#
# KOLMAFIA_ROOT overrides where that is, for a second installation.
set -e
root="${KOLMAFIA_ROOT:-$HOME/Library/Application Support/KoLmafia}"
here=$(cd "$(dirname "$0")/.." && pwd)
for d in relay data scripts; do
	[ -d "$root/$d" ] || { echo "no KoLmafia $d folder at $root"; exit 1; }
done

install_one() {
	src="$1"; dst="$2"
	if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
		echo "  same      $dst"
	else
		[ -f "$dst" ] && echo "  replaced  $dst" || echo "  added     $dst"
		cp "$src" "$dst"
	fi
}

echo "installing into $root"
for f in "$here"/relay/*.ash "$here"/relay/*.css "$here"/relay/*.js "$here"/relay/*.svg; do
	install_one "$f" "$root/relay/$(basename "$f")"
done
for f in "$here"/tests/*.ash; do
	install_one "$f" "$root/scripts/$(basename "$f")"
done
install_one "$here/testdata/showconsumption.html" "$root/data/ccb_fixture.html"
