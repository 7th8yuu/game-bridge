#!/system/bin/sh
# KernelSU module: replace WingCam with PhotonCamera.
# Sourced by the installer (ui_print, abort, set_perm_recursive, $MODPATH, $ARCH exist).
#
# - PhotonCamera goes in as a system app: system/app/PhotonCamera/PhotonCamera.apk
# - WingCam is found on the phone (pm list packages -f) and its app folder is
#   hidden with a ".replace" marker. Removing this module brings WingCam back.

[ "$ARCH" = "arm64" ] || abort "! Cần arm64, máy này là: $ARCH"

PKG="$(cat "$MODPATH/package.txt" 2>/dev/null)"
[ -n "$PKG" ] || abort "! Thiếu package.txt trong module"
ui_print "- PhotonCamera: $PKG"

# A normal (data) install with another signature blocks the system copy.
OLD="$(pm path "$PKG" 2>/dev/null | head -n 1)"
case "$OLD" in
  package:/data/*)
    ui_print "! PhotonCamera đã cài thường (/data)."
    ui_print "! Gỡ nó trước, rồi cài lại module:"
    ui_print "!   pm uninstall $PKG"
    ;;
esac

LIST="$MODPATH/.wing_candidates"
: > "$LIST"
pm list packages -f 2>/dev/null | grep -i -E 'wing.{0,8}cam' >> "$LIST"

# Fallback: look for a folder named like WingCam.
if [ ! -s "$LIST" ]; then
  for D in /system/app /system/priv-app /system_ext/app /system_ext/priv-app \
           /product/app /product/priv-app /vendor/app /odm/app; do
    for X in "$D"/*; do
      [ -d "$X" ] || continue
      case "$(basename "$X" | tr 'A-Z' 'a-z')" in
        *wing*cam*)
          A="$(ls "$X" 2>/dev/null | grep '\.apk$' | head -n 1)"
          [ -n "$A" ] && echo "package:$X/$A=?" >> "$LIST"
          ;;
      esac
    done
  done
fi

replace_dir() {
  # $1 = original app folder (e.g. /product/app/WingCam)
  case "$1" in
    /system/*) REL="$1" ;;
    *)         REL="/system$1" ;;
  esac
  T="$MODPATH$REL"
  mkdir -p "$T"
  : > "$T/.replace"                  # magic mount reads this marker
  # overlayfs (KernelSU meta-overlayfs) needs the opaque attribute instead.
  setfattr -n trusted.overlay.opaque -v y "$T" 2>/dev/null \
    || ui_print "! setfattr lỗi, nhờ installer đánh dấu (REPLACE)"
  # The installer also marks everything listed in REPLACE.
  REPLACE="$REPLACE $REL"
  chcon --reference="$1" "$T" 2>/dev/null
  chmod 0755 "$T"
}

REPLACED=0
: > "$MODPATH/replaced.txt"
: > "$MODPATH/wingcam_pkgs.txt"   # service.sh uninstalls these for user 0 on every boot
while IFS= read -r LINE; do
  [ -n "$LINE" ] || continue
  P="${LINE#package:}"
  APK="${P%=*}"
  WPKG="${P##*=}"
  DIR="${APK%/*}"
  PARENT="${DIR%/*}"; PARENT="${PARENT##*/}"
  ROOT="${DIR#/}"; ROOT="${ROOT%%/*}"
  ui_print "- Thấy: $APK ($WPKG)"
  case "$WPKG" in
    ""|"?"|"$PKG"|*[!A-Za-z0-9._]*) ;;
    *) echo "$WPKG" >> "$MODPATH/wingcam_pkgs.txt" ;;
  esac

  case "$APK" in
    /data/*)
      ui_print "! Đây là bản cài thường, module không gỡ được."
      ui_print "!   pm uninstall $WPKG"
      continue ;;
  esac
  case "$ROOT" in
    system|product|system_ext|vendor|odm) ;;
    *) ui_print "! Bỏ qua (thư mục lạ): $DIR"; continue ;;
  esac
  if [ "$PARENT" != "app" ] && [ "$PARENT" != "priv-app" ]; then
    ui_print "! Bỏ qua (APK không nằm trong thư mục riêng): $DIR"
    continue
  fi
  N="$(ls "$DIR"/*.apk 2>/dev/null | wc -l)"
  if [ "$N" -ne 1 ]; then
    ui_print "! Bỏ qua (thư mục có $N file apk): $DIR"
    continue
  fi
  replace_dir "$DIR"
  echo "$DIR $WPKG" >> "$MODPATH/replaced.txt"
  ui_print "- Sẽ ẩn: $DIR"
  REPLACED=$((REPLACED + 1))
done < "$LIST"
rm -f "$LIST"

if [ "$REPLACED" -eq 0 ]; then
  ui_print "! Không gỡ được WingCam. PhotonCamera vẫn được cài."
  ui_print "! Gửi kết quả lệnh này để chỉnh module:"
  ui_print "!   su -c \"pm list packages -f | grep -i cam\""
fi

set_perm_recursive "$MODPATH/system/app/PhotonCamera" 0 0 0755 0644 u:object_r:system_file:s0

if [ -s "$MODPATH/wingcam_pkgs.txt" ]; then
  ui_print "- Sau khi khởi động, module còn chạy: pm uninstall --user 0 (xóa WingCam khỏi máy)."
  ui_print "- Khôi phục: cmd package install-existing --user 0 <tên gói>"
fi
ui_print "- Xong. Khởi động lại máy."
ui_print "- Mở PhotonCamera và cấp quyền Camera, Mic, Vị trí, Ảnh."
