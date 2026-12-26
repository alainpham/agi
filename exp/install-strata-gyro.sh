#!/usr/bin/env bash
set -euo pipefail

version=v0.2.40-gyro1

usage() {
    cat <<EOF
Usage: ${0##*/} {cuda12|cuda13|hip-rocm7} [PREFIX]

Install the Strata Gyro $version engines on Linux x86-64.
PREFIX defaults to \$HOME/.local. Commands are installed in PREFIX/bin.

  cuda12     NVIDIA sm_61, sm_70, sm_75, sm_80, sm_86, sm_89
  cuda13     NVIDIA sm_75, sm_80, sm_86, sm_89, sm_90, sm_120
  hip-rocm7  AMD gfx1030, gfx1100, gfx1151, gfx1200, gfx1201

CUDA builds bundle their runtime libraries and require a compatible NVIDIA
driver. The HIP build requires system ROCm 7 (built with ROCm 7.2).
EOF
}

die() {
    printf 'Error: %s\n' "$*" >&2
    exit 1
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
    usage
    exit 0
fi

backend=${1:-}
case "$backend" in
    cuda12|cuda13|hip-rocm7) ;;
    *) usage >&2; exit 2 ;;
esac
(( $# <= 2 )) || die "Expected a backend and at most one installation prefix."
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] ||
    die "The prebuilt engines for this release require Linux x86-64."

for command in curl tar find flock; do
    command -v "$command" >/dev/null || die "Required command is missing: $command"
done

prefix=${2:-"$HOME/.local"}
mkdir -p -- "$prefix"
prefix=$(cd -- "$prefix" && pwd -P)
bin_dir="$prefix/bin"
release_dir="$prefix/lib/strata-gyro/$version"
destination="$release_dir/$backend"
archive="strata-gyro-linux-x86_64-$backend.tar.gz"
url="https://github.com/agentionai/Strata/releases/download/$version/$archive"

mkdir -p -- "$bin_dir" "$release_dir"
exec 9>"$release_dir/.install.lock"
flock -x 9

staging=
trap 'if [[ -n $staging ]]; then rm -rf -- "$staging"; fi' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

package="$destination"
if [[ ! -d $destination ]]; then
    staging=$(mktemp -d -- "$release_dir/.install.XXXXXXXX")
    package="$staging/package"
    mkdir -- "$package"

    printf 'Downloading %s from %s\n' "$archive" "$version"
    curl --fail --location --show-error --retry 3 \
        --proto '=https' --proto-redir '=https' \
        --output "$staging/$archive" "$url" ||
        die "Could not download $url"
    tar --extract --gzip --file "$staging/$archive" --directory "$package" \
        --no-same-owner --no-same-permissions ||
        die "Could not extract $archive"
fi

commands=(strata strata-nemochonk)
targets=()
for name in "${commands[@]}"; do
    mapfile -d '' -t matches < <(
        find "$package" -name "$name" -executable \( -type f -o -type l \) -print0
    )
    (( ${#matches[@]} == 1 )) && [[ -f ${matches[0]} ]] ||
        die "Expected one executable named $name in $archive."
    target="$destination/${matches[0]#"$package"/}"
    link="$bin_dir/$name"

    if [[ -e $link || -L $link ]]; then
        [[ -L $link && $(readlink -- "$link") == "$target" ]] ||
            die "$link already exists. Use a different installation prefix."
    fi
    targets+=("$target")
done

if [[ -n $staging ]]; then
    mv -T -- "$package" "$destination"
fi

for index in "${!commands[@]}"; do
    link="$bin_dir/${commands[index]}"
    if [[ ! -L $link ]]; then
        ln -sT -- "${targets[index]}" "$link"
    fi
done

printf 'Installed Strata Gyro %s (%s).\n' "$version" "$backend"
printf '  %s\n' "$bin_dir/strata" "$bin_dir/strata-nemochonk"
case ":$PATH:" in
    *":$bin_dir:"*) ;;
    *) printf 'For this shell, add the commands to PATH with:\n  export PATH=%q:"$PATH"\n' "$bin_dir" ;;
esac
