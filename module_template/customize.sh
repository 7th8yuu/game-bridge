#!/system/bin/sh
# Install-time checks for the camera patch module (KernelSU).
# Refuses to install on a different device model, or when /vendor does not
# contain the exact library the patch was built from.

VR="${VENDOR_ROOT:-/vendor}"
MODEL="$(getprop ro.product.model)"
ui_print "- Device model: $MODEL"

if [ -s "$MODPATH/target_models.txt" ] && ! grep -qx "$MODEL" "$MODPATH/target_models.txt"; then
  abort "! Built for: $(tr '\n' ' ' < "$MODPATH/target_models.txt")- not installing."
fi

if [ -s "$MODPATH/expected.sha256" ]; then
  while read -r ORIG PATCHED REL; do
    [ -z "$REL" ] && continue
    CUR="$(sha256sum "$VR/$REL" 2>/dev/null | cut -d' ' -f1)"
    # CUR equals PATCHED when this module is being updated in place.
    if [ "$CUR" != "$ORIG" ] && [ "$CUR" != "$PATCHED" ]; then
      abort "! $REL differs from the ROM build this module was made for. Not installing."
    fi
    ui_print "- Checked: $REL"
  done < "$MODPATH/expected.sha256"
else
  ui_print "- This build contains no patches (nothing will change)."
fi

if [ -d "$MODPATH/system/vendor" ]; then
  for F in $(find "$MODPATH/system/vendor" -type f); do
    REL="${F#$MODPATH/system/vendor/}"
    set_perm "$F" 0 0 0644
    # Keep the SELinux label of the original file.
    chcon --reference="$VR/$REL" "$F" 2>/dev/null
  done
fi
