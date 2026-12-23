# PhotonCamera replaces WingCam (KernelSU module)

Built by `.github/workflows/build-photon-module.yml` from the PhotonCamera source
(default: `bjzhou/PhotonCamera`, `default` flavor, release build, signed with a key
generated for that build only).

- `system/app/PhotonCamera/PhotonCamera.apk` is installed as a system app.
- `customize.sh` finds WingCam on the phone (`pm list packages -f`, then a folder
  name search) and hides its app folder: a `.replace` marker for magic mount and the
  `trusted.overlay.opaque` attribute (also via `REPLACE`) for overlayfs / meta-overlayfs. Apps outside
  `/system`, `/product`, `/system_ext`, `/vendor`, `/odm` (for example `/data`) are
  only reported, with the `pm uninstall` command to run.
- It does not touch `/vendor` and has nothing to do with the 50MP patch.

Install: flash in KernelSU, reboot, open PhotonCamera and grant permissions.
If PhotonCamera was installed normally before, run `pm uninstall <package>` first
(a data copy with another signature blocks the system copy).

Undo: remove the module and reboot. WingCam comes back. Safe mode: hold Volume Down
during boot.

Notes: the `default` flavor has Tencent Bugly crash reporting and its own update
check; it needs no purchase. This module does not add 50MP capture: the camera HAL
decides which sizes can be captured.

## Full module (HAL patch + app + 50MP switch)

By default the workflow now builds one module, `a05_camera_50mp_photon`:

- the camera HAL patch (`patches/camera_50mp.json`) that adds 8160x6120 JPEG/YUV sizes,
- PhotonCamera as a system app, WingCam hidden (same as above),
- `photon_patches/50mp.patch` applied to the PhotonCamera source: a **"50MP (full resolution)"**
  switch in Settings. When on (Photo mode, RAW off) the still capture uses 8160x6120 and the
  request carries `com.mediatek.control.capture.remosaicenable=1` (still capture only, not preview).
  When off, sizes wider than 5000 px are ignored on MediaTek phones.

With the switch on the still is a single 8160x6120 YUV frame and the capture ImageReader holds 3 buffers
(not 50): 50 x 75 MB is the whole RAM of a 4 GB phone, and with a 5-frame burst lmkd killed every app.

Whether the HAL really remosaics at that size is not verified. Remove the older modules
(`a05_camera_50mp`, `photoncamera_replace_wingcam`) before flashing this one.
