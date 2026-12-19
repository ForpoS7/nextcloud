#!/usr/bin/env bash
set -euo pipefail

if [[ $# != 1 ]]; then
    printf 'Usage: bash run.sh /path/to/private-key\n' >&2
    exit 2
fi

: "${NEXTCLOUD_DB_PASSWORD:?Set NEXTCLOUD_DB_PASSWORD}"
: "${NEXTCLOUD_ADMIN_PASSWORD:?Set NEXTCLOUD_ADMIN_PASSWORD}"

cd "$(dirname "$0")"
export ANSIBLE_CONFIG="$PWD/ansible.cfg"

# Ansible runs in Linux. Temporary copy avoids insecure DrvFs key permissions.
key_dir="$(mktemp -d)"
trap 'rm -f -- "$key_dir/key"; rmdir -- "$key_dir"' EXIT
private_key="$(wslpath -a "$1")"
install -m 600 -- "$private_key" "$key_dir/key"

ansible_playbook="${HOME}/.local/share/vvot-nextcloud/bin/ansible-playbook"
"$ansible_playbook" -i inventory.ini --private-key "$key_dir/key" \
    --ssh-common-args "-o UserKnownHostsFile='$PWD/known_hosts'" playbook.yml
