#!/usr/bin/env python3
"""Generate patches/camera_50mp.json for libmtkcam_metastore.so (MediaTek camera HAL).

What it changes (experimental, see patches/README.md):
  1. In the static metadata of the single-camera 50MP rear sensors (S5K JN1 and
     Hi5021Q, DC and TRULY modules) the stream-config candidate table has two
     3264x2448 entries (JPEG and YUV_420_888). They are rewritten to 8160x6120.
     Only `mov wN, #imm` instructions that define exactly one table value are touched.
  2. The code that drops candidates larger than the sensor active array
     (4080x3072) is given a bound of 8160x6144 so the new entries survive.

Every instruction is decoded from the raw bytes and checked before it is patched.
Needs llvm-objdump, llvm-nm and readelf.

Usage: gen_camera_patches.py VENDOR_DIR OUT_JSON
"""
import hashlib
import json
import os
import re
import struct
import subprocess
import sys

LIB = "lib64/libmtkcam_metastore.so"
PREFIX = "constructCustStaticMetadata_PLATFORM_PROJECT_SENSOR_DRVNAME_"
SENSORS = [
    "N28S5KJN1REARDC_MIPI_RAW",
    "N28S5KJN1REARTRULY_MIPI_RAW",
    "N28HI5021QREARDC_MIPI_RAW",
    "N28HI5021QREARTRULY_MIPI_RAW",
]
BUILDER_SYM = "_ZN7android18NSMetadataProvider16MetadataProvider34updateUsrManualStreamConfigurationEv"
BUILDER_OFFSET = 0x620       # second stream-config builder starts here (no symbol of its own)
OLD_SIZE = (3264, 2448)
NEW_SIZE = (8160, 6120)
BOUND = (8160, 6144)         # bound used by the active-array filter
TAG_CANDIDATES = 0xD001C     # scaler stream configs with durations (format,w,h,dir,minDur,stall)


def run(*cmd):
    return subprocess.run(cmd, capture_output=True, text=True, check=True).stdout


def norm(r):
    return "x" + r[1:] if r and r[0] in "wx" and r[1:].isdigit() else r


def table_entries(lib, sym):
    """Return [(fmt, w, h, w_defs, h_defs)] for tag 0xd001c, defs = instruction addresses."""
    asm = run("llvm-objdump", "-d", "--no-show-raw-insn", "--disassemble-symbols=" + sym, lib)
    regs, entries, cur, spval, spdef = {}, [], None, None, []
    for ln in asm.split("\n"):
        m = re.match(r"\s*([0-9a-f]+):\s+(\S+)\s*(.*)", ln)
        if not m:
            continue
        addr, op, rest = int(m.group(1), 16), m.group(2), m.group(3).split("//")[0].strip()
        a = [x.strip() for x in rest.split(",")]
        if op == "mov" and len(a) == 2:
            d, s = a
            if s.startswith("#"):
                regs[norm(d)] = (int(s[1:], 0) & 0xFFFFFFFFFFFFFFFF, [addr])
            elif s in ("wzr", "xzr"):
                regs[norm(d)] = (0, [addr])
            elif norm(s) in regs:
                regs[norm(d)] = regs[norm(s)]
            else:
                regs.pop(norm(d), None)
        elif op == "movk":
            mm = re.match(r"(\w+), #(0x[0-9a-f]+|\d+)(?:, lsl #(\d+))?", rest)
            if mm and norm(mm.group(1)) in regs:
                v, dl = regs[norm(mm.group(1))]
                sh, imm = int(mm.group(3) or 0), int(mm.group(2), 0)
                regs[norm(mm.group(1))] = ((v & ~(0xFFFF << sh)) | (imm << sh), dl + [addr])
        elif op in ("str", "stur"):
            mm = re.match(r"(\w+), \[sp, #(0x[0-9a-f]+)\]", rest)
            if mm and mm.group(2) == "0x10":
                r = mm.group(1)
                if r in ("wzr", "xzr"):
                    spval, spdef = 0, [addr]
                elif norm(r) in regs:
                    spval, spdef = regs[norm(r)][0], regs[norm(r)][1] + [addr]
                else:
                    spval, spdef = None, [addr]
        elif op == "bl":
            if "IEntryC1Ej" in rest:
                t = regs.get("x1")
                cur = {"tag": t[0] if t else None, "vals": []}
                entries.append(cur)
            elif "push_back" in rest and cur is not None:
                cur["vals"].append((spval, spdef))
        elif op in ("add", "sub") and a and norm(a[0]) not in ("x0", "x1", "x2", "x3", "x4"):
            regs.pop(norm(a[0]), None)
    rows = []
    for e in entries:
        if e["tag"] != TAG_CANDIDATES:
            continue
        v = e["vals"]
        if len(v) % 6:
            raise SystemExit("%s: table length %d is not a multiple of 6" % (sym, len(v)))
        for i in range(0, len(v), 6):
            t = v[i:i + 6]
            rows.append((t[0][0], t[1][0], t[2][0], t[1][1], t[2][1]))
    return rows


