# Samsung Bluetooth AAC VBR Disable

KernelSU / Magisk module that disables AAC VBR on Samsung OneUI devices by
injecting feature flags into the Bluetooth IOP database.

## How it works

Samsung's Bluetooth stack reads AAC mode flags from its IOP database
(`iop_bt.db`) rather than from a system property.  The module:

1. At install time, copies the ROM's `iop_bt.db` from the Bluetooth APEX and
   adds `AAC_VBR_DISABLED` flags to it.
2. At boot (`post-fs-data.sh`), bind-mounts the patched DB over the APEX
   original, patches the Samsung downloadable overlay
   (`downloadable_bt_temp.db`), and rebuilds the live runtime DB
   (`downloadable_bt.db`).
3. `service.sh` retries the same steps as a fallback in case Bluetooth
   hasn't started yet.

## Requirements

- Samsung OneUI device with a Bluetooth APEX containing `iop_bt.db`
- KernelSU, Magisk, or APatch

## Install

1. Download the latest zip from [Releases](../../releases).
2. Flash it in your root manager.
3. Reboot.

You can also build it yourself with `./build.sh`.

## Verify

After connecting a Bluetooth AAC headset, check logcat:

```sh
adb logcat | grep -iE 'AAC mode|BITRATEMODE|variableBitRate'
```

You should see:

- `AAC mode is CBR`
- `AACENC_BITRATEMODE: 0`
- `variableBitRateEnabled = DISABLED`
