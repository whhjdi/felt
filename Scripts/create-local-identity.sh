#!/bin/bash
# One-time setup. Updates use the pinned identity and never create another one.
set -euo pipefail
set +x
umask 077
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
dir="$HOME/Library/Application Support/Felt/Signing"
login="$HOME/Library/Keychains/login.keychain-db"
name="Felt Local Code Signing"
if [[ -e "$dir/identity.sha1" || -e /Applications/Felt.app ]] || security find-certificate -c "$name" "$login" >/dev/null 2>&1; then
  echo "Felt 已安装或已有签名。请沿用原来的身份，不要重新创建。" >&2
  exit 1
fi
mkdir -p "$dir"
work=$(mktemp -d)
cleanup() {
  for item in identity.cnf key.pem cert.pem identity.p12; do
    if [[ -f "$work/$item" ]]; then rm "$work/$item"; fi
  done
  rmdir "$work"
}
trap cleanup EXIT
cd "$work"
cat >identity.cnf <<CONF
[req]
distinguished_name = dn
prompt = no
x509_extensions = signing
[dn]
CN = $name
[signing]
basicConstraints = critical,CA:FALSE
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
subjectKeyIdentifier = hash
CONF
# Keep both temporary key files encrypted and the passphrase out of process arguments.
FELT_TEMP_PASS=$(openssl rand -hex 32)
export FELT_TEMP_PASS
openssl req -x509 -config identity.cnf -newkey rsa:3072 -sha256 -days 3650 \
  -keyout key.pem -out cert.pem -passout env:FELT_TEMP_PASS
openssl pkcs12 -export -in cert.pem -inkey key.pem -name "$name" \
  -passin env:FELT_TEMP_PASS -passout env:FELT_TEMP_PASS -out identity.p12
fingerprint=$(openssl x509 -in cert.pem -fingerprint -sha1 -noout | cut -d= -f2 | tr -d :)
[[ "$fingerprint" =~ ^[0-9A-F]{40}$ ]]
# Import only into the login keychain. No trust policy is added. Prevent export of the key.
printf 'import identity.p12 -k "%s" -f pkcs12 -x -T /usr/bin/codesign -P %s\n' \
  "$login" "$FELT_TEMP_PASS" | env -u FELT_TEMP_PASS security -i >/dev/null
unset FELT_TEMP_PASS
security find-identity -p codesigning "$login" | grep -F "$fingerprint" >/dev/null
printf '%s\n' "$fingerprint" >"$dir/identity.sha1"
echo "Felt 的代码签名身份已存入登录钥匙串。"
