# shellcheck shell=bash
set -euo pipefail
umask 077

if [[ $# -ne 3 ]]; then
  echo "Usage: raspberry-pi-backup-restore BACKUP_DIRECTORY IDENTITY_DIRECTORY OUTPUT.tar.zst" >&2
  exit 2
fi

backup=$1
identity=$2
output=$3
parent=$(dirname -- "$output")
if [[ ! -d $parent || -L $parent || ! -O $parent ]] ||
  (((8#$(stat -c %a -- "$parent") & 0077) != 0)); then
  echo "Use an owner-only output directory on protected storage." >&2
  exit 2
fi
if [[ ! -f "$backup/archive.cms" || -L "$backup/archive.cms" ||
  ! -f "$backup/archive.sig" || -L "$backup/archive.sig" ]]; then
  echo "The backup must contain the CMS archive and detached signature." >&2
  exit 2
fi

work=$(mktemp -d -- "$parent/.backup-restore.XXXXXXXX")
cleanup() {
  rm -f -- "$work/archive.cms" "$work/archive.sig" "$work/restored.tar.zst"
  rmdir -- "$work"
}
trap cleanup EXIT

openssl() {
  env -u OPENSSL_CONF_INCLUDE -u OPENSSL_MODULES OPENSSL_CONF=/dev/null \
    @openssl@ "$@"
}

# Verify and decrypt the same captured bytes. Keep all provisional output private.
cp -- "$backup/archive.cms" "$backup/archive.sig" "$work/"
openssl pkeyutl -verify -rawin -pubin -inkey @signer@ \
  -in "$work/archive.cms" -sigfile "$work/archive.sig" >/dev/null
openssl cms -decrypt -binary -inform DER -in "$work/archive.cms" \
  -recip "$identity/recipient.pem" -inkey "$identity/identity.pem" -out "$work/restored.tar.zst"
zstd -q -t -- "$work/restored.tar.zst"
ln -T -- "$work/restored.tar.zst" "$output"
