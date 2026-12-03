#!/usr/bin/env bash
set -euo pipefail
set +x
umask 077
ulimit -c 0
unset DEBUG PWDEBUG NODE_DEBUG NODE_DEBUG_NATIVE USE_LOCAL

# Keep the access token out of the test process and command-line arguments.
authorization="Authorization: Bearer ${ACCESS_TOKEN:?}"
unset ACCESS_TOKEN
[[ ${E2E_UI_BASE_URL:-} =~ ^https://[a-zA-Z0-9.-]+$ && ${E2E_DEMO_BASE_URL:-} =~ ^https://[a-zA-Z0-9.-]+$ ]]
assembly="$PWD/tests/e2e/bin/Debug/net11.0/e2e.dll"
work=$(mktemp -d "${RUNNER_TEMP:?}/jobdeck-e2e.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"

cloud_request() {
    curl --disable --fail --silent --max-time 30 --header @- "$@" <<< "$authorization"
}

if ! secret=$(cloud_request "https://secretmanager.googleapis.com/v1/projects/${PROJECT_ID:?}/secrets/test-user-client-secret/versions/1:access" \
    | jq -er '.payload.data | select(type == "string" and length > 0) | @base64d'); then
    printf '%s\n' 'Authenticated jobs list: setup failed'
    exit 1
fi
[[ -n $secret ]]

for attempt in 1 2; do
    rm -rf -- playwright-traces
    # The raw test output and trace can both contain credentials.
    if E2E_TEST_USER_SECRET="$secret" E2E_TRACE_DIRECTORY="$work/playwright-traces" dotnet "$assembly" \
        --filter-method e2e.Tests.SimpleBrowserTest.CanGotoJobsPageWithLogin >test.log 2>&1; then
        printf 'Authenticated jobs list: attempt %s: passed\n' "$attempt"
        exit 0
    fi

    printf 'Authenticated jobs list: attempt %s: failed\n' "$attempt"
    trace=playwright-traces/SimpleBrowserTest.CanGotoJobsPageWithLogin.zip
    object="${GITHUB_RUN_ID:?}/${GITHUB_RUN_ATTEMPT:?}/${work##*/}/$attempt.zip"
    if [[ ! -s $trace ]] || ! cloud_request --output /dev/null --header 'Content-Type: application/zip' \
        --data-binary "@$trace" \
        "https://storage.googleapis.com/upload/storage/v1/b/${TRACE_BUCKET:?}/o?uploadType=media&name=$object&ifGenerationMatch=0"; then
        printf 'Authenticated jobs list: attempt %s: trace unavailable\n' "$attempt"
    fi
done
exit 1
