#!/system/bin/sh
# Runs on every boot (late_start). Makes sure WingCam is really gone for the
# user: hiding its folder is not enough when an update of it sits in /data or
# when the folder could not be hidden. Reversible:
#   cmd package install-existing --user 0 <package>
MODDIR=${0%/*}
LIST="$MODDIR/wingcam_pkgs.txt"
LOG="$MODDIR/service.log"
[ -s "$LIST" ] || exit 0

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 3; done
sleep 15

for P in $(sort -u "$LIST"); do
  N=0
  while [ "$N" -lt 3 ]; do
    pm list packages --user 0 2>/dev/null | grep -qx "package:$P" || break
    echo "$(date '+%F %T') pm uninstall -k --user 0 $P" >> "$LOG"
    pm uninstall -k --user 0 "$P" >> "$LOG" 2>&1
    N=$((N + 1))
    sleep 3
  done
  if pm list packages --user 0 2>/dev/null | grep -qx "package:$P"; then
    echo "$(date '+%F %T') STILL INSTALLED: $P" >> "$LOG"
  else
    echo "$(date '+%F %T') gone: $P" >> "$LOG"
  fi
done
