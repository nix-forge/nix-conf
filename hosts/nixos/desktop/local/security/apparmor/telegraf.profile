# Telegraf host-metrics AppArmor discovery-policy template.
#
# `security/apparmor.nix` replaces @telegrafPackage@ with the evaluated Nix
# package output.  The profile is attached only to the system Telegraf unit;
# it does not apply to other Go applications or to arbitrary Prometheus
# clients.  Telegraf intentionally reads kernel, mount, and disk state, so its
# exact read set is learned under normal desktop use before an enforce policy
# is considered.

include <tunables/global>

# The unit's sandboxing gives Telegraf its own mount namespace, where PID 1's
# notification socket is a disconnected path. AppArmor refuses those even in
# complain mode, so systemd would never see the service become ready.
profile nixos-telegraf @telegrafPackage@/bin/telegraf flags=(attach_disconnected mediate_deleted) {
  include <abstractions/base>

  # Keep the profile through Telegraf's own executable.  The service does not
  # need a permissive transition to a general shell.  Any future helper
  # execution is therefore visible in the complain-mode audit trail.
  @telegrafPackage@/bin/telegraf mrix,

  # Readiness notification, named relative to /run when it is disconnected.
  /{,run/}systemd/notify w,

  # Go's runtime reads its own process statistics every second. Permit only
  # the service account's files so this known read does not flood discovery
  # logs or hide accesses that still need review.
  owner /proc/[0-9]*/stat r,

  # Reviewed host-metric reads recur every collection interval. Keep discovery
  # useful for new accesses without logging the same CPU and disk inventory.
  /proc/{devices,diskstats,loadavg,vmstat} r,
  /proc/1/mountinfo r,
  /run/utmp r,
  /sys/devices/system/cpu/cpu[0-9]*/ r,
  /sys/devices/system/cpu/cpu[0-9]*/topology/ r,
  /sys/devices/system/cpu/cpu[0-9]*/topology/core_cpus_list r,
  /sys/devices/virtual/block/dm-[0-9]*/dm/name r,
  /sys/devices/**/nvme/nvme[0-9]*/nvme[0-9]*n[0-9]*/wwid r,
  /sys/devices/**/block/**/uevent r,
  /run/udev/data/b[0-9]*:[0-9]* r,
}
