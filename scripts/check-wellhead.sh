#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

readonly usage="usage: check-wellhead.sh [--mutation-test] [repo-root]

Runs wellhead lint over kubernetes/: every ExternalSecret must say where its
value comes from (wellhead.dev/origin), and one a person provides must say how
to get it and how to check it. Downloads the version .mise.toml pins and checks
it against the release's checksums.txt. Also fails when docs/techdocs/docs/
general/keys.md differs from what the manifests say; just keys-page writes it.

  --mutation-test  also removes every wellhead.dev/origin from a copy and
                   requires lint to report WH001 in each file that carried one.

Needs curl, sha256sum and tar, on Linux amd64. Elsewhere: mise exec -- wellhead
lint kubernetes."

mutation_test=false
root_dir=""
for argument in "$@"; do
  case "${argument}" in
    --mutation-test) mutation_test=true ;;
    -h | --help) echo "${usage}"; exit 0 ;;
    *) root_dir="${argument}" ;;
  esac
done
root_dir="$(cd "${root_dir:-$(git rev-parse --show-toplevel)}" && pwd)"
readonly root_dir

version="$(sed -nE 's/^"github:wellhead-dev\/wellhead" = "([^"]+)"$/\1/p' "${root_dir}/.mise.toml")"
[ -n "${version}" ] || { echo ".mise.toml pins no github:wellhead-dev/wellhead" >&2; exit 2; }
readonly version
readonly archive="wellhead_${version}_linux_amd64.tar.gz"
readonly release_url="https://github.com/wellhead-dev/wellhead/releases/download/v${version}"

work_dir="$(mktemp -d)"
readonly work_dir
trap 'rm -rf "${work_dir}"' EXIT

curl -fsSL --retry 3 -o "${work_dir}/${archive}" "${release_url}/${archive}"
curl -fsSL --retry 3 -o "${work_dir}/checksums.txt" "${release_url}/checksums.txt"
(cd "${work_dir}" && grep -F "  ${archive}" checksums.txt | grep -v 'sbom' | sha256sum --check --quiet)
tar -xzf "${work_dir}/${archive}" -C "${work_dir}" wellhead
readonly wellhead="${work_dir}/wellhead"

(cd "${root_dir}" && "${wellhead}" lint kubernetes)

readonly keys_page="docs/techdocs/docs/general/keys.md"
keys_page_is_current() {
  "${wellhead}" inventory --origin provided --origin preserve --origin rolled -o markdown kubernetes 2> /dev/null \
    | diff "$1" -
}
cd "${root_dir}"
keys_page_is_current "${keys_page}" || { echo "${keys_page} is behind the manifests: run just keys-page" >&2; exit 1; }

if [ "${mutation_test}" = true ]; then
  sed '$d' "${keys_page}" > "${work_dir}/stale-keys.md"
  if keys_page_is_current "${work_dir}/stale-keys.md" > /dev/null; then
    echo "FAIL  mutation: a keys page without its last line passed" >&2
    exit 1
  fi
  echo "ok    mutation: a keys page that is behind is refused"
  cp -r "${root_dir}/kubernetes" "${work_dir}/kubernetes"
  cd "${work_dir}"
  grep -rl --include='*.yaml' '^    wellhead\.dev/origin:' kubernetes | sort > annotated
  [ -s annotated ] || { echo "no file carries wellhead.dev/origin" >&2; exit 1; }
  while IFS= read -r file; do
    sed -i '/^    wellhead\.dev\/origin:/d' "${file}"
  done < annotated
  if "${wellhead}" lint kubernetes > report; then
    echo "FAIL  mutation: lint passed without any wellhead.dev/origin" >&2
    exit 1
  fi
  grep 'WH001' report | cut -d: -f1 | sort -u > reported
  comm -23 annotated reported > unchecked
  if [ -s unchecked ]; then
    echo "FAIL  mutation: lint never looked at these files" >&2
    cat unchecked >&2
    exit 1
  fi
  echo "ok    mutation: lint refuses each of $(wc -l < annotated) files without wellhead.dev/origin"
fi
