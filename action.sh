#!/system/bin/sh

MODDIR=${0%/*}
. "$MODDIR/lib/common.sh"

echo "Reapplying Samsung AAC VBR disable patch..."
log_msg "action start"

run_apply_cycle || true

if bluetooth_running; then
  if restart_bluetooth; then
    echo "Bluetooth restarted."
    log_msg "action restarted Bluetooth"
    sleep 2
    run_apply_cycle || true
  else
    echo "Bluetooth restart failed."
    log_msg "action failed to restart Bluetooth"
  fi
else
  echo "Bluetooth was not running."
fi

if runtime_state_ready; then
  echo "AAC VBR disable is applied."
  log_msg "action done"
else
  echo "Patch attempted, but verification did not fully pass. See $LOG_FILE"
  log_msg "action done with incomplete verification"
fi

exit 0
