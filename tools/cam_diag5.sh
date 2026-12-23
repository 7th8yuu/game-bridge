#!/system/bin/sh
# Camera CRASH diagnostics (read-only). Records the whole log while you take
# ONE photo in the camera app, then filters it. Works even if the app or the
# camera HAL dies (nothing is read by pid of a process that may be gone).
#
# Run as root (Termux):
#   su -c "sh /sdcard/Download/cam_diag5.sh"
# When it says "CHUP 1 ANH", take ONE photo (the one that crashes), wait ~10 s,
# then wait in Termux until it prints "Xong".

OUT=/sdcard/Download/cam_diag5.txt
TMP=/data/local/tmp/cam_diag5_full.log
WAIT="${1:-45}"

logcat -G 16M 2>/dev/null
logcat -c 2>/dev/null
logcat -b all -v threadtime > "$TMP" 2>&1 &
LP=$!
T0="$(date +%T)"
echo "Bat dau $T0. CHUP 1 ANH BAY GIO. Con ${WAIT} giay..."
sleep "$WAIT"
kill "$LP" 2>/dev/null
echo "Dang thu thap..."
sec() { echo; echo "===== $* ====="; }

{
  echo "cam_diag5 start=$T0 end=$(date +%T) lines=$(wc -l < "$TMP")"
  echo "hal=$(pidof camerahalserver) cameraserver=$(pidof cameraserver) photon=$(pidof com.hinnka.mycamera)"

  sec "Java crash (FATAL EXCEPTION, with stack)"
  grep -n -A40 'FATAL EXCEPTION' "$TMP" | head -n 250

  sec "native crash (signal, backtrace)"
  grep -n -E 'Fatal signal|SIGSEGV|SIGABRT|SIGBUS|backtrace:|Abort message|>>> .* <<<|tombstoned|crash_dump' "$TMP" | head -n 120

  sec "who died / who was killed"
  grep -n -E 'am_crash|am_proc_died|am_kill|am_anr|ANR in|Process .* has died|binderDied|Camera service died|CameraService.*(died|disconnect)|camerahalserver.*(died|exit)|Killing .*(hinnka|camera)|lmkd|lowmemory|OutOfMemory|Out of memory' "$TMP" | head -n 120

  sec "Photon / camera app lines (by name)"
  grep -E 'hinnka|mycamera|PhotonCamera|Camera2Controller|CameraViewModel|remosaic|50MP|use50mp|ImageReader|onCaptureFailed|CaptureFailure|onError' "$TMP" \
    | grep -v -E 'thermal_zone|surfaceflinger' | head -n 800

  sec "cameraserver lines (by tag)"
  grep -E 'CameraService|Camera3|Camera2Client|CameraDevice|Camera3-|HidlCamera|AidlCamera' "$TMP" | head -n 500

  sec "camera HAL: remosaic / capture / errors (by tag, any pid)"
  grep -i -E 'emosaic|MTK_FEATURE|MFNR|JpgEnc|ppl_context|Request Error|assert|abort|FATAL|timeout|dequeue|configureStreams|BufferQueue.*(fail|err)' "$TMP" \
    | grep -E 'mtkcam|MtkCam|CamHAL|camerahal|MtkCam|Hal3|PipelineModel|P2|P1|Mfnr|MFNR|Remosaic|remosaic|JpgEnc|Jpeg' \
    | grep -v -E 'aaa_common_custom|ResultPool' | head -n 600

  sec "tombstones (newest, modified in the last 15 min)"
  ls -lt --time-style=full-iso /data/tombstones 2>/dev/null | head -n 6
  for F in $(find /data/tombstones -maxdepth 1 -type f -mmin -15 ! -name '*.pb' 2>/dev/null | head -n 2); do
    echo "--- $F"
    head -n 140 "$F"
  done

  sec "kernel: camera / isp / iommu errors"
  dmesg 2>/dev/null | grep -i -E 'hi5021|imgsensor.*(err|fail)|seninf|isp.*(err|fail|timeout)|ccu.*err|jpeg|iommu.*fault|smmu|mmu.*fault|camera.*(err|timeout)|out of memory|oom' | tail -n 80
} > "$OUT" 2>&1

rm -f "$TMP"
echo "Xong: $OUT ($(wc -c < "$OUT") bytes)"
echo "Gui file nay cho minh."
