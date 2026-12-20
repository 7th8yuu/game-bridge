#!/system/bin/sh
# Camera diagnostics v4 (v3 + the Photon app's own log by pid) (read-only). Records the whole log in the background
# while you take ONE photo, then filters it afterwards, so the capture moment
# is not lost (v1/v2 kept only the last lines) and closing the camera app
# does not matter.
#
# Run as root (Termux):
#   su -c "sh /sdcard/Download/cam_diag4.sh"
# Keep the camera app open until the script prints "Xong" (its log is read by pid).
# When it says "CHUP 1 ANH", take ONE 50MP photo, wait ~15 s, then you may leave
# the app. Wait in Termux until it prints "Xong".

OUT=/sdcard/Download/cam_diag4.txt
TMP=/data/local/tmp/cam_diag4_full.log
WAIT="${1:-50}"

logcat -G 16M 2>/dev/null
logcat -c 2>/dev/null
logcat -b all -v threadtime > "$TMP" 2>&1 &
LP=$!
T0="$(date +%T)"
echo "Bat dau $T0. CHUP 1 ANH 50MP BAY GIO, doi ~15 giay. Con ${WAIT} giay..."
sleep "$WAIT"
kill "$LP" 2>/dev/null
echo "Dang thu thap..."

HALP="$(pidof camerahalserver)"
CSP="$(pidof cameraserver)"
PHP="$(pidof com.hinnka.mycamera)"
sec() { echo; echo "===== $* ====="; }

{
  echo "cam_diag4 start=$T0 end=$(date +%T) halpid=$HALP cameraserver=$CSP"
  wc -l < "$TMP"

  sec "photos saved? (newest first)"
  ls -lt --time-style=full-iso /sdcard/DCIM/Camera 2>/dev/null | head -n 8
  ls -lt --time-style=full-iso /sdcard/DCIM 2>/dev/null | head -n 6
  ls -lt --time-style=full-iso /sdcard/Pictures 2>/dev/null | head -n 6
  df -h /sdcard 2>/dev/null | tail -n 1

  sec "camera app (WingCam / Photon) all lines"
  grep -E 'WCamera|com\.sec\.android\.app\.camera|hinnka|mycamera|OneCamera|ImageReader|MediaStore|Exif|ExifInterface|FileNotFound|ENOSPC|EACCES|No space|IOException|OutOfMemory|onCaptureFailed|CaptureFailure|onError' "$TMP" \
    | grep -v -E 'thermal_zone|surfaceflinger' | head -n 1500

  sec "Photon app (pid $PHP) all lines"
  for P in $PHP; do
    awk -v p="$P" '$3==p' "$TMP" | grep -v -E 'thermal_zone|surfaceflinger' | head -n 2500
  done

  sec "cameraserver all lines"
  awk -v p="$CSP" '$3==p' "$TMP" | head -n 1500

  sec "HAL: capture path (remosaic, jpeg, plugins, errors)"
  awk -v p="$HALP" '$3==p' "$TMP" | grep -i -E 'emosaic|tetra|SensorMode|sensor mode|scenario|MTK_FEATURE|negotiate|plugin|JpgEnc|jpeg|Jpeg|JPEG|exif|CapturePipe|capture|Request Error|Fail|fail|timeout|abort|assert|FATAL|ERROR|dequeue|ppl_context|configureStreams|checkStream' \
    | grep -v -E 'aaa_common_custom|ResultPool' | head -n 3000

  sec "HAL: all E/F lines except PQ/BWC noise"
  awk -v p="$HALP" '$3==p && ($5=="E" || $5=="F")' "$TMP" | grep -v -E 'PQSessionManager|BWC' | head -n 400

  sec "crashes, lmkd, oom"
  grep -E 'AndroidRuntime|FATAL|am_crash|am_proc_died|lmkd|lowmemory|oom_adj|signal 11|SIGSEGV|DEBUG  ' "$TMP" | head -n 200

  sec "kernel: sensor / isp / jpeg errors"
  dmesg 2>/dev/null | grep -i -E 'hi5021|imgsensor.*(mode|scenario|err|fail)|seninf|isp.*(err|fail|timeout)|ccu.*err|jpeg|iommu.*fault|smmu|mmu.*fault|camera.*(err|timeout)' | tail -n 100
} > "$OUT" 2>&1

rm -f "$TMP"
echo "Xong: $OUT ($(wc -c < "$OUT") bytes)"
echo "Gui file nay cho minh."
