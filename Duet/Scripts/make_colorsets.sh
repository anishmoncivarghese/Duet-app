#!/usr/bin/env bash
# Creates Xcode .colorset folders under Duet/Duet/Assets.xcassets/Colors/.
# Hex values are from docs/superpowers/specs/2026-04-20-foundation-design.md §5.1.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BASE="$ROOT/Duet/Assets.xcassets/Colors"
mkdir -p "$BASE"

make_colorset() {
    local name="$1" lightHex="$2" lightAlpha="$3" darkHex="$4" darkAlpha="$5"
    local dir="$BASE/${name}.colorset"
    mkdir -p "$dir"
    # shellcheck disable=SC2059
    cat > "$dir/Contents.json" <<JSON
{
  "colors" : [
    {
      "color" : { "color-space" : "srgb", "components" : { "red" : "0x${lightHex:0:2}", "green" : "0x${lightHex:2:2}", "blue" : "0x${lightHex:4:2}", "alpha" : "${lightAlpha}" } },
      "idiom" : "universal"
    },
    {
      "appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ],
      "color" : { "color-space" : "srgb", "components" : { "red" : "0x${darkHex:0:2}", "green" : "0x${darkHex:2:2}", "blue" : "0x${darkHex:4:2}", "alpha" : "${darkAlpha}" } },
      "idiom" : "universal"
    }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
JSON
}

# name                      lightHex  lightA   darkHex   darkA
make_colorset "brand.primary"       "4A9AAB" "1.000" "68B8CA" "1.000"
make_colorset "brand.primaryMuted"  "4A9AAB" "0.120" "68B8CA" "0.180"
make_colorset "brand.accent"        "E88272" "1.000" "F29A8C" "1.000"
make_colorset "brand.accentMuted"   "E88272" "0.120" "F29A8C" "0.180"
make_colorset "surface.base"        "F7F1E8" "1.000" "141517" "1.000"
make_colorset "surface.card"        "FFFFFF" "1.000" "1F2124" "1.000"
make_colorset "surface.elevated"    "FFFFFF" "1.000" "282A2E" "1.000"
make_colorset "text.primary"        "2A3342" "1.000" "F2F3F5" "1.000"
make_colorset "text.secondary"      "6B7280" "1.000" "9BA3AF" "1.000"
make_colorset "text.inverse"        "FFFFFF" "1.000" "141517" "1.000"
make_colorset "border.subtle"       "000000" "0.062" "FFFFFF" "0.070"
make_colorset "semantic.success"    "3FA86A" "1.000" "5AC385" "1.000"
make_colorset "semantic.warning"    "E88272" "1.000" "F29A8C" "1.000"
make_colorset "semantic.error"      "C94B4B" "1.000" "E26565" "1.000"

# Also ensure Colors group has an empty Contents.json so Xcode treats it as a namespace
cat > "$BASE/Contents.json" <<'JSON'
{ "info" : { "author" : "xcode", "version" : 1 }, "properties" : { "provides-namespace" : true } }
JSON

echo "Wrote $(ls "$BASE" | wc -l | tr -d ' ') entries to $BASE"
