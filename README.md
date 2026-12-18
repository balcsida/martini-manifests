# Manifests for the Nokia Lumia 930 (martini)

**Status: the released builds are made from these manifests and run on a real Lumia 930 (RM-1045).**

- `lineageos-18.1/martini_manifest.xml`: local manifest for LineageOS 18.1.
  Same projects as the Lumia 1520 one
  ([bandit-manifests](https://github.com/lumia-msm8974/bandit-manifests)),
  with the martini device and vendor trees and the `lineage-18.1-martini`
  branch of the kernel shared by the MSM8974 Lumias.
- `lineageos-23.2/`: manifest, patches and a script for the LineageOS 23.2
  (Android 16) port, which is not released. See "LineageOS 23.2" below.

```
repo init -u https://github.com/LineageOS/android.git -b lineage-18.1 --git-lfs --depth=1
mkdir -p .repo/local_manifests
curl -fsSL https://raw.githubusercontent.com/lumia-msm8974/martini-manifests/lineage-18.1/lineageos-18.1/martini_manifest.xml \
  -o .repo/local_manifests/martini.xml
repo sync -c -j8 --no-tags --no-clone-bundle
source build/envsetup.sh && lunch lineage_martini-userdebug
```

The kernel project has the same path (`kernel/nokia/msm8974`) as in the
1520 manifest: use one checkout per device, or switch the branch, rather
than both local manifests in the same tree.

## Framework patches

`lineageos-18.1/patches/` holds the changes to LineageOS projects that have no fork: apply them after
`repo sync`, from a clone of this repository.

```
git clone https://github.com/lumia-msm8974/martini-manifests
(cd frameworks/base && git am ../../martini-manifests/lineageos-18.1/patches/frameworks/base/*.patch)
(cd packages/apps/Camera2 && git am ../../../martini-manifests/lineageos-18.1/patches/packages/apps/Camera2/*.patch)
(cd frameworks/opt/net/wifi && git am ../../../../martini-manifests/lineageos-18.1/patches/frameworks/opt/net/wifi/*.patch)
(cd packages/apps/Updater && git am ../../../martini-manifests/lineageos-18.1/patches/packages/apps/Updater/*.patch)
```

- `frameworks/base/0001`: SystemUI builds one `ThumbnailData` per task snapshot (recents).
- `frameworks/base/0002`: `TextView` reads `ro.config.marquee_fade_scrolling`; the msm8974 common tree sets it
  to `false`, so a scrolling marquee has no fading edges (each one costs the Adreno 330 a framebuffer copy in
  the middle of the frame).
- `frameworks/base/0003`: ActivityManager reads its cached process limit from
  `ro.config.max_cached_processes` (32 when unset); the msm8974 common tree sets 64, so the low memory killer,
  not a count, decides how many background apps stay alive.
- `frameworks/base/0004`: SettingsProvider loads a default for the animator duration scale
  (`def_animator_duration_scale`); the msm8974 common tree overlays it, with the window and transition scales, to
  0.5x for new installations.
- `frameworks/opt/net/wifi/0001`: the network selection gives the connected BSSID 40 more points (10 dB). The
  current network bonus goes to every BSSID of the network, so on a dual band router with a weak 5 GHz signal the
  phone moved between 2.4 and 5 GHz every 20 s while idle (12-15 reassociations in 5 minutes, then 1).
- `frameworks/opt/net/wifi/0002`: 20 more points (5 dB) against a candidate on another band than the connected
  BSSID, 15 dB in all against a band change. On the Lumia 930 the 5 GHz link reads 9 dB below a scan of the same
  access point, so with 10 dB the phone still moved 2.4 -> 5 -> 2.4 GHz now and then; with 15 dB, no move by the
  network selection in 8 minutes with the screen on.
- `packages/apps/Updater/0001`: downloads get a 15 s connect and a 30 s read timeout, and a download that fails
  resumes by itself after 10 s, only on Wi-Fi or Ethernet (up to 5 resumes in a row that get no data, and up to 10
  minutes of waiting for Wi-Fi). Without it a download stalled for good when the router moved the phone to the other
  band, until the user paused and resumed it.
- `packages/apps/Camera2/0001`: back camera video mode in the settings, shown only on martini: Standard, 1080p at
  60 fps, 4K at 30 fps (centre crop).

## LineageOS 23.2

`lineageos-23.2/` is what the LineageOS 23.2 (Android 16) builds for the 930
are made from. LineageOS dropped msm8974 and the 3.4 kernel after 18.1, so
next to the manifest there are patches to the platform itself.

State on 17/12/2026: builds from this tree boot and run on a Lumia 930
(RM-1045), see the device tree for what works. The tree was put together by
hand. A sync from an empty directory with this manifest has not been tried,
and `apply-patches.sh` in this form has only run as a dry run against the
finished tree. The LineageOS manifest was at `34807ee` (2026-12-02) when the
tree was synced on 16/12/2026.

- `martini_manifest.xml`: the Lumia trees (from the `balcsida` forks while
  the 23.2 work is in review), the msm8974 CAF HALs, the SELinux policy for
  the old Qualcomm blobs, `external/libnfc-nxp` for the NFC HAL, PhhIms.
- `apply-patches.sh`: clones three public patch sets at the commits the
  builds were made with, applies them and then `patches/`:
  - [legacy_support_patches](https://github.com/Ultra-Legacy-Hippeastrum/legacy_support_patches)
    (`lineage-23.2`): 36 patches, 4 left out (microG, status bar icons);
  - [Moto-Legacy/patches](https://github.com/Moto-Legacy/patches)
    (`lineage-23.2`, for kernels without eBPF): 49 patches, without its
    kernel patches;
  - the [LG F300 port](https://github.com/lemmsar/lineage-os-23.2-f300):
    44 of its patches (camera2 on a HAL1 camera, msm8974 fixes).
- `reference-patches.txt`: the 129 patches of the three sets as applied in
  the build tree, in order.
- `patches/`: the nine changes of this port that have no fork.

```
repo init -u https://github.com/LineageOS/android.git -b lineage-23.2 --git-lfs --depth=1
git clone -b lineage-23.2 https://github.com/balcsida/martini-manifests
mkdir -p .repo/local_manifests
cp martini-manifests/lineageos-23.2/martini_manifest.xml .repo/local_manifests/martini.xml
repo sync -c -j8 --no-tags --no-clone-bundle
bash martini-manifests/lineageos-23.2/apply-patches.sh
source build/envsetup.sh && lunch lineage_martini-bp4a-userdebug
m bacon
```

The patches go onto a `martini-23.2` branch of each project.
`apply-patches.sh --dry-run` shows what would be applied.

- `build/soong/0001`: takes two hunks of a Moto-Legacy patch back. They made
  the build use `/opt/ninja`, and without a ninja there it stops in the soong
  bootstrap.
- `frameworks/base/0001`: SettingsProvider loads a default for the animator
  duration scale, as on 18.1.
- `frameworks/base/0002`: SystemUI hides the bouncer with `GONE` instead of
  `INVISIBLE`, so the hidden PIN pad is not measured with the shade. On the
  930 that cost 110-120 ms at the start of a shade pull.
- `frameworks/base/0003`: SystemUI sends the navigation bar mode calls to
  the launcher only when there is a taskbar. The 930 runs on its capacitive
  keys and has neither, but every touch on the status bar and every close
  of the shade still made a binder call from the main thread, and one of
  them blocked it for 755 ms.
- `frameworks/base/0004`: PowerManagerService schedules the key light
  timeout again. LineageOS compared it with the timeout of all display
  groups, which is still -1 at that point, so the capacitive keys stayed
  lit until something else updated the power state.
- `hardware/interfaces/0001`: the Wi-Fi HAL keeps the two modes (STA, AP) of
  a chip that changes between them by a firmware mode change. Without it
  Wi-Fi never turned on (WCN3680).
- `packages/modules/Connectivity/0001`: `BpfNetMaps` checks the local network
  maps before it uses them. On a kernel without bpf() they are null, and
  system_server restarted when a package was updated or removed.
- `packages/modules/Nfc/0001`: `NfcService` skips the eUICC update when the
  phone has no card emulation. Without it the NFC app crashes in a loop on a
  reader-only phone.
- `vendor/qcom/opensource/power/0001`: the power HAL loads the perf library
  that `ro.vendor.extension_library` names (`libmartini-perflock.so`).

Credits: LineageOS (msm8974 common, bacon and kernel trees), TheMuppets
(vendor blobs), Markynose/lumia930-linux (Lumia 930 hardware map). See the
device tree README for the full list.
