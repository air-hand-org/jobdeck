module.exports = async ({ github, context }) => {
  if (context.eventName === 'issue_comment') {
    if (context.payload.action !== 'created' || !context.payload.issue?.pull_request ||
        context.payload.comment?.body !== '/review') {
      return null;
    }
    const { data: access } = await github.rest.repos.getCollaboratorPermissionLevel({
      ...context.repo,
      username: context.payload.comment.user.login,
    });
    if (!['write', 'maintain', 'admin'].includes(access.permission) && !access.user?.permissions?.push) {
      return null;
    }
    await github.rest.pulls.get({ ...context.repo, pull_number: context.payload.issue.number });
    return true;
  }
  if (context.eventName !== 'pull_request') {
    return null;
  }
  const eventPr = context.payload.pull_request;
  const repositoryName = `${context.repo.owner}/${context.repo.repo}`;
  if (eventPr?.head.repo?.full_name !== repositoryName) {
    return null;
  }
  const { repository } = await github.graphql(`
    query ReviewEligibility($owner: String!, $repo: String!, $number: Int!) {
      repository(owner: $owner, name: $repo) {
        pullRequest(number: $number) {
          state
          merged
          isDraft
          autoMergeRequest { enabledAt }
          headRepository { nameWithOwner }
          headRefOid
          mergeQueueEntry { id }
        }
      }
    }
  `, { ...context.repo, number: eventPr.number });
  const pr = repository?.pullRequest;
  if (!pr || pr.state !== 'OPEN' || pr.merged || pr.isDraft ||
      pr.autoMergeRequest !== null || pr.mergeQueueEntry !== null ||
      pr.headRepository?.nameWithOwner !== repositoryName || pr.headRefOid !== eventPr.head.sha) {
    return null;
  }
  return true;
};
