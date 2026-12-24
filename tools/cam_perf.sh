#!/system/bin/sh
# Preview-lag measurement (read-only). Start it, then within DELAY seconds open
# the camera app and keep the live preview on screen (do not take a photo)
# until it prints "Xong".
#
#   su -c "sh /sdcard/Download/cam_perf.sh"        (DELAY defaults to 25 s)
OUT=/sdcard/Download/cam_perf.txt
DELAY="${1:-25}"
echo "Mo camera Photon trong $DELAY giay, roi giu man hinh xem truoc..."
sleep "$DELAY"
echo "Dang do..."
sec() { echo; echo "===== $* ====="; }

{
  echo "cam_perf $(date '+%F %T') uptime=$(cut -d' ' -f1 /proc/uptime)s"
  echo "photon=$(pidof com.hinnka.mycamera) hal=$(pidof camerahalserver) cameraserver=$(pidof cameraserver)"
  echo "foreground: $(dumpsys activity activities 2>/dev/null | grep -m1 -E 'topResumedActivity|mResumedActivity' | cut -c1-160)"

  sec "memory"
  grep -E 'MemTotal|MemFree|MemAvailable|SwapTotal|SwapFree|Cached|CmaTotal|CmaFree' /proc/meminfo
  cat /proc/pressure/memory 2>/dev/null
  dumpsys meminfo 2>/dev/null | sed -n '/Total PSS by process/,/Total PSS by OOM/p' | head -n 18

  sec "Photon memory"
  dumpsys meminfo com.hinnka.mycamera 2>/dev/null | head -n 32

  sec "camera service (streams, sensor, fps)"
  dumpsys media.camera 2>/dev/null | head -n 260

  sec "Photon UI jank"
  dumpsys gfxinfo com.hinnka.mycamera 2>/dev/null | grep -E 'Total frames|Janky|percentile|Number (Missed|High|Slow)' | head -n 12

  sec "CPU now (top)"
  top -b -n 1 -m 14 2>&1 | head -n 26

  sec "temperature / clocks"
  dumpsys battery 2>/dev/null | grep -i temp
  for Z in /sys/class/thermal/thermal_zone*; do echo "$(cat $Z/type 2>/dev/null) $(cat $Z/temp 2>/dev/null)"; done | head -n 14
  for C in /sys/devices/system/cpu/cpu[0-7]; do echo "$(basename $C) cur=$(cat $C/cpufreq/scaling_cur_freq 2>/dev/null) max=$(cat $C/cpufreq/scaling_max_freq 2>/dev/null)"; done
  dumpsys thermalservice 2>/dev/null | grep -i -E 'status|throttl' | head -n 8

  sec "custom vendor keys saved in Photon (they apply to PREVIEW too)"
  grep -r -a -o 'com\.mediatek[A-Za-z0-9._]*' /data/data/com.hinnka.mycamera/shared_prefs /data/data/com.hinnka.mycamera/files /data/data/com.hinnka.mycamera/datastore 2>/dev/null | sort -u | head -n 10

  sec "HAL: sensor mode / fps / remosaic (last minute)"
  logcat -b all -d 2>/dev/null | grep -i -E 'sensor ?mode|SensorMode|scenario|4cell|binning|frame ?rate|framerate|fps|emosaic' \
    | grep -E 'mtkcam|MtkCam|CamHAL|Hal3|PipelineModel|P1|HalSensor|ImgSensor|Remosaic|remosaic' | tail -n 70

  sec "kills since boot"
  logcat -b all -d 2>/dev/null | grep -c 'lowmemorykiller: Kill'
} > "$OUT" 2>&1

echo "Xong: $OUT ($(wc -c < "$OUT") bytes)"
echo "Gui file nay cho minh."
