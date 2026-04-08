#!/system/bin/sh

MODDIR=${0%/*}
. "$MODDIR/lib/common.sh"

log_msg "post-fs-data start"
run_apply_cycle || true
log_msg "post-fs-data done"

exit 0
