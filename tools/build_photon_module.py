#!/usr/bin/env python3
"""Package a PhotonCamera APK into a KernelSU module that replaces WingCam.

The module installs the APK as a system app (system/app/PhotonCamera/) and its
customize.sh hides the WingCam app folder found on the phone.

With --hal-zip (a zip made by tools/build_module.py) the camera HAL patch is
merged into the same module, so one flash gives both the 50MP sizes and the app.

Usage:
  build_photon_module.py --apk APK --template DIR --out-dir DIR \
      --package com.example.app --version 1.2.3-abc1234 --version-code 123 \
      --source owner/repo@sha [--hal-zip ZIP --hal-template DIR]
"""
import argparse
import hashlib
import os
import re
import shutil
import sys
import zipfile

MODULE_ID = "photoncamera_replace_wingcam"
FULL_MODULE_ID = "a05_camera_50mp_photon"
APK_DIR = "PhotonCamera"
APK_NAME = "PhotonCamera.apk"
SIG_BLOCK_MAGIC = b"APK Sig Block 42"
FIXED_TIME = (2009, 1, 1, 0, 0, 0)


def fail(msg):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(1)


def check_apk(path):
    data = open(path, "rb").read()
    if SIG_BLOCK_MAGIC not in data:
        fail("APK has no v2+ signing block (unsigned?)")
    try:
        z = zipfile.ZipFile(path)
    except zipfile.BadZipFile:
        fail("not a zip/apk")
    names = set(z.namelist())
    for need in ("AndroidManifest.xml", "classes.dex"):
        if need not in names:
            fail("APK is missing " + need)
    libs = [n for n in names if n.startswith("lib/")]
    if not any(n.startswith("lib/arm64-v8a/") for n in libs):
        fail("APK has no lib/arm64-v8a native libraries")
    other = sorted({n.split("/")[1] for n in libs if n.count("/") >= 2} - {"arm64-v8a"})
    if other:
        print("note: APK also has libs for: " + ", ".join(other))
    return hashlib.sha256(data).hexdigest()


def add(z, arcname, data, mode):
    info = zipfile.ZipInfo(arcname, FIXED_TIME)
    info.compress_type = zipfile.ZIP_DEFLATED
    info.external_attr = (0o100000 | mode) << 16
    z.writestr(info, data)


def read_hal_zip(path):
    """Return {arcname: bytes} for the files of a HAL patch module that we merge."""
    try:
        z = zipfile.ZipFile(path)
    except zipfile.BadZipFile:
        fail("--hal-zip is not a zip")
    out = {}
    for name in z.namelist():
        if name.endswith("/"):
            continue
        norm = os.path.normpath(name).replace(os.sep, "/")
        if norm != name or name.startswith("/") or name.startswith(".."):
            fail("unsafe path in HAL zip: %r" % name)
        if name.startswith("system/vendor/") or name in ("expected.sha256", "target_models.txt"):
            out[name] = z.read(name)
    libs = [n for n in out if n.startswith("system/vendor/")]
    if not libs:
        fail("HAL zip has no system/vendor files (empty patch?)")
    if "expected.sha256" not in out:
        fail("HAL zip has no expected.sha256")
    print("HAL files merged: " + ", ".join(sorted(libs)))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apk", required=True)
    ap.add_argument("--template", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--package", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--version-code", required=True, type=int)
    ap.add_argument("--source", required=True)
    ap.add_argument("--hal-zip")
    ap.add_argument("--hal-template", help="folder with the HAL module's customize.sh")
    args = ap.parse_args()
    if bool(args.hal_zip) != bool(args.hal_template):
        fail("--hal-zip and --hal-template go together")

    if not re.fullmatch(r"[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+", args.package):
        fail("bad package name: %r" % args.package)
    if not re.fullmatch(r"[A-Za-z0-9._+-]+", args.version):
        fail("bad version: %r" % args.version)
    if not re.fullmatch(r"[A-Za-z0-9._/@-]+", args.source):
        fail("bad source: %r" % args.source)

    apk_sha = check_apk(args.apk)
    script = os.path.join(args.template, "customize.sh")
    if not os.path.isfile(script):
        fail("template has no customize.sh")

    hal = read_hal_zip(args.hal_zip) if args.hal_zip else None
    install_script = open(script, "rb").read()
    module_id, module_name, what = MODULE_ID, "PhotonCamera thay WingCam", "Cai PhotonCamera lam camera he thong va an WingCam."
    if hal is not None:
        hal_script = os.path.join(args.hal_template, "customize.sh")
        if not os.path.isfile(hal_script):
            fail("HAL template has no customize.sh")
        module_id = FULL_MODULE_ID
        module_name = "A05 camera 50MP + PhotonCamera"
        what = "Va HAL camera (them size 8160x6120) + PhotonCamera lam camera he thong, an WingCam."
        warn = (
            b'\n[ -d /data/adb/modules/a05_camera_50mp ] && ui_print "! Module a05_camera_50mp cu van con: go no di (module nay da gom ban va HAL)."\n'
            b'[ -d /data/adb/modules/photoncamera_replace_wingcam ] && ui_print "! Module photoncamera_replace_wingcam cu van con: go no di."\n'
        )
        # HAL checks first (it may abort on another model or ROM build), then the app part.
        install_script = open(hal_script, "rb").read() + warn + b"\n" + install_script

    os.makedirs(args.out_dir, exist_ok=True)
    out = os.path.join(args.out_dir, "%s-%s.zip" % (module_id, args.version))

    prop = (
        "id=%s\n"
        "name=%s\n"
        "version=%s\n"
        "versionCode=%d\n"
        "author=game-bridge\n"
        "description=%s Nguon: %s\n"
    ) % (module_id, module_name, args.version, args.version_code, what, args.source)

    info = (
        "source=%s\npackage=%s\napk_sha256=%s\n" % (args.source, args.package, apk_sha)
    )

    with zipfile.ZipFile(out, "w") as z:
        add(z, "module.prop", prop.encode(), 0o644)
        add(z, "package.txt", (args.package + "\n").encode(), 0o644)
        add(z, "build_info.txt", info.encode(), 0o644)
        add(z, "customize.sh", install_script, 0o755)
        for extra in ("service.sh", "uninstall.sh"):
            extra_path = os.path.join(args.template, extra)
            if os.path.isfile(extra_path):
                add(z, extra, open(extra_path, "rb").read(), 0o755)
        if hal is not None:
            for name in sorted(hal):
                add(z, name, hal[name], 0o644)
        add(z, "system/app/%s/%s" % (APK_DIR, APK_NAME), open(args.apk, "rb").read(), 0o644)

    shutil.copyfile(args.apk, os.path.join(args.out_dir, "PhotonCamera-%s.apk" % args.version))
    print("module: %s (%d bytes)" % (out, os.path.getsize(out)))
    print("apk sha256: " + apk_sha)


if __name__ == "__main__":
    main()
