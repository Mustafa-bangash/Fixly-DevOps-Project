# Retired self-hosted deployment proposal — do not register

The repository is public and personally owned. GitHub runner groups are an
organization/enterprise capability, so the previous `fixly-trusted` group and
selected-workflow configuration cannot be enforced for this repository. A label,
`if: main` condition or environment does not prevent a modified PR workflow from
requesting a repository-level runner. See [GitHub runner groups](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/manage-access)
and [GitHub security guidance](https://docs.github.com/en/actions/reference/security/secure-use).

The active workflow now contains **only GitHub-hosted jobs**. It validates PRs,
builds and scans images, and publishes trusted main images with a release summary.
It does not deploy to the cluster. No runner was registered or started.

`fixly-runner.service.example` is retained as an inactive historical proposal;
**do not install or start it for this repository**. `rbac.yaml` remains a scoped
namespace identity usable for controlled operator deployment checks. It is not a
Flux installation or a promise of safe hostile-code isolation: workload creation
and exec can indirectly access application Secrets. Do not provide admin
kubeconfigs, Docker socket access or cluster credentials to GitHub-hosted CI.

The recommended free replacement is [pull-based GitOps](../../docs/GITOPS-PROPOSAL.md).
Flux/Helm migration sequencing, trust verification, scoped access and the health
check Job require implementation and review before automatic deployment is enabled.
Local Linux deployment/verification scripts and Windows scripts remain available.
Keep DB/JWT/integration Secrets private in the cluster; never regenerate passwords
against the existing PVC. Bootstrap and backup/restore remain operator operations.
