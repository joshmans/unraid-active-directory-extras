#!/bin/bash
# rc.watchdog with stubbed Samba commands: what it restarts, and when it must not.
cd "$(dirname "$0")/.." || exit 1
S=$PWD/active.directory/scripts/rc.watchdog
T=$(mktemp -d)
pass=0; fail=0
check() { if [ "$2" = "$3" ]; then pass=$((pass + 1)); else fail=$((fail + 1)); echo "FAIL: $1 (got '$2', want '$3')"; fi; }

mkdir -p "$T/bin"
stub() { printf '#!/bin/bash\n%s\n' "$2" >"$T/bin/$1"; chmod +x "$T/bin/$1"; }
stub pgrep '[ "$2" = smbd ] && [ -f "'"$T"'/smbd" ]'
stub testparm 'case "$*" in *security*) cat "'"$T"'/security";; *workgroup*) echo home;; *netbios*) echo box;; esac'
stub wbinfo 'if [ "$1" = -n ]; then echo "$2" >>"'"$T"'/looked"; [ -f "'"$T"'/healthy" ]; fi'
stub net '[ -f "'"$T"'/joined" ]'
stub smbcontrol 'echo shutdown >>"'"$T"'/calls"'
stub winbindd 'echo start >>"'"$T"'/calls"; [ -f "'"$T"'/fixable" ] && touch "'"$T"'/healthy"; true'
stub rc.samba 'echo samba-$1 >>"'"$T"'/calls"; [ -f "'"$T"'/fixable" ] && touch "'"$T"'/healthy" "'"$T"'/joined"; [ -f "'"$T"'/dies" ] && rm "'"$T"'/smbd"; true'
stub notify 'echo "$4" >>"'"$T"'/alerts"'
stub logger 'true'
stub killall 'true'
stub sleep 'true'
stub timeout 'shift; "$@"'

run() {
	PATH="$T/bin:$PATH" AD_CONFIG="$T/cfg" AD_STATE_DIR="$T/state" AD_SAMBA_LOG_DIR="$T" \
		AD_NOTIFY="$T/bin/notify" AD_WINBINDD="$T/bin/winbindd" AD_RC_SAMBA="$T/bin/rc.samba" bash "$S" >/dev/null 2>&1
}
reset() {
	rm -rf "$T/state" "$T/calls" "$T/alerts" "$T/looked" "$T/healthy" "$T/cfg" "$T/dies" "$T"/ad-watchdog-*
	touch "$T/smbd" "$T/joined" "$T/fixable"; echo ADS >"$T/security"
}
starts() { grep -cx start "$T/calls" 2>/dev/null || true; }
alerts() { wc -l <"$T/alerts" 2>/dev/null | tr -d ' ' || true; }

reset; touch "$T/healthy"; run
check "healthy: nothing is restarted" "$(starts)" ""
check "the computer account is what is looked up" "$(head -n1 "$T/looked")" 'HOME\BOX$'

reset; run; rc=$?
check "broken lookups: winbindd is restarted once" "$(starts)" "1"
check "and it recovers" "$rc" "0"
check "with one notification" "$(alerts)" "1"

reset; echo 'AUTO_RECOVER="no"' >"$T/cfg"; run
check "turned off: nothing is restarted" "$(starts)" ""
reset; rm "$T/smbd"; run
check "Samba stopped: nothing is started" "$(starts)" ""
reset; echo user >"$T/security"; run
check "not a domain member: nothing is restarted" "$(starts)" ""

reset; rm "$T/joined"; run; run
check "join check failing: nothing is restarted" "$(starts)" ""
check "and one notification for the whole outage" "$(alerts)" "1"

reset; rm "$T/fixable"; run; run
check "not fixed by a restart: no second restart within 30 minutes" "$(starts)" "1"

reset; mkdir -p "$T/state"; now=$(date +%s); printf '%s\n%s\n%s\n' $((now - 3600)) $((now - 7200)) $((now - 9000)) >"$T/state/restarts"; run; run
check "3 restarts in a day: no more" "$(starts)" ""
check "and it says so once" "$(alerts)" "1"

reset; mkdir -p "$T/state"; printf '%s\n' $((now - 90000)) $((now - 90001)) $((now - 90002)) >"$T/state/restarts"; run
check "restarts older than a day do not count" "$(starts)" "1"

samba() { grep -c samba-restart "$T/calls" 2>/dev/null || true; }
optin() { echo 'AUTO_RECOVER_RESTART_SAMBA="yes"' >"$T/cfg"; rm "$T/joined"; }

reset; rm "$T/joined"; run
check "join failing, option not set: Samba is left alone" "$(samba)" ""
reset; optin; run; rc=$?
check "join failing, option on: Samba is restarted once" "$(samba)" "1"
check "winbindd is not restarted on its own as well" "$(starts)" "0"
check "and it recovers" "$rc" "0"
check "one notice before the restart, one after" "$(alerts)" "2"
reset; touch "$T/cfg"; echo 'AUTO_RECOVER_RESTART_SAMBA="yes"' >"$T/cfg"; run
check "join good, option on: only winbindd is restarted" "$(samba)/$(starts)" "0/1"
reset; optin; rm "$T/fixable"; run; run
check "not fixed: no second Samba restart within 30 minutes" "$(samba)" "1"
reset; optin; rm "$T/fixable"; touch "$T/dies"; run
check "Samba not coming back is reported as such" "$(tail -n1 "$T/alerts")" "Samba is not running"
reset; optin; echo 'AUTO_RECOVER="no"' >>"$T/cfg"; run
check "automatic recovery off overrides it" "$(samba)" ""

# The cron job written for the chosen frequency.
source "$PWD/active.directory/scripts/common.sh"
export AD_CRON_FILE="$T/cron" AD_UPDATE_CRON=true
line() { schedule_watchdog yes "$1" /usr/local/emhttp; tail -n1 "$T/cron" | awk '{print $1,$2,$3,$4,$5}'; }
check "default frequency is 10 minutes" "$(line "")" "*/10 * * * *"
check "5 minutes" "$(line 5)" "*/5 * * * *"
check "30 minutes" "$(line 30)" "*/30 * * * *"
check "1 hour" "$(line 60)" "0 * * * *"
check "an unexpected value never reaches the crontab" "$(line '1 * * * * reboot #')" "*/10 * * * *"
schedule_watchdog no 10 /usr/local/emhttp
check "turned off: the cron job is removed" "$([ -e "$T/cron" ] && echo there || echo gone)" "gone"

rm -rf "$T"
echo "watchdog_test: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
