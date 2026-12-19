#!/bin/sh
# Run inside the candidate, using its own Debian version comparison tools.
set -eu

upstream() {
  version=${1#*:}
  version=${version%-*}
  version=${version#*+really}
  version=${version%%+dfsg*}
  dpkg --validate-version "$version" || return 1
  printf '%s\n' "$version"
}

check_version() {
  installed=${1:?}
  tracked=${2:?}
  previous=$3
  minimum=$4
  actual=$(upstream "$installed") || return 1

  # A new source revision must reach both architectures before its PR can merge.
  # A Debian migration can legitimately change the packaging revision alone.
  if [ -z "$minimum" ] && [ "$tracked" != "$previous" ] &&
     ! dpkg --compare-versions "$installed" ge "$tracked"; then
    echo "Samba source package $tracked is not available in this image" >&2
    return 1
  fi
  for reference in "$tracked" "$previous" "$minimum"; do
    [ -n "$reference" ] || continue
    required=$(upstream "$reference") || return 1
    if ! dpkg --compare-versions "$actual" ge "$required"; then
      echo "Samba downgrade blocked: $actual is older than $required ($reference)" >&2
      return 1
    fi
  done
}

if [ "$#" -eq 1 ] && [ "$1" = --test ]; then
  expect_blocked() {
    if check_version "$@" 2>/dev/null; then
      echo "Unexpectedly accepted Samba $1 with references $2 $3 $4" >&2
      exit 1
    fi
  }
  backport=2:4.25.4+dfsg-1~bpo13+1
  older=2:4.25.3+dfsg-1
  check_version "$backport" "$backport" "" ""
  check_version 2:4.25.4+dfsg-0 "$backport" "$backport" "$backport"
  check_version 2:4.25.10+dfsg-1~bpo14+1 "$backport" "$backport" "$backport"
  # A fresh backport must block a downgrade even if both tracked values lag.
  expect_blocked "$older" "$older" "$older" "$backport"
  expect_blocked 2:4.25.4~rc1+dfsg-1 "$backport" "$backport" "$backport"
  expect_blocked "$backport" 2:4.25.4+dfsg-1~bpo13+2 "$backport" ""
  expect_blocked "$backport" "$backport" "$backport" "(none)"
  echo "Samba version comparison tests passed"
  exit 0
fi

source_version=$(dpkg-query -W -f='${source:Version}' samba)
echo "Installed Samba $source_version on $(dpkg --print-architecture)"
check_version "$source_version" "$@"
