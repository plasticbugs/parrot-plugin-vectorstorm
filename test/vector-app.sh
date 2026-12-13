#!/bin/sh
# test/vector-app.sh DIR -- a folder that builds the game on this computer
# (test/host/build.sh, sim/run.sh) the way parrotcart_lua() builds it for
# the cart: lua/'s runtime, with src/main.lua built in by tools/lua-embed.py.
# Its CMakeLists.txt is a copy of ours, for the features and the HOME
# (test/host/plugin.cmake reads them).
set -e
kit=$(cd "$(dirname "$0")/.." && { pwd -W 2>/dev/null || pwd; })   # (on Windows, a path its Python and compiler can read, as sim/test.sh does)
dir=$1
[ -n "$dir" ] || { echo "usage: test/vector-app.sh DIR" >&2; exit 2; }
rm -rf "$dir"
mkdir -p "$dir"
python3 -I "$kit/tools/lua-embed.py" "$dir/app.h" "$kit/src" "$kit/src/main.lua"
for f in api card heap port lua_vm lua_libs sdk_cvfont sdk_cvedit; do
    echo "#include \"$kit/lua/$f.c\"" > "$dir/$f.c"
done
printf '#define CVLUA_APP_HEADER "%s/app.h"\n#include "%s/lua/main.c"\n' "$dir" "$kit" > "$dir/main.c"
cp "$kit/CMakeLists.txt" "$dir/CMakeLists.txt"