def main():
    vendor, out_json = sys.argv[1], sys.argv[2]
    lib = os.path.join(vendor, LIB)
    data = open(lib, "rb").read()
    digest = hashlib.sha256(data).hexdigest()

    # vaddr -> file offset
    loads = []
    for ln in run("readelf", "-lW", lib).split("\n"):
        m = re.match(r"\s*LOAD\s+(0x[0-9a-f]+)\s+(0x[0-9a-f]+)\s+\S+\s+(0x[0-9a-f]+)", ln)
        if m:
            loads.append((int(m.group(2), 16), int(m.group(1), 16), int(m.group(3), 16)))

    def foff(va):
        for v, o, sz in loads:
            if v <= va < v + sz:
                return o + (va - v)
        raise SystemExit("address 0x%x not in a LOAD segment" % va)

    def word_at(va):
        o = foff(va)
        return struct.unpack("<I", data[o:o + 4])[0], o

    patches = []

    def movz_patch(va, old_imm, new_imm, note):
        word, off = word_at(va)
        if word & 0xFFE00000 != 0x52800000:
            raise SystemExit("0x%x: not a 32-bit MOVZ (0x%08x)" % (va, word))
        if (word >> 5) & 0xFFFF != old_imm:
            raise SystemExit("0x%x: immediate is %d, expected %d" % (va, (word >> 5) & 0xFFFF, old_imm))
        new = (word & ~(0xFFFF << 5)) | (new_imm << 5)
        patches.append({"offset": hex(off), "old": struct.pack("<I", word).hex(),
                        "new": struct.pack("<I", new).hex(), "note": note})

    for sensor in SENSORS:
        sym = PREFIX + sensor
        rows = table_entries(lib, sym)
        use = {}
        for idx, (fmt, w, h, wd, hd) in enumerate(rows):
            for d in wd[:1] + hd[:1]:
                use.setdefault(d, set()).add(idx)
        hits = [i for i, r in enumerate(rows) if (r[1], r[2]) == OLD_SIZE]
        if sorted(r[0] for r in (rows[i] for i in hits)) != [33, 35]:
            raise SystemExit("%s: expected one JPEG and one YUV %dx%d entry, got %s"
                             % (sensor, OLD_SIZE[0], OLD_SIZE[1], [rows[i][0] for i in hits]))
        for i in hits:
            fmt, w, h, wd, hd = rows[i]
            for what, defs, old, new in (("width", wd, OLD_SIZE[0], NEW_SIZE[0]),
                                         ("height", hd, OLD_SIZE[1], NEW_SIZE[1])):
                if len(defs) != 2 or use[defs[0]] != {i}:
                    raise SystemExit("%s entry %d: %s is not defined by a private mov" % (sensor, i, what))
                movz_patch(defs[0], old, new, "%s fmt %d %s %d->%d" % (sensor, fmt, what, old, new))

    # Active-array filter bound in the second stream-config builder.
    start = None
    for ln in run("llvm-nm", "-D", "--defined-only", lib).split("\n"):
        p = ln.split()
        if len(p) == 3 and p[2] == BUILDER_SYM:
            start = int(p[0], 16)
    if start is None:
        raise SystemExit("builder symbol not found")
    base = start + BUILDER_OFFSET
    sxtw_x11_w2, sxtw_x10_w3 = 0x93407C4B, 0x93407C6A
    for rd, old_word, val in ((11, sxtw_x11_w2, BOUND[0]), (10, sxtw_x10_w3, BOUND[1])):
        found = [base + 4 * k for k in range(0, 0x80 // 4) if word_at(base + 4 * k)[0] == old_word]
        if len(found) != 1:
            raise SystemExit("filter bound: expected one 0x%08x near builder, found %d" % (old_word, len(found)))
        _, off = word_at(found[0])
        new = 0x52800000 | (val << 5) | rd
        patches.append({"offset": hex(off), "old": struct.pack("<I", old_word).hex(),
                        "new": struct.pack("<I", new).hex(),
                        "note": "active-array filter bound x%d = %d" % (rd, val)})

    patches.sort(key=lambda p: int(p["offset"], 16))
    cfg = {
        "module": {
            "id": "a05_camera_50mp",
            "name": "A05 camera 50MP (experimental)",
            "version": "0.1.0",
            "versionCode": 2,
            "author": "7th8yuu",
            "description": "EXPERIMENTAL: advertises 8160x6120 JPEG/YUV for the 50MP rear camera. Remove the module to restore stock.",
        },
        "target_models": ["SM-A055F"],
        "libs": [{"path": LIB, "sha256_original": digest, "patches": patches}],
    }
    json.dump(cfg, open(out_json, "w"), indent=2)
    open(out_json, "a").write("\n")
    print("%d patches for %s (sha256 %s)" % (len(patches), LIB, digest[:16]))
    for p in patches:
        print("  %s %s -> %s  %s" % (p["offset"], p["old"], p["new"], p["note"]))


if __name__ == "__main__":
    main()
