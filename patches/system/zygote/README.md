# Native Zygote capability limits

## `0001-limit-capability-bounding-set-to-running-kernel.patch`

Native Zygote checks each capability excluded from a child's bounding set
before dropping it. Android's headers define capability numbers that the
Dumpling 4.14 kernel does not recognize. The kernel returns `EINVAL` for
those numbers, which aborts child specialization before the UID change.

Use the exclusive capability limit that libcap detects on the running
kernel to skip unsupported numbers. Checks and drops for supported
capabilities retain their existing error handling.
