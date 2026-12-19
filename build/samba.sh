#!/bin/sh
# Shared by the runtime build and the CI probe of the previous Debian base.
set -eu
export LC_ALL=C
mode=$1
shift
# shellcheck source=/dev/null
. /etc/os-release
suite="${VERSION_CODENAME:?}-backports"

printf '%s\n' \
  'Types: deb' \
  'URIs: http://deb.debian.org/debian' \
  "Suites: $suite" \
  'Components: main' \
  'Signed-By: /usr/share/keyrings/debian-archive-keyring.gpg' \
  > /etc/apt/sources.list.d/samba-backports.sources
apt-get update -qq --error-on=any

if [ "$mode" = install ]; then
  # Install the other runtime tools with Debian's default priorities.
  apt-get install -y --no-install-recommends "$@"
elif [ "$mode" != candidate ]; then
  exit 2
fi

# Give backports the same priority as stable only for Samba and its dependencies.
# APT then picks the highest version, even when the backports suite is empty.
preferences="$(mktemp)"
trap 'rm -f "$preferences"' EXIT
printf 'Package: *\nPin: release n=%s\nPin-Priority: 500\n' "$suite" > "$preferences"
option="Dir::Etc::Preferences=$preferences"
candidate=$(apt-cache -o "$option" policy samba | awk '/Candidate:/ {print $2}')
dpkg --validate-version "${candidate:?missing Samba candidate}"
if [ "$mode" = candidate ]; then
  echo "$candidate"
  exit 0
fi

# If stable wins, keep the default priority for its dependencies too.
set --
if [ "$candidate" != "$(apt-cache policy samba | awk '/Candidate:/ {print $2}')" ]; then
  set -- -o "$option"
fi
apt-get "$@" install -y --no-install-recommends "samba=$candidate" samba-vfs-modules smbclient
dpkg-query -W samba samba-vfs-modules smbclient
