# Patch files

`camera_50mp.json` lists the libraries to patch. Each entry in `libs`:

```json
{
  "path": "lib64/libmtkcam_metastore.so",
  "sha256_original": "<sha256 of the stock file in the ROM>",
  "patches": [
    { "offset": "0x1234", "old": "aabbcc", "new": "ddeeff", "note": "why" }
  ]
}
```

- The build stops if the stock file's SHA-256 or the `old` bytes do not match.
- `old` and `new` must have the same length.
- The module checks the SHA-256 again on the phone before installing.
- `libs` is empty right now, so the module the workflow builds changes nothing.

To undo: remove the module in KernelSU and reboot. If the phone does not boot,
hold Volume Down during boot (KernelSU safe mode) or disable modules from recovery.
