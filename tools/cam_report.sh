#!/system/bin/sh
# Camera crash report, NO recording: dumps what the log daemon (logd) already
# holds, so it still works after Termux / the camera app / apps were killed.
#
# Before the photo (once, lost on reboot):   su -c "logcat -G 16M"
# Crash the camera, reopen Termux, then:     su -c "sh /sdcard/Download/cam_report.sh"
# Run it within a few minutes of the crash. Send /sdcard/Download/cam_report.txt

OUT=/sdcard/Download/cam_report.txt
TMP=/data/local/tmp/cam_report_full.log
logcat -b all -v threadtime -d > "$TMP" 2>&1
sec() { echo; echo "===== $* ====="; }

{
  echo "cam_report now=$(date '+%F %T') uptime=$(cut -d' ' -f1 /proc/uptime)s log_lines=$(wc -l < "$TMP")"
  echo "log first: $(sed -n 2p "$TMP" | cut -c1-30)   last: $(tail -n 1 "$TMP" | cut -c1-30)"
  echo "hal=$(pidof camerahalserver) cameraserver=$(pidof cameraserver) photon=$(pidof com.hinnka.mycamera) termux=$(pidof com.termux)"

  sec "memory now"
  grep -E 'MemTotal|MemFree|MemAvailable|SwapTotal|SwapFree|Cached|Shmem|CmaTotal|CmaFree|ION|Gpu' /proc/meminfo
  cat /proc/pressure/memory 2>/dev/null
  cat /proc/sys/vm/swappiness 2>/dev/null

  sec "killed processes (lmkd / am_kill / died)"
  grep -n -E 'lmkd|am_kill|am_proc_died|am_crash|am_anr|ANR in|Killing |killProcessGroup|has died|binderDied|CameraService.*died|Camera service died|lowmemory|low memory|Out of memory|OutOfMemory' "$TMP" | head -n 200

  sec "Java crash (FATAL EXCEPTION, with stack)"
  grep -n -A40 'FATAL EXCEPTION' "$TMP" | head -n 250

  sec "native crash (signal, backtrace)"
  grep -n -E 'Fatal signal|SIGSEGV|SIGABRT|SIGBUS|backtrace:|Abort message|>>> .* <<<|tombstoned|crash_dump' "$TMP" | head -n 120

  sec "system_server / zygote restarts"
  grep -n -E 'Zygote.*(died|killed)|system_server.*(died|crash)|Watchdog|WATCHDOG|\*\*\* (ERROR|FATAL)|init: .*(Service|service) .* (killed|exited)|Starting service' "$TMP" | grep -v -E 'Starting service .(vold|adbd)' | head -n 80

  sec "Photon / camera app lines (by name)"
  grep -E 'hinnka|mycamera|PhotonCamera|Camera2Controller|CameraViewModel|remosaic|50MP|use50mp|ImageReader|onCaptureFailed|CaptureFailure' "$TMP" \
    | grep -v -E 'thermal_zone|surfaceflinger' | tail -n 600

  sec "camera HAL: remosaic / capture / errors"
  grep -i -E 'emosaic|MTK_FEATURE|MFNR|JpgEnc|Request Error|assert|abort|FATAL|timeout|dequeue|configureStreams|alloc|ion|memory' "$TMP" \
    | grep -E 'mtkcam|MtkCam|CamHAL|camerahal|Hal3|PipelineModel|Mfnr|MFNR|emosaic|JpgEnc|Jpeg|ion|ION' \
    | grep -v -E 'aaa_common_custom|ResultPool' | tail -n 500

  sec "kernel: lowmem / oom / camera / iommu"
  dmesg 2>/dev/null | grep -i -E 'lowmem|lmk|oom|out of memory|killed process|hi5021|seninf|isp.*(err|fail|timeout)|iommu.*fault|ion.*(fail|err)|ccu.*err' | tail -n 80

  sec "tombstones (modified in the last 30 min)"
  ls -lt --time-style=full-iso /data/tombstones 2>/dev/null | head -n 5
  for F in $(find /data/tombstones -maxdepth 1 -type f -mmin -30 ! -name '*.pb' 2>/dev/null | head -n 2); do
    echo "--- $F"; head -n 120 "$F"
  done

  sec "previous boot traces (only if the phone rebooted)"
  ls -l /sys/fs/pstore 2>/dev/null | head -n 8
} > "$OUT" 2>&1

rm -f "$TMP"
echo "Xong: $OUT ($(wc -c < "$OUT") bytes)"
echo "Gui file nay cho minh."
