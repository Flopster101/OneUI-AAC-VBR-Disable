#!/usr/bin/env sh
set -eu

ROOT="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
DIST="$ROOT/dist"

VERSION="v1.1.0"
if command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --short HEAD >/dev/null 2>&1; then
  HASH="$(git -C "$ROOT" rev-parse --short HEAD)"
  ZIP_NAME="samsung-aac-vbr-disable-${VERSION}-${HASH}.zip"
else
  ZIP_NAME="samsung-aac-vbr-disable-${VERSION}.zip"
fi

mkdir -p "$DIST"
rm -f "$DIST/$ZIP_NAME"

cd "$ROOT"
zip -qr "$DIST/$ZIP_NAME" \
  module.prop \
  customize.sh \
  post-fs-data.sh \
  service.sh \
  boot-completed.sh \
  action.sh \
  sepolicy.rule \
  lib \
  system

printf 'Built %s\n' "$DIST/$ZIP_NAME"
