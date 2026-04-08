#!/system/bin/sh

MODDIR=${0%/*}
. "$MODDIR/lib/common.sh"

log_msg "service start"

for _ in 1 2 3 4 5 6 7 8 9 10 \
         11 12 13 14 15 16 17 18 19 20 \
         21 22 23 24 25 26 27 28 29 30; do
  restart_needed=0

  if needs_runtime_restart; then
    restart_needed=1
    log_msg "service detected stale runtime state"
  fi

  run_apply_cycle || true

  if [ "$restart_needed" -eq 1 ]; then
    restart_bluetooth && log_msg "service restarted Bluetooth"
    sleep 2
    run_apply_cycle || true
  fi

  if runtime_state_ready; then
    if bluetooth_running || [ -f "$TEMP_DB" ] || [ -f "$LIVE_DB" ]; then
      log_msg "service done"
      exit 0
    fi
  fi

  sleep 2
done

log_msg "service timeout"
exit 0
