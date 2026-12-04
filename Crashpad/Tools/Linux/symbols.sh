#!/bin/bash
root="${1}"
dir="${2}"
database="${3}"
app="${4}"
version="${5}"
file="${4}.debug"

# The BugSplat CLI reads the database's OAuth Client ID and Client Secret from these variables.
# Without them, skip the upload so the sample still builds.
if [ -z "${BUGSPLAT_CLIENT_ID}" ] || [ -z "${BUGSPLAT_CLIENT_SECRET}" ]; then
    echo "Warning: BUGSPLAT_CLIENT_ID and BUGSPLAT_CLIENT_SECRET are not set, so symbols were not uploaded."
    exit 0
fi

# The BugSplat CLI release to download. To move to a newer release, change the version and
# both checksums; each is in the .sha256 file beside its archive on the release page.
cli_version="0.2.0"
case "$(uname -m)" in
    x86_64)
        cli_target="x86_64-unknown-linux-musl"
        cli_sha256="REPLACE_WITH_V0.2.0_SHA256"
        ;;
    aarch64 | arm64)
        cli_target="aarch64-unknown-linux-musl"
        cli_sha256="REPLACE_WITH_V0.2.0_SHA256"
        ;;
    *)
        echo "Error: the BugSplat CLI has no build for $(uname -m)"
        exit 1
        ;;
esac

cli_dir="${root}/Crashpad/Tools/Linux/bugsplat-cli-${cli_version}-${cli_target}"
cli="${cli_dir}/bugsplat"

# Download the BugSplat CLI if this version isn't there yet
if [ ! -x "${cli}" ]; then
    if [[ "${cli_sha256}" == REPLACE_WITH_* ]]; then
        echo "Error: the BugSplat CLI checksum in $0 is a placeholder. Set it to the SHA-256 of bugsplat-cli-${cli_target}.tar.gz from v${cli_version}."
        exit 1
    fi

    archive="bugsplat-cli-${cli_target}.tar.gz"
    temp_dir="$(mktemp -d)"
    trap 'rm -rf "${temp_dir}"' EXIT

    echo "Downloading BugSplat CLI v${cli_version}"
    if ! curl -fsSL "https://github.com/BugSplat-Git/bugsplat-cli/releases/download/v${cli_version}/${archive}" -o "${temp_dir}/${archive}"; then
        echo "Error: Failed to download ${archive}"
        exit 1
    fi

    actual="$(sha256sum "${temp_dir}/${archive}" | cut -d ' ' -f 1)"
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
