#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Run with host ucode. Each case loads the real board and theme modules afresh.
set -eu

cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -r "$tmp"' EXIT

cat > "$tmp/fs.uc" <<'UC'
export function readfile(path) {
	if (path == '/tmp/sysinfo/board_name')
		return getenv('BOARD_NAME');
	return path == '/etc/board-panel.json' ? getenv('BOARD') : null;
}
UC
cat > "$tmp/lv.uc" <<'UC'
export function init() { return true; }
export function image_load(path) { return path; }
export function font_load(path) { return index(path, 'missing') < 0 ? path : null; }
export function font_line_height(font) { return 19; }
export function screen() {
	return getenv('SCREEN') ? { width: () => 172, height: () => 320 } : null;
}
UC

check() {
	BOARD="$1" SCREEN="$2" BOARD_NAME="${4:-}" \
	"${UCODE:-ucode}" -L "$PWD/ucode" -L "$tmp" -e "
		import { profile, display, layout } from 'lvgl.board';
		import { W, H, HEAD_FONT } from 'lvgl.theme';
		if (!($3))
			die(sprintf('unexpected layout: %J %J\\n', display, layout));
	"
}

check '' '' 'W == 320 && H == 240 && layout.gauge.direction == "row"'
check 'bad json' 'yes' 'W == 172 && H == 320 && display.orientation == "portrait"'

profiles='{
	"boards": {
		"test,wide":"wide", "test,other":"wide",
		"test,tall":"tall", "test,missing":"absent"
	},
	"profiles": {
		"wide":{"display":{"width":320,"height":240,"orientation":"landscape"}},
		"tall":{"display":{"width":240,"height":320},"layout":{"dots":{"gap":6}},
			"app":{"title":"Tall"}}
	}
}'
check "$profiles" yes 'W == 320 && H == 240 && layout.gauge.direction == "row"' test,wide
check "$profiles" yes 'W == 320 && H == 240' test,other
check "$profiles" yes 'W == 240 && H == 320 && layout.dots.gap == 6 && profile.app.title == "Tall"' test,tall
check "$profiles" yes 'W == 172 && H == 320 && !length(keys(profile))' test,missing
check "$profiles" yes 'W == 172 && H == 320 && !length(keys(profile))' test,unknown
check "$profiles" '' 'W == 320 && H == 240'

check '{"panel":{"display":{"width":240,"height":0}}}' 'yes' \
	'W == 172 && H == 320 && profile.display.width == 240'
check '{"panel":{"display":{"width":240,"height":320}}}' '' \
	'W == 240 && H == 320 && layout.gauge.direction == "column"'
check '{"panel":{"display":{"width":172,"height":320,"orientation":"invalid"}}}' '' \
	'display.orientation == "portrait" && layout.dialog.inset == 8 && index(HEAD_FONT, "semibold_15") >= 0'
check '{"panel":{"display":{"width":320,"height":240,"orientation":"portrait"},
	"layout":{"gauge":{"gap":7},"fonts":{"header":"inter_regular_13"}}}}' '' \
	'layout.gauge.direction == "column" && layout.gauge.gap == 7 && index(HEAD_FONT, "regular_13") >= 0'
check '{"panel":{"layout":{"gauge":{"direction":"row","size":0},"dots":{"gap":-2},
	"fonts":{"header":"missing"},"dialog":{"inset":12}}}}' 'yes' \
	'layout.gauge.direction == "row" && layout.gauge.size == 72 && layout.dots.gap == 9 &&
	 layout.dialog.inset == 12 && index(HEAD_FONT, "semibold_15") >= 0'
