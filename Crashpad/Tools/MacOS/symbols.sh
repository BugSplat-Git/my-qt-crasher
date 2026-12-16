#!/bin/bash
root="${1}"
dir="${2}"
database="${3}"
app="${4}"
version="${5}"
file="${4}.app.dSYM"

# The BugSplat CLI reads the database's OAuth Client ID and Client Secret from these variables.
# Without them, fail the build: crash reports need symbols to show function names and line numbers.
missing=""
for name in BUGSPLAT_CLIENT_ID BUGSPLAT_CLIENT_SECRET; do
    if [ -z "${!name}" ]; then
        missing="${missing:+${missing} and }${name}"
    fi
done
if [ -n "${missing}" ]; then
    echo "Error: Missing ${missing}. Set BUGSPLAT_CLIENT_ID and BUGSPLAT_CLIENT_SECRET in the build's environment to upload symbols to BugSplat." >&2
    exit 1
fi

# The BugSplat CLI release to download. To move to a newer release, change the version and
# both checksums; each is in the .sha256 file beside its archive on the release page.
cli_version="0.5.0"
case "$(uname -m)" in
    arm64)
        cli_target="aarch64-apple-darwin"
        cli_sha256="1f71d9046e627442a79b9ba76716ba9e08547dcc717bb377443acc32b43a93e5"
        ;;
    x86_64)
        cli_target="x86_64-apple-darwin"
        cli_sha256="2723a46e56b0db2d9c3c759210202e36acf2f403fac0881877e3dac3cebad1b1"
        ;;
    *)
        echo "Error: the BugSplat CLI has no build for $(uname -m)"
        exit 1
        ;;
esac

cli_dir="${root}/Crashpad/Tools/MacOS/bugsplat-cli-${cli_version}-${cli_target}"
cli="${cli_dir}/bugsplat"

# Download the BugSplat CLI if this version isn't there yet
if [ ! -x "${cli}" ]; then
    archive="bugsplat-cli-${cli_target}.tar.gz"
    temp_dir="$(mktemp -d)"
    trap 'rm -rf "${temp_dir}"' EXIT

    echo "Downloading BugSplat CLI v${cli_version}"
    if ! curl -fsSL "https://github.com/BugSplat-Git/bugsplat-cli/releases/download/v${cli_version}/${archive}" -o "${temp_dir}/${archive}"; then
        echo "Error: Failed to download ${archive}"
        exit 1
    fi

    actual="$(shasum -a 256 "${temp_dir}/${archive}" | cut -d ' ' -f 1)"
    if [ "${actual}" != "${cli_sha256}" ]; then
        echo "Error: Checksum mismatch for ${archive}: expected ${cli_sha256}, got ${actual}"
        exit 1
    fi

    tar -xzf "${temp_dir}/${archive}" -C "${temp_dir}"
    mkdir -p "${cli_dir}"
    mv "${temp_dir}/bugsplat-cli-${cli_target}/bugsplat" "${cli}"
    chmod +x "${cli}"
fi

echo "Uploading symbols to ${database}"
"${cli}" symbols upload -b "${database}" -a "${app}" -v "${version}" -d "${dir}" -f "${file}" -m
