# Sourced by run.sh and shot.sh: compile what changed, print nothing.
#   objs <dir> <clang flags> <files...>
# "What changed" is what the compiler said each file reads (-MMD), so that a new line in one
# header does not mean all of them. Eight at a time: all at once took more than 4 GB.
objs() {
  odir=$1; oflags=$2; shift 2
  mkdir -p "$odir"
  [ "$(cat "$odir/flags" 2>/dev/null)" = "$oflags" ] || { rm -f "$odir"/*.o; printf %s "$oflags" > "$odir/flags"; }
  todo=$(python3 -I - "$odir" "$@" <<'PY'
import os, sys
d, files = sys.argv[1], sys.argv[2:]
when = {}
def t(p):
    if p not in when:
        try: when[p] = os.stat(p).st_mtime_ns
        except OSError: when[p] = float('inf')          # gone: whoever read it has to be made again
    return when[p]
for f in files:
    o = '%s/%s.o' % (d, f.replace('/', '_'))
    try: made = os.stat(o).st_mtime_ns; reads = open(o[:-2] + '.d').read()
    except OSError: print(f); continue
    names = reads.split(':', 1)[1].replace('\\\n', ' ').split()
    if any(t(n) > made for n in names if not n.startswith('/')): print(f)
PY
)
  [ -z "$todo" ] || printf '%s\n' "$todo" | xargs -P 8 -I{} sh -c 'o=$1/$(echo "$3" | tr / _).o; rm -f "$o"; exec xcrun clang $2 -MMD -MF "${o%.o}.d" -c "$3" -o "$o"' _ "$odir" "$oflags" {} || { echo "did not compile" >&2; exit 1; }
  for f in "$@"; do objlist="$objlist $odir/$(echo "$f" | tr / _).o"; done
}
