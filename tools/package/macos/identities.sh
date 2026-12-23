#!/bin/bash
# Source on the signing Mac. Match only valid identities with private keys.
# Do not put certificates, account names or keys in the build log.
set -euo pipefail

resolve_identity() {
  local kind=$1 chosen=$2 matches expires
  matches=$(security find-identity -v | awk -F'"' -v kind="$kind" -v name="$chosen" '
    index($2, "Developer ID " kind ": ") == 1 && (!length(name) || name == $2) {print $2}')
  if [[ -z $matches || $matches == *$'\n'* ]]; then
    echo "Select one valid Developer ID $kind identity with a private key" >&2
    return 1
  fi
  expires=$(security find-certificate -c "$matches" -p | openssl x509 -enddate -noout)
  echo "Developer ID $kind validity: $expires" >&2
  if ! security find-certificate -c "$matches" -p | openssl x509 -noout -checkend 0 >/dev/null; then
    echo "Expired Developer ID $kind certificate" >&2
    return 1
  fi
  if ! security find-certificate -c "$matches" -p | openssl x509 -noout -checkend 7776000 >/dev/null; then
    echo "::warning::Renew Developer ID $kind within 90 days. $expires" >&2
  fi
  printf '%s\n' "$matches"
}

MAC_SIGN_IDENTITY=$(resolve_identity Application "${MAC_SIGN_IDENTITY:-}")
MAC_INSTALL_IDENTITY=$(resolve_identity Installer "${MAC_INSTALL_IDENTITY:-}")
[[ ${MAC_SIGN_IDENTITY##*(} == "${MAC_INSTALL_IDENTITY##*(}" ]] || {
  echo 'Both Developer ID identities must belong to the same team' >&2
  exit 1
}
export MAC_SIGN_IDENTITY MAC_INSTALL_IDENTITY
