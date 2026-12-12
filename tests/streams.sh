#!/bin/sh
# Run inside an isolated smoke-test container with share /share and test auth.
set -eu

export LC_ALL=C.UTF-8
test_dir="$(mktemp -d /share/stream-delete-smoke.XXXXXX)"
scratch="$(mktemp -d)"
prefix="$(basename "${test_dir}")"
ascii_name="${prefix}-ascii.txt"
unicode_name="${prefix}-$(printf 'Ksi\304\205\305\274ka').epub"
trap 'rm -rf -- "${test_dir}" "${scratch}"; rm -f -- "/share/${ascii_name}" "/share/${unicode_name}"' 0
chmod 0777 "${test_dir}"
printf 'root file content\n' > "${scratch}/root-data"
printf 'nested file content\n' > "${scratch}/nested-data"
printf 'root stream content\n' > "${scratch}/root-stream"
printf 'nested stream content\n' > "${scratch}/nested-stream"

smb() {
  smbclient -U 'samba%test-password' //127.0.0.1/public -c "$1"
}

for name in "${ascii_name}" "${unicode_name}"; do
  # With different stream names, the old module reports NAME_NOT_FOUND.
  # With matching stream names, it can instead remove the root file's stream.
  if [ "${name}" = "${ascii_name}" ]; then
    root_stream=Zone.Identifier
  else
    root_stream=com.apple.provenance
  fi
  nested_path="${prefix}/${name}"
  smb "put ${scratch}/root-data ${name}; put ${scratch}/nested-data ${nested_path}; put ${scratch}/root-stream ${name}:${root_stream}; put ${scratch}/nested-stream ${nested_path}:com.apple.provenance"
  cmp "${scratch}/root-data" "/share/${name}"
  cmp "${scratch}/nested-data" "${test_dir}/${name}"
  smb "get ${nested_path}:com.apple.provenance ${scratch}/nested-stream-read"
  cmp "${scratch}/nested-stream" "${scratch}/nested-stream-read"

  smb "del ${nested_path}"
  if [ -e "${test_dir}/${name}" ]; then
    printf 'ERROR: SMB deletion left %s on disk\n' "${nested_path}" >&2
    exit 1
  fi
  cmp "${scratch}/root-data" "/share/${name}"
  # Remove any previous download so smbclient's exit status cannot hide failure.
  rm -f "${scratch}/root-stream-read"
  smb "get ${name}:${root_stream} ${scratch}/root-stream-read"
  cmp "${scratch}/root-stream" "${scratch}/root-stream-read"
done
printf 'Alternate-stream deletion regression tests passed\n'
