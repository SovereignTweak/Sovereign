#!/bin/sh
# Build the tweak's plain Objective-C for Mac Catalyst and run its tests here,
# no phone needed.  tests/run.sh [name ...]   default: every tests/*_test.m
# Everything is one library that all tests share. They mostly wait, so ten run at a time
# (SOV_JOBS), the slowest of last time first. SOV_TIMES=5: name the slowest five.
set -e
cd "$(dirname "$0")/.."
. tests/objs.sh
sdk=$(xcrun --sdk macosx --show-sdk-path)
flags="-fobjc-arc -fmodules -Wno-everything -Isrc -target arm64-apple-ios16.0-macabi -isysroot $sdk
  -iframework $sdk/System/iOSSupport/System/Library/Frameworks"
[ $# -gt 0 ] || set -- $(cd tests && ls *_test.m | sed 's/_test\.m$//')
names="$*"
dir=tests/.obj/mac
# One at a time in here; the running is free.
mkdir -p tests/.obj
n=0; until mkdir $dir.lock 2>/dev/null; do n=$((n+1)); [ $n -lt 1200 ] || { echo "somebody else is compiling" >&2; exit 1; }; sleep 0.1; done
trap 'rmdir $dir.lock 2>/dev/null' EXIT; trap 'exit 1' INT TERM
frameworks="-lsqlite3 -framework Foundation -framework UIKit -framework Photos -framework SafariServices -framework QuartzCore -framework AVFoundation
  -framework CoreGraphics -framework UniformTypeIdentifiers -framework Security -framework LocalAuthentication -framework JavaScriptCore -framework Network -framework ImageIO"
objlist=
objs $dir "$flags" src/*.m $(ls src/*.c 2>/dev/null) src/Settings/*.m
lib=$PWD/$dir/libsov.dylib
new=$(find $objlist -newer "$lib" 2>/dev/null | head -1) || new=1
[ -f "$lib" ] && [ -z "$new" ] || xcrun clang $flags -dynamiclib -install_name "$lib" $objlist $frameworks -o "$lib"
tests=; for t in $names; do tests="$tests tests/${t}_test.m"; done
objs $dir/tests "$flags" $tests
rmdir $dir.lock; trap - EXIT
out=$(mktemp -d); trap 'rm -rf "$out"' EXIT
# Modules write to ~/Documents; keep that out of yours. Foundation ignores HOME.
# One each, or the rules of one suite are still there in the next.
order=$( { cat $dir/times 2>/dev/null | sort -k2 -rn | cut -d' ' -f3; printf '%s\n' $names; } | awk '!seen[$0]++' | grep -Fx "$(printf '%s\n' $names)")
printf '%s\n' $order | xargs -P "${SOV_JOBS:-10}" -I{} sh -c '
  t=$1; out=$2; mkdir -p "$out/home-$t/tmp"
  a=$(date +%s); xcrun clang $3 "$4/tests/tests_${t}_test.m.o" "$5" $6 -o "$out/$t" 2>"$out/$t.err" && b=$(date +%s) &&
  HOME="$out/home-$t" CFFIXED_USER_HOME="$out/home-$t" TMPDIR="$out/home-$t/tmp/" "$out/$t" >"$out/$t.out" 2>"$out/$t.err" || touch "$out/$t.failed"; echo "$((b-a)) $(($(date +%s)-b)) $t" >> "$out/times"' _ {} "$out" "$flags" "$dir" "$lib" "$frameworks"
[ -z "$SOV_TIMES" ] || sort -k2 -rn "$out/times" | head -${SOV_TIMES} | while read -r l r t; do echo "$t: linked in $l s, ran $r s"; done
# Some measure how long things take, and nine others beside them are in the way. What failed
# gets one more try with the Mac to itself; a real fault fails again.
for t in $names; do
  [ -f "$out/$t.failed" ] || continue
  rm -rf "$out/home-$t"; mkdir -p "$out/home-$t/tmp"
  if [ -x "$out/$t" ] && HOME="$out/home-$t" CFFIXED_USER_HOME="$out/home-$t" "$out/$t" >"$out/$t.out" 2>"$out/$t.err"; then rm "$out/$t.failed"; echo "(only alone)" >> "$out/$t.out"; fi
done
[ $# -lt 20 ] || cp "$out/times" $dir/times
status=0
for t in $names; do
  echo "== $t"
  cat "$out/$t.out" 2>/dev/null || true
  [ ! -f "$out/$t.failed" ] || { status=1; tail -20 "$out/$t.err"; }
done
exit $status
