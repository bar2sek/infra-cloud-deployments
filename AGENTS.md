# Agent Guidelines: infra-cloud-deployments

This repo follows the vault-wide rules in the root `AGENTS.md` (if opened standalone: never run `git commit` or `git push`, treat the repo as public-by-default with zero secrets/PII, and keep OpenBoard board `CLOUD` synced). Rules specific to this repo:

## 1. Repository Boundary (Critical)
* This repo is the **execution plane**; `personal-technology` is the **homelab + workstation plane**.
* Cloud resources provisioned by CI/CD against AWS, Azure, or Cloudflare belong here in `terraform/<provider>/`.
* On-premises Talos/Kubernetes/UniFi state, `nix-mac`, and the GitHub governance module (`bootstrap/github/`) stay in `personal-technology`. Never duplicate a resource across both repos—pick the plane that owns its lifecycle.

## 2. Authentication, Secrets & Sanitization
* **Zero Static Credentials Invariant:** All authentication uses **OIDC Workload Identity Federation** (`token.actions.githubusercontent.com`). Never introduce `ARM_CLIENT_SECRET`, AWS access keys, or long-lived passwords into GitHub Secrets. Identity is minted per-job, short-lived, and scoped to the `production` environment subject claim.
* **Account ID Sanitization:** The AWS account ID must never appear in tracked files. The state bucket name embeds it, so `terraform/aws/providers.tf` uses a **partial backend configuration**—`bucket` is omitted and injected at init time (locally from a gitignored `backend.hcl`; in CI from the `AWS_TF_STATE_BUCKET` secret).
* **Variables vs. Secrets:** The deciding question is *would this value be unsafe in a public log?*, not *does it grant access?* Anything embedding the AWS account ID (role ARNs, state bucket) or personal data (emails) is a **secret**. Other OIDC identifiers (Azure client/tenant/subscription IDs, regions, Cloudflare IDs) stay **variables** to preserve Terraform drift detection. Set `mask-aws-account-id: true` on every `configure-aws-credentials` step. Manage these values in `personal-technology/bootstrap/github` (never by hand in the GitHub UI) and declare them at both repository and environment scope so PR `plan` jobs can read them.

## 3. Terraform, IAM & CI/CD Standards
* **Remote State Only:** State is never local. AWS and Cloudflare use an S3 backend with native S3 state locking (`use_lockfile = true`); Azure uses an AzureRM Blob Storage backend. Never commit `*.tfstate` or add a local backend.
* **AWS Resource Naming Convention:** Resources follow `<abbrev>-aws-<product>-<env>-<region-code>-<iteration>` (e.g. `s3-aws-backups-prod-use2-001`), composed in `terraform/aws/locals.tf`. IAM roles follow `role-aws-<purpose>-<env>-admin`. Extend `locals` rather than hardcoding names inline.
* **Least-Privilege IAM:** Prefer customer-managed policies scoped to the exact actions required over AWS-managed catch-all policies. Document the *why* for each granted action.
* **Deployment Lifecycle Gates:** `pull_request` runs `fmt -check` → `init` → `validate` → speculative `plan` (state unmutated). `push` to `main` triggers the protected `production` GitHub Environment and runs `apply`. Never bypass the PR plan gate.
* **Provider Cache Hygiene:** `.terraform/` directories must stay gitignored and must never materialize inside the Google Drive–synced vault. Run Terraform via `just tf-init|tf-plan|tf <provider>`, which keeps `TF_DATA_DIR` under `~/.terraform-data/infra-cloud-deployments/`. If a stray `terraform/*/.terraform` appears, delete it.
