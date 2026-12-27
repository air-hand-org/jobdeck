# Production feature flags

`flags.json` is the shared production document for admin-ui and service evaluators. Demo is the first reader, not the owner. The initial file contains only the demo flag. Never use the seed to update a live document: preserve unrelated keys and metadata. Restoring a generation rolls back **all** flags; to undo one change, edit only that key in the current version.

Until admin-ui is deployed, only the designated project administrator should run these commands. Before first use, check inherited project and bucket IAM for other object writers, including basic roles and group membership. Stop if any unapproved writer has access. Bootstrap grants no writer and does not manage the live object.

From this directory, set `PROJECT` to the production project ID and initialize once after bootstrap Apply:

```sh
uri="gs://${PROJECT:?}-feature-flags/flags.json"
gcloud storage cp flags.json "$uri" --content-type=application/json --if-generation-match=0
```

For an update, capture the generation **before** editing. Work in a private temporary directory. Review the complete diff and validate the flag document before publishing.

```sh
current=$(gcloud storage objects describe "$uri" --format='value(generation)')
gcloud storage cp "$uri#${current:?}" original.json
cp original.json next.json
# Edit next.json, then review it against original.json.
gcloud storage cp next.json "$uri" --content-type=application/json --if-generation-match="${current:?}"
```

For recovery, select a known-good generation from the listing, set `good` to its number, and copy it forward as a new live version. Archived versions become eligible for deletion after 30 days.

```sh
gcloud storage ls --all-versions "$uri"
current=$(gcloud storage objects describe "$uri" --format='value(generation)')
gcloud storage cp "$uri#${good:?}" restore.json
# Inspect restore.json before publishing.
gcloud storage cp restore.json "$uri" --content-type=application/json --if-generation-match="${current:?}"
```

On any error stop. On HTTP 412, fetch and review the new live version rather than retrying blindly. After each operation, check the new generation and contents. In Logs Explorer, filter for `log_id("cloudaudit.googleapis.com/data_access")`, `resource.type="gcs_bucket"`, the exact `resource.labels.bucket_name` and `protoPayload.resourceName` ending in `/objects/flags.json`. Match successful writes by `timestamp`, `protoPayload.methodName` and `protoPayload.authenticationInfo.principalEmail`. Keep identities and raw audit records private.
