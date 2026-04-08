#!/system/bin/sh

ui_print "*******************************"
ui_print " Samsung Bluetooth AAC VBR Disable"
ui_print "*******************************"

# --- helpers ----------------------------------------------------------------

find_source() {
  for src in \
    /apex/com.android.bt/etc/bluetooth/iop_bt.db \
    /apex/com.android.btservices/etc/bluetooth/iop_bt.db
  do
    [ -f "$src" ] && { echo "$src"; return 0; }
  done
  return 1
}

remove_line() {
  [ -f "$2" ] || return 1
  grep -qxF "$1" "$2" 2>/dev/null || return 0
  local tmp="$2.tmp"
  grep -vxF "$1" "$2" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$2" 2>/dev/null             || { rm -f "$tmp"; return 1; }
  rm -f "$tmp"
}

inject_vbr_flags() {
  local db="$1" tmp="$1.tmp"
  [ -f "$db" ] || return 1
  awk \
    -v base_vbr='FeatureChecker KEY_NAME="AAC_VBR_DISABLED"' \
    -v dl_vbr='Downloadable_FeatureChecker KEY_NAME="AAC_VBR_DISABLED"' '
    BEGIN { done_ = 0 }
    { print }
    !done_ && $0 == "FeatureChecker KEY_NAME=\"dummy\"" { print base_vbr; print dl_vbr; done_ = 1 }
    END { if (!done_) { print ""; print base_vbr; print dl_vbr } }
  ' "$db" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
  cat "$tmp" > "$db" 2>/dev/null || { rm -f "$tmp"; return 1; }
  rm -f "$tmp"
}

# --- install-time patching --------------------------------------------------

ui_print "- Locating ROM Bluetooth IOP database"

ROM_SRC="$(find_source)" || abort "! Could not locate ROM iop_bt.db"
DST="$MODPATH/system/etc/bluetooth/iop_bt.db"

mkdir -p "${DST%/*}" || abort "! Could not create module dir"
cp "$ROM_SRC" "$DST"  || abort "! Could not copy ROM iop_bt.db"

ui_print "- Patching IOP database"

remove_line 'FeatureChecker KEY_NAME="AAC_WITH_ALF_DISABLED"'              "$DST"
remove_line 'Downloadable_FeatureChecker KEY_NAME="AAC_WITH_ALF_DISABLED"' "$DST"
remove_line 'FeatureChecker KEY_NAME="AAC_VBR_DISABLED"'                   "$DST"
remove_line 'Downloadable_FeatureChecker KEY_NAME="AAC_VBR_DISABLED"'      "$DST"
inject_vbr_flags "$DST" || abort "! Could not inject VBR-disable flags"

ui_print "- Patched ($(wc -c < "$DST") bytes)"

# --- permissions ------------------------------------------------------------

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/post-fs-data.sh" 0 0 0755
set_perm "$MODPATH/service.sh"      0 0 0755
set_perm "$MODPATH/boot-completed.sh" 0 0 0755
set_perm "$MODPATH/action.sh" 0 0 0755
set_perm "$MODPATH/lib/common.sh" 0 0 0755
