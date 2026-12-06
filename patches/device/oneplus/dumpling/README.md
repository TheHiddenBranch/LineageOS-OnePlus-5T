# OnePlus 5T device tree

## `0001-place-alert-slider-dialog-on-left.patch`

KeyHandler defaults to a right-hand slider, while the OnePlus 5T switch is on the
left. Override `alert_slider_dialog_left` to place and orient the mode dialog on
the physical switch's side. Set the middle-position anchor to 11.5% of the
display height in portrait, accounting for the existing 48dp upward/downward
state offsets. Retain the 25% anchor in landscape to leave room for the wider
dialog and its 116dp horizontal state offsets.

## `0002-enable-background-blur.patch`

Advertise blur support to SurfaceFlinger and enable notification shade,
lockscreen, and additional SystemUI blur flags for Dumpling's `cp2a` release.
Reference the aconfig value set by its fully qualified Soong name so declarations
in other namespaces can resolve it without importing the device namespace.
Keep the standard enabled blur default and the existing “Reduce blur effects”
toggle under Accessibility → Color and motion.
Other device release configurations are unchanged.

## `0003-limit-main-camera-sd-hd-video-preview.patch`

Enable Aperture's SD and HD preview limits on the main rear camera (ID `0`).
The camera showed CPP/SMMU faults with a 1440×1080 preview and either a 720×480
or 1280×720 video stream. Use the preview limit with either stabilization
setting. Requires Aperture patch
`patches/packages/apps/Aperture/0001-allow-limiting-sd-hd-video-preview.patch`.
Device tree base revision: `673c6b5b76d5d4806759014efb2e9ec8704022da`.

## `0004-add-recovery-readable-boot-logging.patch`

When `DUMPLING_BOOT_LOGGING` is enabled for a `userdebug` or `eng` build, start a
`logcat` writer after `/cache` is mounted and stop it after `sys.boot_completed`.
Append and rotate logs under `/cache/bootlogs` so startup logs survive reboots and
remain on the unencrypted partition available to recovery. Run the writer in the
existing `logpersist` domain and label only its directory as `misc_logd_file`; allow
traversal of the cache root without broadening access to other cache files.
