#!/system/bin/sh
# Module removed: bring WingCam back for the user (best effort; if it does not
# show up run: cmd package install-existing --user 0 <package>).
MODDIR=${0%/*}
LIST="$MODDIR/wingcam_pkgs.txt"
[ -s "$LIST" ] || exit 0
(
  until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 3; done
  sleep 10
  for P in $(sort -u "$LIST"); do
    cmd package install-existing --user 0 "$P"
  done
) >/dev/null 2>&1 &
