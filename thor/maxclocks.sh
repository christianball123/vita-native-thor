#!/bin/sh
# Vita Native: "clock always max" for the AYN Thor. The pipeline runs `maxclocks.sh on` before a game starts and
# `maxclocks.sh off` after it exits (vitarecomp run: ATIV_PRE_LAUNCH / ATIV_POST_EXIT, set by the AppImage's AppRun).
#   on:  every CPU cluster's minimum frequency raised to its maximum (governor performance), the GPU's devfreq the same
#        (mainline msm: /sys/class/devfreq/*.gpu; Qualcomm's kgsl: /sys/class/kgsl/kgsl-3d0), and the power profile set to
#        performance where power-profiles-daemon / tuned-ppd runs. What was there before is saved first.
#   off: everything put back as it was.
# Writes go straight to sysfs when allowed, else through `sudo -n` (no password prompt: in Game Mode nobody could answer it).
# VITA_NATIVE_MAXCLOCKS=0 turns it off. It never fails the game's start: every step is best effort, and it always exits 0.
[ "${VITA_NATIVE_MAXCLOCKS:-1}" = 0 ] && exit 0
S=${VITA_NATIVE_SYSFS:-}   # (a test: a fake sysfs root)
STATE=${XDG_RUNTIME_DIR:-/tmp}/vita-native-clocks.$(id -u)
LOG=${XDG_RUNTIME_DIR:-/tmp}/vita-native-clocks.log

put() {   # put <file> <value>
	[ -e "$1" ] || return 1
	{ printf '%s\n' "$2" > "$1"; } 2>/dev/null && return 0
	command -v sudo >/dev/null 2>&1 && printf '%s\n' "$2" | sudo -n tee "$1" >/dev/null 2>&1 && return 0
	echo "can't write $1" >> "$LOG"; return 1
}
save() { [ -e "$1" ] && printf '%s\t%s\n' "$1" "$(cat "$1" 2>/dev/null)" >> "$STATE.new"; }

case "$1" in
on)
	[ -f "$STATE" ] && "$0" off   # (a game that crashed earlier left its values: put them back before saving anew)
	: > "$STATE.new"; : > "$LOG"
	for p in ${S}/sys/devices/system/cpu/cpufreq/policy*; do
		[ -d "$p" ] || continue
		save "$p/scaling_governor"; save "$p/scaling_min_freq"
		grep -qw performance "$p/scaling_available_governors" 2>/dev/null && put "$p/scaling_governor" performance
		put "$p/scaling_min_freq" "$(cat "$p/cpuinfo_max_freq")"
	done
	for g in ${S}/sys/class/devfreq/*gpu* ${S}/sys/class/kgsl/kgsl-3d0/devfreq; do
		[ -d "$g" ] || continue
		save "$g/governor"; save "$g/min_freq"
		top=$(cat "$g/max_freq" 2>/dev/null)
		[ -n "$top" ] && put "$g/min_freq" "$top"
		grep -qw performance "$g/available_governors" 2>/dev/null && put "$g/governor" performance
	done
	if [ -d ${S}/sys/class/kgsl/kgsl-3d0 ]; then   # (kgsl: the power level, 0 is the fastest; no idle clock-down)
		save ${S}/sys/class/kgsl/kgsl-3d0/min_pwrlevel; save ${S}/sys/class/kgsl/kgsl-3d0/force_clk_on
		put ${S}/sys/class/kgsl/kgsl-3d0/min_pwrlevel 0; put ${S}/sys/class/kgsl/kgsl-3d0/force_clk_on 1
	fi
	if command -v powerprofilesctl >/dev/null 2>&1; then
		printf 'profile\t%s\n' "$(powerprofilesctl get 2>/dev/null)" >> "$STATE.new"
		powerprofilesctl set performance >/dev/null 2>&1 || echo "powerprofilesctl: no performance profile" >> "$LOG"
	fi
	mv -f "$STATE.new" "$STATE"
	;;
off)
	[ -f "$STATE" ] || exit 0
	# (min before governor: a governor change can clamp the minimum again; then the governor, then the minimum once more)
	while IFS="$(printf '\t')" read -r f v; do
		[ -z "$v" ] && continue
		if [ "$f" = profile ]; then powerprofilesctl set "$v" >/dev/null 2>&1; continue; fi
		case "$f" in */min_freq|*/scaling_min_freq) put "$f" "$v" ;; esac
	done < "$STATE"
	while IFS="$(printf '\t')" read -r f v; do
		[ -z "$v" ] || [ "$f" = profile ] && continue
		put "$f" "$v"
	done < "$STATE"
	rm -f "$STATE"
	;;
*) echo "usage: maxclocks.sh on|off"; exit 0 ;;
esac
exit 0
