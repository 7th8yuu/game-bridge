#!/usr/bin/env python3
"""Package a PhotonCamera APK into a KernelSU module that replaces WingCam.

The module installs the APK as a system app (system/app/PhotonCamera/) and its
customize.sh hides the WingCam app folder found on the phone.

Usage:
  build_photon_module.py --apk APK --template DIR --out-dir DIR \
      --package com.example.app --version 1.2.3-abc1234 --version-code 123 \
      --source owner/repo@sha
"""
import argparse
import hashlib
import os
import re
import shutil
import sys
import zipfile

MODULE_ID = "photoncamera_replace_wingcam"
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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--apk", required=True)
    ap.add_argument("--template", required=True)
    ap.add_argument("--out-dir", required=True)
    ap.add_argument("--package", required=True)
    ap.add_argument("--version", required=True)
    ap.add_argument("--version-code", required=True, type=int)
    ap.add_argument("--source", required=True)
    args = ap.parse_args()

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

    os.makedirs(args.out_dir, exist_ok=True)
    out = os.path.join(args.out_dir, "%s-%s.zip" % (MODULE_ID, args.version))

    prop = (
        "id=%s\n"
        "name=PhotonCamera thay WingCam\n"
        "version=%s\n"
        "versionCode=%d\n"
        "author=game-bridge\n"
        "description=Cai PhotonCamera lam camera he thong va an WingCam. Nguon: %s\n"
    ) % (MODULE_ID, args.version, args.version_code, args.source)

    info = (
        "source=%s\npackage=%s\napk_sha256=%s\n" % (args.source, args.package, apk_sha)
    )

    with zipfile.ZipFile(out, "w") as z:
        add(z, "module.prop", prop.encode(), 0o644)
        add(z, "package.txt", (args.package + "\n").encode(), 0o644)
        add(z, "build_info.txt", info.encode(), 0o644)
        add(z, "customize.sh", open(script, "rb").read(), 0o755)
        add(z, "system/app/%s/%s" % (APK_DIR, APK_NAME), open(args.apk, "rb").read(), 0o644)

    shutil.copyfile(args.apk, os.path.join(args.out_dir, "PhotonCamera-%s.apk" % args.version))
    print("module: %s (%d bytes)" % (out, os.path.getsize(out)))
    print("apk sha256: " + apk_sha)


if __name__ == "__main__":
    main()
