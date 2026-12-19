#!/usr/bin/env bash
# Run against the exact image used by smoke.sh, before it retags the image.
set -euo pipefail

arch=${1:?expected architecture}
image=${2:?expected image}
base=${3:-HEAD}

runtime_base() {
  awk '$1 == "FROM" {image=$2} END {print image}'
}

debian_major() {
  [[ $1 =~ ^debian:([0-9]+)[.@-] ]] || { echo "Unexpected Debian image $1" >&2; return 1; }
  echo "${BASH_REMATCH[1]}"
}

previous=$(git show "$base:Dockerfile")
old_image=$(runtime_base <<< "$previous")
old_major=$(debian_major "$old_image")
new_major=$(debian_major "$(runtime_base < Dockerfile)")
tracked=$(sed -n 's/^ARG SAMBA_VERSION=//p' Dockerfile)
old_tracked=$(sed -n 's/^ARG SAMBA_VERSION=//p' <<< "$previous")

# Probe the previous release independently. Its backport may have moved ahead
# of the version recorded by Renovate while the Debian PR was open.
minimum=
if [[ $old_major != "$new_major" ]]; then
  minimum=$(docker run --rm -i --platform "linux/$arch" "$old_image" \
    sh -s -- candidate < build/samba.sh)
  echo "Debian $old_major ($arch) currently offers Samba ${minimum:?}"
fi

docker run --rm -i --platform "linux/$arch" --entrypoint sh "$image" \
  -s -- "${tracked:?}" "$old_tracked" "$minimum" < tests/samba-version.sh
