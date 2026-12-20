#!/usr/bin/env python3
"""Build a KernelSU module that overlays patched /vendor libraries.

Reads patches/*.json, takes the original libraries from an extracted vendor
tree, checks each one against its SHA-256, checks the bytes about to be
changed, applies the byte patches and writes the module zip.

Nothing is patched unless the library and the old bytes match exactly, so a
different ROM build fails here instead of producing a module that breaks boot.

Usage:
  build_module.py --vendor-dir DIR --patches FILE --template DIR --out-dir DIR
"""
import argparse
import hashlib
import json
import os
import shutil
import sys
import zipfile


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def fail(msg):
    print("ERROR: " + msg, file=sys.stderr)
    sys.exit(1)


def safe_rel(path):
    norm = os.path.normpath(path)
    if os.path.isabs(norm) or norm.startswith(".."):
        fail("unsafe library path: %r" % path)
    return norm


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--vendor-dir", required=True)
    ap.add_argument("--patches", required=True)
    ap.add_argument("--template", required=True)
    ap.add_argument("--out-dir", required=True)
    args = ap.parse_args()

    cfg = json.load(open(args.patches))
    mod = cfg["module"]
    libs = cfg.get("libs", [])

    work = os.path.join(args.out_dir, "module")
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)

    manifest = []
    for lib in libs:
        rel = safe_rel(lib["path"])
        src = os.path.join(args.vendor_dir, rel)
        if not os.path.isfile(src):
            fail("%s not found in the vendor image" % rel)
        data = bytearray(open(src, "rb").read())
        orig = sha256(data)
        if orig != lib["sha256_original"].lower():
            fail("%s: SHA-256 is %s, patch expects %s (different ROM build?)"
                 % (rel, orig, lib["sha256_original"]))
        for p in lib["patches"]:
            off = int(p["offset"], 0) if isinstance(p["offset"], str) else p["offset"]
            old, new = bytes.fromhex(p["old"]), bytes.fromhex(p["new"])
            if len(old) != len(new):
                fail("%s @0x%x: old/new lengths differ" % (rel, off))
            if bytes(data[off:off + len(old)]) != old:
                fail("%s @0x%x: bytes in the image do not match 'old'" % (rel, off))
            data[off:off + len(new)] = new
            print("patched %s @0x%x (%d bytes) %s" % (rel, off, len(new), p.get("note", "")))
        dst = os.path.join(work, "system", "vendor", rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        open(dst, "wb").write(data)
        manifest.append((orig, sha256(data), rel.replace(os.sep, "/")))

    empty = not manifest
    desc = mod.get("description", "")
    if empty:
        desc = "[EMPTY - no patches defined, does nothing] " + desc
    prop = {
        "id": mod["id"],
        "name": mod["name"],
        "version": mod["version"],
        "versionCode": str(mod.get("versionCode", 1)),
        "author": mod.get("author", "unknown"),
        "description": desc,
    }
    with open(os.path.join(work, "module.prop"), "w", newline="\n") as f:
        for k, v in prop.items():
            f.write("%s=%s\n" % (k, v.replace("\n", " ")))
    with open(os.path.join(work, "expected.sha256"), "w", newline="\n") as f:
        for orig, patched, rel in manifest:
            f.write("%s %s %s\n" % (orig, patched, rel))
    with open(os.path.join(work, "target_models.txt"), "w", newline="\n") as f:
        for m in cfg.get("target_models", []):
            f.write(m + "\n")
    shutil.copyfile(os.path.join(args.template, "customize.sh"),
                    os.path.join(work, "customize.sh"))

    zip_path = os.path.join(args.out_dir, "%s-%s.zip" % (mod["id"], mod["version"]))
    files = []
    for root, _, names in os.walk(work):
        for n in names:
            full = os.path.join(root, n)
            files.append((os.path.relpath(full, work).replace(os.sep, "/"), full))
    with zipfile.ZipFile(zip_path, "w", zipfile.ZIP_DEFLATED) as z:
        for arc, full in sorted(files):
            info = zipfile.ZipInfo(arc, (2009, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, open(full, "rb").read())
    print("built %s (%d libraries patched)" % (zip_path, len(manifest)))
    if empty:
        print("::warning::patches file lists no libraries, so the module changes nothing")


if __name__ == "__main__":
    main()
