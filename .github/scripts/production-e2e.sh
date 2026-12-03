#!/usr/bin/env bash
set -euo pipefail
set +x
umask 077
ulimit -c 0
unset DEBUG PWDEBUG NODE_DEBUG NODE_DEBUG_NATIVE USE_LOCAL

[[ ${E2E_UI_BASE_URL:-} =~ ^https://[a-zA-Z0-9.-]+$ && ${E2E_DEMO_BASE_URL:-} =~ ^https://[a-zA-Z0-9.-]+$ ]]
work=$(mktemp -d "${RUNNER_TEMP:?}/jobdeck-e2e.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
printf '%s' "${ACCESS_TOKEN:?}" > "$work/access-token"
unset ACCESS_TOKEN

cloud() {
    CLOUDSDK_CONFIG="$work/gcloud" \
        gcloud --quiet --access-token-file="$work/access-token" "$@" 2>/dev/null
}

if ! secret=$(cloud secrets versions access 1 --project="${PROJECT_ID:?}" --secret=test-user-client-secret) || [[ -z $secret ]]; then
    printf '%s\n' 'Production E2E: setup failed'
    exit 1
fi

for attempt in 1 2; do
    attempt_dir="$work/$attempt"
    mkdir -p "$attempt_dir/traces"
    # Raw test output and traces never go to GitHub.
    if E2E_TEST_USER_SECRET="$secret" E2E_TRACE_DIRECTORY="$attempt_dir/traces" \
        make cs-test > "$attempt_dir/test.log" 2>&1; then
        printf 'Production E2E: attempt %s: passed\n' "$attempt"
        exit 0
    fi

    printf 'Production E2E: attempt %s: failed\n' "$attempt"
    destination="${GITHUB_RUN_ID:?}/${GITHUB_RUN_ATTEMPT:?}/${work##*/}/$attempt"
    upload_failed=false
    for file in "$attempt_dir/test.log" "$attempt_dir"/traces/*.zip; do
        [[ -f $file ]] || continue
        # gcloud storage cp with an object path requires list permission.
        if ! curl --disable --fail --silent --max-time 60 --output /dev/null \
            --header @- --header 'Content-Type: application/octet-stream' --data-binary "@$file" \
            "https://storage.googleapis.com/upload/storage/v1/b/${TRACE_BUCKET:?}/o?uploadType=media&name=$destination/${file##*/}&ifGenerationMatch=0" \
            <<< "Authorization: Bearer $(<"$work/access-token")"; then
            upload_failed=true
        fi
    done
    if [[ $upload_failed == true ]]; then
        printf 'Production E2E: attempt %s: diagnostics upload incomplete\n' "$attempt"
    fi
done
exit 1
