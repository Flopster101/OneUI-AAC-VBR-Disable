#!/system/bin/sh
# Samsung AAC VBR Disable – late service fallback
# Only runs if Bluetooth hasn't started yet; retries the same patching
# that post-fs-data.sh already attempted.

MODDIR=${0%/*}
MOD_DB="$MODDIR/system/etc/bluetooth/iop_bt.db"
GEN_DB=/data/local/tmp/samsung_aac_vbr_disable.iop_bt.db
TEMP_DB=/data/misc/bluedroid/downloadable_bt_temp.db
LIVE_DB=/data/misc/bluedroid/downloadable_bt.db

VBR_FLAG='Downloadable_FeatureChecker KEY_NAME="AAC_VBR_DISABLED"'
ALF_FLAG='Downloadable_FeatureChecker KEY_NAME="AAC_WITH_ALF_DISABLED"'
BASE_VBR='FeatureChecker KEY_NAME="AAC_VBR_DISABLED"'
BASE_ALF='FeatureChecker KEY_NAME="AAC_WITH_ALF_DISABLED"'

ACTIVE_SRC=

# --- helpers (shared with post-fs-data.sh) ----------------------------------

find_apex_db() {
  for f in \
    /apex/com.android.bt/etc/bluetooth/iop_bt.db \
    /apex/com.android.btservices/etc/bluetooth/iop_bt.db
  do
    [ -f "$f" ] && { echo "$f"; return 0; }
  done
  return 1
}

remove_line() {
  [ -f "$2" ] || return 1
  grep -qxF "$1" "$2" 2>/dev/null || return 0
  local tmp="$2.tmp"
  grep -vxF "$1" "$2" > "$tmp" 2>/dev/null && cat "$tmp" > "$2"
  rm -f "$tmp"
}

inject_vbr_flags() {
  local db="$1" tmp="$1.tmp"
  [ -f "$db" ] || return 1
  awk -v bv="$BASE_VBR" -v dv="$VBR_FLAG" '
    BEGIN { done_ = 0 }
    { print }
    !done_ && $0 == "FeatureChecker KEY_NAME=\"dummy\"" { print bv; print dv; done_ = 1 }
    END { if (!done_) { print ""; print bv; print dv } }
  ' "$db" > "$tmp" 2>/dev/null && cat "$tmp" > "$db"
  rm -f "$tmp"
}

ensure_line() {
  [ -f "$2" ] || return 1
  grep -qxF "$1" "$2" 2>/dev/null || printf '\n%s\n' "$1" >> "$2"
}

apply_sepolicy() {
  local tmp=/data/local/tmp/samsung_aac_vbr_disable.te
  printf '%s\n%s\n' \
    'allow su bluetooth_data_file:dir { getattr search open read write add_name remove_name };' \
    'allow su bluetooth_data_file:file { getattr open read write append create unlink rename setattr };' \
    > "$tmp" 2>/dev/null || return 1

  if command -v ksud >/dev/null 2>&1; then
    ksud sepolicy apply "$tmp" >/dev/null 2>&1
  elif command -v magiskpolicy >/dev/null 2>&1; then
    magiskpolicy --live --apply "$tmp" >/dev/null 2>&1
  elif [ -x /data/adb/magisk/magiskpolicy ]; then
    /data/adb/magisk/magiskpolicy --live --apply "$tmp" >/dev/null 2>&1
  fi
  rm -f "$tmp"
}

prepare_base() {
  if [ -f "$MOD_DB" ] \
     && [ "$(wc -c < "$MOD_DB" 2>/dev/null)" -gt 1024 ] \
     && grep -qxF "$VBR_FLAG" "$MOD_DB" 2>/dev/null
  then
    ACTIVE_SRC="$MOD_DB"
    return 0
  fi

  local src
  src="$(find_apex_db)" || return 1
  cp "$src" "$GEN_DB" 2>/dev/null || return 1

  remove_line "$BASE_ALF" "$GEN_DB"
  remove_line "$ALF_FLAG" "$GEN_DB"
  remove_line "$BASE_VBR" "$GEN_DB"
  remove_line "$VBR_FLAG" "$GEN_DB"
  inject_vbr_flags "$GEN_DB" || return 1

  ACTIVE_SRC="$GEN_DB"
}

apply_bind() {
  local target
  target="$(find_apex_db)" || return 1
  [ -n "$ACTIVE_SRC" ] && [ -f "$ACTIVE_SRC" ] || return 1
  mount -o bind "$ACTIVE_SRC" "$target" 2>/dev/null
}

patch_temp_db() {
  [ -f "$TEMP_DB" ] || return 0
  remove_line "$ALF_FLAG" "$TEMP_DB"
  ensure_line "$VBR_FLAG" "$TEMP_DB"
}

rebuild_live_db() {
  [ -n "$ACTIVE_SRC" ] && [ -f "$ACTIVE_SRC" ] || return 1
  local tmp=/data/local/tmp/samsung_aac_vbr_disable.live
  rm -f "$tmp"

  if [ -f "$TEMP_DB" ]; then
    local base=/data/local/tmp/samsung_aac_vbr_disable.base
    cp "$ACTIVE_SRC" "$base" 2>/dev/null || return 1
    remove_line "$VBR_FLAG" "$base"
    cat "$base" "$TEMP_DB" > "$tmp" 2>/dev/null
    rm -f "$base"
  else
    cp "$ACTIVE_SRC" "$tmp" 2>/dev/null
  fi

  [ -s "$tmp" ] || { rm -f "$tmp"; return 1; }

  chown bluetooth:bluetooth "$tmp" 2>/dev/null
  chmod 660 "$tmp" 2>/dev/null
  mv "$tmp" "$LIVE_DB" 2>/dev/null || { rm -f "$tmp"; return 1; }
  restorecon "$LIVE_DB" 2>/dev/null \
    || chcon u:object_r:bluetooth_data_file:s0 "$LIVE_DB" 2>/dev/null
}

# --- main -------------------------------------------------------------------

# If Bluetooth is already running, post-fs-data.sh did its job.
pidof com.android.bluetooth >/dev/null 2>&1 && exit 0

# Short retry window in case post-fs-data ran too early.
for _ in 1 2 3 4 5; do
  apply_sepolicy
  prepare_base
  apply_bind
  patch_temp_db
  rebuild_live_db

  pidof com.android.bluetooth >/dev/null 2>&1 && break
  sleep 1
done

exit 0
