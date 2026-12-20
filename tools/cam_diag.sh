#!/system/bin/sh
# Camera diagnostics for the SM-A055F 50MP work. Read-only: it only reads
# logs and system info and writes one text file.
#
# Run as root (Termux):
#   su -c "sh /sdcard/Download/cam_diag.sh"
# When it says "CHUP ANH", open the camera app and take the 50MP photo that fails.

OUT=/sdcard/Download/cam_diag.txt
WAIT="${1:-45}"

logcat -c 2>/dev/null
echo "CHUP ANH LOI BAY GIO. Con ${WAIT} giay..."
sleep "$WAIT"
echo "Dang thu thap..."

sec() { echo; echo "===== $* ====="; }

{
  echo "cam_diag $(date)"
  sec "device"
  getprop ro.product.model
  getprop ro.build.fingerprint
  getprop ro.build.version.release
  getprop ro.board.platform
  uname -a

  sec "camera props"
  getprop | grep -i -E 'camera|mtkcam|imgsensor|vendor\.mtk.*cam' | head -n 60

  sec "camera packages"
  pm list packages -f 2>/dev/null | grep -i -E 'cam|wing|photon'

  sec "camera HAL files"
  ls -l /vendor/lib64/hw 2>/dev/null | grep -i camera
  ls -l /vendor/lib64 2>/dev/null | grep -i -E 'mtkcam_(metastore|hal|utils)|remosaic|tetra|libcam\.(hal|plugin)' | head -n 40
  ls /vendor/lib64/mtk_platform 2>/dev/null | head -n 5

  sec "sensor driver (dmesg)"
  dmesg 2>/dev/null | grep -i -E 'imgsensor|s5k|hi50|gc50|remosaic|sensor.*(probe|init)' | tail -n 60
  lsmod 2>/dev/null | grep -i -E 'imgsensor|sensor|camera'

  sec "media.camera (head)"
  dumpsys media.camera 2>/dev/null | head -n 300

  sec "media.camera (errors)"
  dumpsys media.camera 2>/dev/null | grep -i -E 'error|fail|timeout' | head -n 60

  sec "logcat crash buffer"
  logcat -d -b crash 2>/dev/null | tail -n 80

  sec "logcat camera (after capture)"
  logcat -d -b all 2>/dev/null | grep -i -E 'wingcam|photon|hinnka|cameraserver|camerahalserver|camera\.provider|mtkcam|remosaic|MtkCam|FATAL|Exception|buffer|timeout|error' | tail -n 500

  sec "tombstones"
  ls -lt /data/tombstones 2>/dev/null | head -n 8
} > "$OUT" 2>&1

echo "Xong: $OUT ($(wc -c < "$OUT") bytes)"
echo "Gui file nay cho minh."
