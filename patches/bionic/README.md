The OnePlus MSM8998 4.14 kernel lacks `close_range()`. When `netd` starts
`dnsmasq` for tethering, Bionic calls `close_range()` with
`CLOSE_RANGE_CLOEXEC` and the child exits before `execve()` on `ENOSYS`.

Bionic uses `/proc/self/fd` to mark open descriptors above standard error
with `FD_CLOEXEC` when the kernel lacks the syscall or its `CLOSE_RANGE_CLOEXEC`
flag. This also covers descriptors that were opened before `RLIMIT_NOFILE`
was lowered. The fallback runs before the spawn file actions, so `netd` can
still pass the tethering control pipe as standard input. It uses syscall
wrappers and stack storage for directory enumeration to avoid allocation and
file descriptor tracking callbacks in the `vfork()` child. If enumeration
fails, the child exits to avoid leaking inherited descriptors.
