#!/system/bin/sh
# Camera diagnostics v2 (read-only). v1 lost the capture window because noisy
# surfaceflinger lines filled its tail; this one keeps the camera processes' own logs.
#
# Run as root (Termux):
#   su -c "sh /sdcard/Download/cam_diag2.sh"
# When it says "CHUP ANH", open the camera app and take the 50MP photo that fails.

OUT=/sdcard/Download/cam_diag2.txt
WAIT="${1:-60}"
NOISE='surfaceflinger|AdbDebugging|NullBinder|AsyncOperation|MdnsDiscovery|ImeTracker|vibrator|WindowManager|ImageReader_JNI'

logcat -G 16M 2>/dev/null
logcat -c 2>/dev/null
T0="$(date +%T)"
echo "Bat dau $T0. CHUP ANH LOI BAY GIO. Con ${WAIT} giay..."
sleep "$WAIT"
echo "Dang thu thap..."

sec() { echo; echo "===== $* ====="; }
pidlog() {  # $1 = label, rest = pids
  L="$1"; shift
  for P in "$@"; do
    sec "logcat $L pid $P"
    logcat -d -v threadtime --pid="$P" 2>/dev/null | tail -n 1200
  done
}

{
  echo "cam_diag2 start=$T0 end=$(date +%T)"
  getprop ro.product.model
  getprop ro.build.fingerprint

  sec "camera processes"
  HALP="$(pidof camerahalserver)"; CSP="$(pidof cameraserver)"
  WCP="$(pidof com.sec.android.app.camera)"; PHP="$(pidof com.hinnka.mycamera)"
  echo "camerahalserver=$HALP cameraserver=$CSP wingcam=$WCP photon=$PHP"

  sec "camera service events (head)"
  dumpsys media.camera 2>/dev/null | sed -n '1,90p'

  sec "media.camera errors"
  dumpsys media.camera 2>/dev/null | grep -i -E 'error|fail|timeout' | head -n 60

  pidlog "camerahalserver" $HALP
  pidlog "cameraserver" $CSP
  pidlog "wingcam" $WCP
  pidlog "photon" $PHP

  sec "logcat crash buffer"
  logcat -d -b crash -v threadtime 2>/dev/null | tail -n 120

  sec "logcat fatal and camera keywords (all buffers, noise removed)"
  logcat -d -b all -v threadtime 2>/dev/null | grep -v -E "$NOISE" \
    | grep -i -E 'fatal|AndroidRuntime|died|signal [0-9]|abort|assert|remosaic|8160|6120|tombstone|ANR in|camera.*(error|fail|timeout)' | tail -n 300

  sec "kernel: sensor / isp errors"
  dmesg 2>/dev/null | grep -i -E 'hi5021|imgsensor.*(mode|scenario|err|fail)|seninf|isp.*(err|fail|timeout)|ccu.*err|iommu.*fault|smmu|mmu.*fault|camera.*(err|timeout)' | tail -n 100

  sec "tombstones"
  ls -lt /data/tombstones 2>/dev/null | head -n 6
} > "$OUT" 2>&1

echo "Xong: $OUT ($(wc -c < "$OUT") bytes)"
echo "Gui file nay cho minh."
