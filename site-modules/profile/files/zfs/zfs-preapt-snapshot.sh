#!/bin/bash
# Managed by Puppet. Pre-apt restore point, with its own retention.
# usage: zfs-preapt-snapshot <dataset>...   (KEEP=n sets how many to retain)
exec > >(logger -t zfs-preapt) 2>&1
KEEP=${KEEP:-10}
MIN_AGE=300   # apt may call dpkg several times per run; skip if a recent one exists

for ds in $(for a in "$@"; do resolve "$a"; done | sort -u); do
  zfs list -H -o name "$ds" >/dev/null 2>&1 || continue

  last=$(zfs list -H -p -t snapshot -d 1 -o name,creation -s creation "$ds" \
         | grep "^${ds}@preapt_" | tail -1 | awk '{print $2}')
  if [[ -n $last ]] && (( $(date +%s) - last < MIN_AGE )); then
    echo "$ds: recent preapt snapshot exists, skipping"; continue
  fi

  snap="${ds}@preapt_$(date +%Y-%m-%d_%H:%M:%S)"
  zfs snapshot -r "$snap" && echo "created $snap"

  # prune: keep newest $KEEP, destroy older ones (recursively, matching -r above)
  zfs list -H -t snapshot -d 1 -o name -s creation "$ds" \
    | grep "^${ds}@preapt_" | head -n -"$KEEP" \
    | xargs -r -n1 zfs destroy -r
done
exit 0
