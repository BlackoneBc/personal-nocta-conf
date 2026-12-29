#!/usr/bin/env bash
set -Eeuo pipefail

readonly REPOSITORY="BlackoneBc/personal-nocta-conf"
readonly BRANCH="main"
readonly ARCHIVE_URL="https://github.com/${REPOSITORY}/archive/refs/heads/${BRANCH}.tar.gz"

if [[ ${EUID:-$(id -u)} -eq 0 ]]; then
  printf 'Run this installer as your regular user, not as root.\n' >&2
  exit 1
fi

for command in curl tar; do
  if ! command -v "$command" >/dev/null 2>&1; then
    printf 'Required command not found: %s\n' "$command" >&2
    exit 1
  fi
done

work_dir="$(mktemp -d "${TMPDIR:-/tmp}/cachyos-setup.XXXXXXXX")"
trap 'rm -rf -- "$work_dir"' EXIT

printf 'Downloading the CachyOS setup...\n'
curl --fail --location --silent --show-error "$ARCHIVE_URL" |
  tar --extract --gzip --directory "$work_dir" --strip-components=1

bash "$work_dir/setup.sh" fresh
