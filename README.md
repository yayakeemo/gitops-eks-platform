# gitops-eks-platform

A production-style Kubernetes platform on AWS, built step by step: containers, CI/CD, Terraform, EKS and GitOps with ArgoCD.

> **Status:** Phase 5 of 6 (GitOps) complete. See the [roadmap](docs/roadmap.md) for details.

## Why this exists

I'm a cloud architect with a background in OCI and Azure. I'm building this to get hands-on with the AWS and Kubernetes stack I design around, and to document the decisions along the way. The demo app is deliberately trivial. The platform around it is the point.

## Architecture (Phase 5 complete)

**CI/CD + GitOps Pipeline:**
- **Source Control:** GitHub (commits trigger the pipeline)
- **CI:** GitHub Actions (test, build, scan, push to ghcr.io)
  - Automatically updates deployment manifests with new image tags
  - Commits changes back to repo with [skip ci] flag
- **Infrastructure as Code:** Terraform (VPC, EKS, ECR, IAM, S3 state backend)
- **CD:** ArgoCD with app-of-apps pattern (dev and prod environments from Git)
  - Watches GitHub repo for manifest changes
  - Automatically syncs changes to EKS cluster
  - Git commit = automatic deployment (zero manual kubectl apply)

**Components built:**
- AWS: VPC (2 subnets in different AZs), EKS cluster, ECR, IAM roles
- Kubernetes: Deployments, Services, Ingress (with 2 replicas per env)
- Kustomize: Base manifests + overlays for dev/prod environments
- Automation: GitHub Actions CI + ArgoCD CD (fully automated pipeline)

**Phase 6 (remaining):**
- external-secrets, Prometheus/Grafana, Karpenter, Kyverno, ADRs, cost notes

## Progress

| Phase | Topic | Status |
|---|---|---|
| 1 | Docker: multi-stage build, non-root user, image scanning | ✅ Complete |
| 2 | CI/CD with GitHub Actions (test, build, scan, push) | ✅ Complete |
| 3 | AWS + Terraform (VPC, EKS, ECR, IAM, S3 backend) | ✅ Complete |
| 4 | Kubernetes basics on kind (Deployments, Services, Ingress) | ✅ Complete |
| 5 | EKS + ArgoCD (GitOps with app-of-apps, dev/prod environments) | ✅ Complete |
| 6 | Production hardening (external-secrets, monitoring, policies, ADRs) | Not started |

## Repo layout

```
app/             Demo Flask service (/, /healthz, /version)
tests/           Unit tests
Dockerfile       Multi-stage, non-root image
docs/            Roadmap, learning log, architecture decision records (ADRs)
terraform/       (phase 3+) Infrastructure as code
k8s/             (phase 4+) Kubernetes manifests / Helm charts
.github/         (phase 2+) CI workflows
```

## Quick start

Requires Python 3.13 and Docker.

```bash
make install          # create a virtualenv and install dependencies
make test             # run unit tests
make build            # build the container image
make run-container    # run it on http://localhost:8080
curl localhost:8080/healthz
make scan             # scan the image with Trivy (HIGH and CRITICAL fail the build)
```

## Design decisions

Decisions and trade-offs are recorded as ADRs in [docs/adr](docs/adr). A running log of what I learned and what broke is in [docs/learning-log.md](docs/learning-log.md).

## Cost

Phases 1 to 4 cost almost nothing. EKS adds about $73/month for the control plane plus nodes, so the cluster is built entirely from Terraform and destroyed after each working session.

## License

MIT
