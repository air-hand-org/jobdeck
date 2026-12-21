#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
REPO_ROOT=$(cd -- "${SCRIPT_DIR}/.." && pwd)
SERVICES=(auth job-api job-worker ui admin-ui demo)
PIDS=()
depth=()
if [[ ${CI:-} == true ]]; then
    depth=(--depth 1)
fi

mkdir -p "${REPO_ROOT}/services"

for service in "${SERVICES[@]}"; do
    destination="${REPO_ROOT}/services/${service}"
    (
        version=$(SERVICE="${service}" yq -er '.images[strenv(SERVICE)].version' "${REPO_ROOT}/environments/production.yaml")
        if [[ -z "${version}" || "${version}" == null ]]; then
            printf 'Missing production version for %s\n' "${service}" >&2
            exit 1
        fi
        if [[ -e "${destination}" || -L "${destination}" ]]; then
            printf 'Switch %s to v%s\n' "${service}" "${version}"
            tag="refs/tags/v${version}"
            if [[ ${CI:-} == true ]]; then
                git -C "$destination" fetch --no-tags --depth 1 origin "$tag:$tag"
            else
                # Earlier tag-only clones have neither full history nor branch tracking.
                if [[ $(git -C "$destination" rev-parse --is-shallow-repository) == true ]]; then
                    depth=(--unshallow)
                fi
                if ! git -C "$destination" config --fixed-value --get-all remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*' >/dev/null; then
                    git -C "$destination" remote set-branches --add origin '*'
                fi
                git -C "$destination" fetch "${depth[@]}" origin '+refs/heads/*:refs/remotes/origin/*' "$tag:$tag"
            fi
            git -C "${destination}" switch --detach "refs/tags/v${version}"
        else
            printf 'Cloning %s at v%s\n' "${service}" "${version}"
            gh repo clone "air-hand-org/jobdeck-${service}" "${destination}" -- --branch "v${version}" "${depth[@]}"
        fi
    ) &
    PIDS+=("$!")
done

status=0
for pid in "${PIDS[@]}"; do
    if ! wait "${pid}"; then
        status=1
    fi
done
exit "${status}"
