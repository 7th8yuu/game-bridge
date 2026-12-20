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
