#!/bin/sh
# Runs the tests without Studio. Needs the `luau` command: https://github.com/luau-lang/luau/releases
set -e
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
{
	echo 'local Vector3 = { new = function(x, y, z) return { X = x or 0, Y = y or 0, Z = z or 0 } end }'
	echo 'local Random = nil'
	echo 'local PathToolkit = (function()'; cat src/PathToolkit.luau; echo 'end)()'
	echo 'local spec = (function()'; cat tests/spec.luau; echo 'end)()'
	echo 'if not spec(PathToolkit) then error("tests failed") end'
} | sed 's/^export type/type/' > "$out/all.luau"
"${LUAU:-luau}" "$out/all.luau"
