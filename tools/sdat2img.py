#!/usr/bin/env python3
"""Rebuild a partition image from an Android block-based OTA (transfer.list + new.dat).

Only full OTAs are supported (commands: new, zero, erase). Incremental OTAs
(move, bsdiff, imgdiff, stash...) are refused.

Usage: sdat2img.py TRANSFER_LIST NEW_DAT OUT_IMG
"""
import sys

BLOCK = 4096


def parse_ranges(arg):
    nums = [int(x) for x in arg.split(",")]
    count = nums[0]
    if count % 2 or len(nums) != count + 1:
        raise SystemExit("bad range set: %r" % arg)
    return [(nums[i], nums[i + 1]) for i in range(1, count + 1, 2)]


def main():
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    transfer_list, new_dat, out_img = sys.argv[1:]
    lines = open(transfer_list).read().split("\n")
    version = int(lines[0])
    total_blocks = int(lines[1])
    first_cmd = 4 if version >= 2 else 2
    written = 0
    with open(new_dat, "rb") as dat, open(out_img, "wb") as out:
        out.truncate(total_blocks * BLOCK)
        for line in lines[first_cmd:]:
            if not line.strip():
                continue
            name, arg = line.split(" ", 1)
            if name == "new":
                for begin, end in parse_ranges(arg):
                    size = (end - begin) * BLOCK
                    chunk = dat.read(size)
                    if len(chunk) != size:
                        raise SystemExit("new.dat is shorter than transfer.list says")
                    out.seek(begin * BLOCK)
                    out.write(chunk)
                    written += end - begin
            elif name in ("zero", "erase"):
                continue  # file is already zero-filled (sparse)
            else:
                raise SystemExit("unsupported command %r: incremental OTA?" % name)
        if dat.read(1):
            raise SystemExit("new.dat has unused trailing data")
    print("wrote %d of %d blocks -> %s" % (written, total_blocks, out_img))


if __name__ == "__main__":
    main()
