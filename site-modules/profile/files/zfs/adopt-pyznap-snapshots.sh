#!/bin/bash
# Managed by Puppet. Adopt pyznap snapshots into sanoid's naming scheme.
# usage: adopt-pyznap-snapshots [--apply]
set -uo pipefail

# shellcheck source=/usr/local/lib/homelab/log.sh
source /usr/local/lib/homelab/log.sh

apply=0
[[ ${1:-} == --apply ]] && apply=1

if (( apply )); then
  if [[ -e /etc/cron.d/pyznap ]] || crontab -l -u root 2>/dev/null | grep -q pyznap \
     || pgrep -f 'bin/pyznap' >/dev/null; then
    log_error "pyznap is still scheduled or running; refusing to rename" >&2
    exit 1
  fi
fi

renamed=0; skipped=0
while read -r snap; do
  new="${snap/@pyznap_/@autosnap_}"
  new="${new/%_frequent/_frequently}"
  if zfs list -H -t snapshot -o name "$new" >/dev/null 2>&1; then
    log_warn  "SKIP (target exists): $snap"; ((skipped++)); continue
  fi
  if (( apply )); then
    zfs rename "$snap" "$new" && ((renamed++))
  else
    log_info "zfs rename $snap $new"; ((renamed++))
  fi
done < <(zfs list -H -t snapshot -o name |
  grep -E '@pyznap_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9:]{8}_(frequent|hourly|daily|weekly|monthly|yearly)$')

(( apply )) && verb=renamed || verb="would rename"
log_info "$verb $renamed, skipped $skipped"
