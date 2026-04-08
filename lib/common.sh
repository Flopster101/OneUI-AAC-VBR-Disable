#!/system/bin/sh

MODDIR=${MODDIR:-${0%/*}}

MOD_DB="$MODDIR/system/etc/bluetooth/iop_bt.db"
GEN_DB=/data/local/tmp/samsung_aac_vbr_disable.iop_bt.db
TEMP_DB=/data/misc/bluedroid/downloadable_bt_temp.db
LIVE_DB=/data/misc/bluedroid/downloadable_bt.db
LOG_FILE=/data/local/tmp/samsung_aac_vbr_disable.log
BT_PROCESS=com.android.bluetooth

VBR_FLAG='Downloadable_FeatureChecker KEY_NAME="AAC_VBR_DISABLED"'
ALF_FLAG='Downloadable_FeatureChecker KEY_NAME="AAC_WITH_ALF_DISABLED"'
BASE_VBR='FeatureChecker KEY_NAME="AAC_VBR_DISABLED"'
BASE_ALF='FeatureChecker KEY_NAME="AAC_WITH_ALF_DISABLED"'

ACTIVE_SRC=

timestamp() {
  date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown-time
}

log_msg() {
  local msg="$*"
  mkdir -p "${LOG_FILE%/*}" 2>/dev/null
  printf '%s %s\n' "$(timestamp)" "$msg" >> "$LOG_FILE" 2>/dev/null
  if command -v log >/dev/null 2>&1; then
    log -t samsung_aac_vbr_disable "$msg" >/dev/null 2>&1
  fi
}

has_line() {
  [ -f "$2" ] || return 1
  grep -qxF "$1" "$2" 2>/dev/null
}

find_apex_db() {
  for f in \
    /apex/com.android.bt/etc/bluetooth/iop_bt.db \
    /apex/com.android.btservices/etc/bluetooth/iop_bt.db
  do
    [ -f "$f" ] && { echo "$f"; return 0; }
  done
  return 1
}

get_mount_source() {
  awk -v target="$1" '$2 == target { print $1; exit }' /proc/mounts 2>/dev/null
}

remove_line() {
  [ -f "$2" ] || return 1
  grep -qxF "$1" "$2" 2>/dev/null || return 0
  local tmp="$2.tmp"
  grep -vxF "$1" "$2" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$2" 2>/dev/null || { rm -f "$tmp"; return 1; }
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
  ' "$db" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$db" 2>/dev/null || { rm -f "$tmp"; return 1; }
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
  else
    rm -f "$tmp"
    return 1
  fi

  rm -f "$tmp"
  return 0
}

prepare_base() {
  if [ -f "$MOD_DB" ] \
     && [ "$(wc -c < "$MOD_DB" 2>/dev/null)" -gt 1024 ] \
     && has_line "$VBR_FLAG" "$MOD_DB"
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
  return 0
}

apply_bind() {
  local target current
  target="$(find_apex_db)" || return 1

  [ -n "$ACTIVE_SRC" ] && [ -f "$ACTIVE_SRC" ] || return 1

  current="$(get_mount_source "$target")"
  if [ "$current" = "$ACTIVE_SRC" ]; then
    return 0
  fi

  mount -o bind "$ACTIVE_SRC" "$target" 2>/dev/null || return 1

  current="$(get_mount_source "$target")"
  if [ "$current" = "$ACTIVE_SRC" ]; then
    return 0
  fi

  if has_line "$BASE_VBR" "$target" && has_line "$VBR_FLAG" "$target"; then
    return 0
  fi

  return 1
}

patch_temp_db() {
  [ -f "$TEMP_DB" ] || return 0

  local before=/data/local/tmp/samsung_aac_vbr_disable.temp.before
  cp "$TEMP_DB" "$before" 2>/dev/null || return 1

  remove_line "$ALF_FLAG" "$TEMP_DB"
  ensure_line "$VBR_FLAG" "$TEMP_DB" || { rm -f "$before"; return 1; }

  rm -f "$before"
  has_line "$VBR_FLAG" "$TEMP_DB"
}

build_live_candidate() {
  local out="$1"
  rm -f "$out"

  if [ -f "$TEMP_DB" ]; then
    local base=/data/local/tmp/samsung_aac_vbr_disable.base
    cp "$ACTIVE_SRC" "$base" 2>/dev/null || return 1
    remove_line "$VBR_FLAG" "$base"
    cat "$base" "$TEMP_DB" > "$out" 2>/dev/null || {
      rm -f "$base" "$out"
      return 1
    }
    rm -f "$base"
  else
    cp "$ACTIVE_SRC" "$out" 2>/dev/null || return 1
  fi

  [ -s "$out" ]
}

rebuild_live_db() {
  [ -n "$ACTIVE_SRC" ] && [ -f "$ACTIVE_SRC" ] || return 1

  local tmp=/data/local/tmp/samsung_aac_vbr_disable.live
  build_live_candidate "$tmp" || { rm -f "$tmp"; return 1; }

  if [ -f "$LIVE_DB" ] && cmp -s "$tmp" "$LIVE_DB" 2>/dev/null; then
    rm -f "$tmp"
    return 0
  fi

  chown bluetooth:bluetooth "$tmp" 2>/dev/null || chown 1002:1002 "$tmp" 2>/dev/null
  chmod 660 "$tmp" 2>/dev/null
  mv "$tmp" "$LIVE_DB" 2>/dev/null || { rm -f "$tmp"; return 1; }
  restorecon "$LIVE_DB" 2>/dev/null \
    || chcon u:object_r:bluetooth_data_file:s0 "$LIVE_DB" 2>/dev/null
  return 0
}

runtime_state_ready() {
  local target
  target="$(find_apex_db)" || return 1

  has_line "$BASE_VBR" "$target" || return 1
  has_line "$VBR_FLAG" "$target" || return 1

  if [ -f "$TEMP_DB" ] && ! has_line "$VBR_FLAG" "$TEMP_DB"; then
    return 1
  fi

  if [ -f "$LIVE_DB" ] && ! has_line "$VBR_FLAG" "$LIVE_DB"; then
    return 1
  fi

  return 0
}

bluetooth_running() {
  pidof "$BT_PROCESS" >/dev/null 2>&1
}

restart_bluetooth() {
  bluetooth_running || return 0

  if killall "$BT_PROCESS" >/dev/null 2>&1; then
    return 0
  fi

  if command -v pkill >/dev/null 2>&1; then
    pkill -x "$BT_PROCESS" >/dev/null 2>&1 && return 0
  fi

  return 1
}

needs_runtime_restart() {
  bluetooth_running || return 1
  runtime_state_ready && return 1
  return 0
}

run_apply_cycle() {
  local rc=0

  apply_sepolicy || log_msg "Live sepolicy apply skipped"

  prepare_base || {
    log_msg "prepare_base failed"
    return 1
  }

  apply_bind || {
    rc=1
    log_msg "apply_bind failed"
  }

  patch_temp_db || {
    rc=1
    log_msg "patch_temp_db failed"
  }

  rebuild_live_db || {
    rc=1
    log_msg "rebuild_live_db failed"
  }

  if runtime_state_ready; then
    return "$rc"
  fi

  return 1
}
