#!/system/bin/sh
# Who eats the RAM when you take a 50MP photo? (read-only)
# Samples memory twice a second for DUR seconds into a CSV.
#   su -c "sh /sdcard/Download/cam_mem.sh"      (DUR defaults to 40)
# Start it, open Photon, wait ~8 s, take ONE photo, wait until "Xong".
OUT=/sdcard/Download/cam_mem.csv
DUR="${1:-40}"
pss() { # $1=pid -> MB
  [ -n "$1" ] || { echo 0; return; }
  K="$(grep -m1 '^Pss:' /proc/$1/smaps_rollup 2>/dev/null | tr -s ' ' | cut -d' ' -f2)"
  echo $(( ${K:-0} / 1024 ))
}
mem() { V="$(grep -m1 "^$1:" /proc/meminfo | tr -s ' ' | cut -d' ' -f2)"; echo "${V:-0}"; }
echo "t,avail_mb,free_mb,swapfree_mb,cmafree_mb,photon_mb,hal_mb,cameraserver_mb,system_server_mb,surfaceflinger_mb" > "$OUT"
echo "Bat dau do $DUR giay. Mo Photon, doi ~8 giay, CHUP 1 anh."
N=0
MAX=$((DUR * 2))
while [ "$N" -lt "$MAX" ]; do
  PH="$(pidof com.hinnka.mycamera | cut -d' ' -f1)"
  HAL="$(pidof camerahalserver | cut -d' ' -f1)"
  CS="$(pidof cameraserver | cut -d' ' -f1)"
  SS="$(pidof system_server | cut -d' ' -f1)"
  SF="$(pidof surfaceflinger | cut -d' ' -f1)"
  echo "$((N / 2)).$(( (N % 2) * 5 )),$(( $(mem MemAvailable) / 1024 )),$(( $(mem MemFree) / 1024 )),$(( $(mem SwapFree) / 1024 )),$(( $(mem CmaFree) / 1024 )),$(pss $PH),$(pss $HAL),$(pss $CS),$(pss $SS),$(pss $SF)" >> "$OUT"
  N=$((N + 1))
  sleep 0.5
done
echo "Xong: $OUT"
echo "Gui file nay cho minh."
