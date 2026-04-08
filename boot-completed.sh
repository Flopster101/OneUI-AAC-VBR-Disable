#!/system/bin/sh

MODDIR=${0%/*}
. "$MODDIR/lib/common.sh"

sleep 5
log_msg "boot-completed start"

restart_needed=0
if needs_runtime_restart; then
  restart_needed=1
  log_msg "boot-completed detected stale runtime state"
fi

run_apply_cycle || true

if [ "$restart_needed" -eq 1 ]; then
  restart_bluetooth && log_msg "boot-completed restarted Bluetooth"
  sleep 2
  run_apply_cycle || true
fi

log_msg "boot-completed done"
exit 0
