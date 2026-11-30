# Aperture

## `0001-allow-limiting-sd-hd-video-preview.patch`

Allow a device overlay to select camera IDs that require specific preview sizes
in SD and HD video. For SD, try the 720×480 preview first to match the encoder's
3:2 aspect ratio. Offer 1280×720 as a fallback if CameraX cannot use 720×480.
For HD, prefer 1280×720 and retain the 1280×720 size limit. Apply the selector
before binding the use cases and clear it for other cameras and modes. The
device list is empty by default. Preview fitting, video quality and
stabilization settings retain their existing behavior.

The 2026-11-29 capture showed a 1440×1080 preview alongside a 1280×720 video
stream and repeated CPP/SMMU faults. The 2026-11-30 camera service dump captured
a stalled 1440×1080 preview alongside a 720×480 encoder surface. Camera 0
advertises 720×480 and 1280×720 as supported output sizes. An earlier probe
produced preview frames with 1280×720 in SD mode, but its video output used a
SurfaceTexture rather than the encoder. This change avoids the observed
1440×1080 preview in both modes. The invalid CPP address and the results with
the packaged SD change still need investigation.

From the project root, apply the app and device patches to their respective
repositories in a checkout without these changes:

```sh
git -C src/packages/apps/Aperture apply < patches/packages/apps/Aperture/0001-allow-limiting-sd-hd-video-preview.patch
git -C src/device/oneplus/dumpling apply < patches/device/oneplus/dumpling/0003-limit-main-camera-sd-hd-video-preview.patch
```

Aperture base revision: `ffb5dc66806182415dae582adee639f4398a313c`.
