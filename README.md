# 🚀 Infrastructure Cloud Deployments (`infra-cloud-deployments`)

This repository serves as the dedicated, automated GitOps deployment engine for hybrid multi-cloud infrastructure (Microsoft Azure, AWS, and Cloudflare), decoupled from local workstations and the architecture documentation vault.

---

## 🔒 Security Architecture: Zero-Trust OIDC Federation

This repository operates strictly on **OpenID Connect (OIDC) Workload Identity Federation**:

1. **Zero Static Credentials**: No `ARM_CLIENT_SECRET`, AWS Access Keys, or permanent passwords are saved in GitHub Secrets.
2. **Ephemeral Identity Minting (Azure)**:
   * Each workflow job requests a cryptographic JSON Web Token (JWT) directly from `token.actions.githubusercontent.com`.
   * Microsoft Entra ID validates the signature and the subject claim against one of two app registrations, so a pull request can never borrow apply rights:
     * **Plan app** (`app-azure-github-actions-plan-prod-001`): subjects `…:pull_request` and `…:ref:refs/heads/main`. Reader on the landingzones and sandbox management groups, Storage Blob Data Reader on the state container.
     * **Apply app** (`app-azure-github-actions-apply-prod-001`): subject `…:environment:production` only. Contributor on the same management groups, Storage Blob Data Contributor on the state container.
   * Entra ID mints a short-lived OAuth access token for that app. Neither app holds any role on the platform management groups: platform and governance are applied by an admin, from the `personal-technology` bootstrap roots.
3. **Ephemeral Identity Minting (AWS)**:
   * The same GitHub-issued JWT is exchanged with AWS STS via `aws-actions/configure-aws-credentials`.
   * AWS validates the token against the GitHub OIDC identity provider and assumes the role referenced by the `AWS_ROLE_TO_ASSUME` secret, returning temporary STS credentials.
4. **Auditability & Traceability**:
   * Every Azure resource modification links directly to the specific GitHub Actions execution, pull request ID, and Git commit hash in Azure Activity Logs.
   * AWS resources carry `default_tags` (`Environment`, `ManagedBy = github-actions`, `Repository`) so every object traces back to this pipeline, with API-level attribution in CloudTrail.

---

## 📁 Repository Structure

```
.
├── Justfile                        # Local init/validate/plan (no apply: CI owns it); keeps .terraform/ out of the vault
├── .github/
│   └── workflows/
│       ├── azure-deploy.yml        # Azure CI/CD pipeline (Lint, Plan, Apply)
│       ├── aws-deploy.yml          # AWS CI/CD pipeline (Lint, Plan, Apply)
│       └── cloudflare-deploy.yml   # Cloudflare CI/CD pipeline (Lint, Plan, Apply)
├── terraform/
│   ├── azure/                      # Azure cloud infrastructure & workloads
│   │   ├── providers.tf            # Azure provider & AzureRM remote state backend
│   │   ├── main.tf                 # Cloud resources & network landing zones
│   │   ├── variables.tf            # Input variable definitions
│   │   └── outputs.tf              # Resource outputs
│   ├── aws/                        # AWS cloud infrastructure & workloads
│   │   ├── providers.tf            # AWS provider, S3 backend & native S3 lockfile
│   │   ├── locals.tf               # Canonical resource naming convention
│   │   ├── main.tf                 # S3 backup bucket (+ lifecycle) & EKS connector IAM role
│   │   ├── variables.tf            # Input variable definitions
│   │   ├── outputs.tf              # Resource outputs
│   │   └── .terraform.lock.hcl     # Pinned provider checksums (tracked)
│   └── cloudflare/                 # Cloudflare DNS, DDNS, Email Routing & Edge Redirects
│       ├── providers.tf            # Cloudflare provider & S3 backend with native S3 locking
│       ├── main.tf                 # VPN DDNS record & AWS IAM Identity Center edge redirect
│       ├── email-routing.tf        # Email Routing rules for AWS account root aliases
│       ├── variables.tf            # Input variable definitions
│       ├── outputs.tf              # Hostname outputs
│       └── .terraform.lock.hcl     # Pinned provider checksums (tracked)
├── docs/                           # Automated architecture diagrams & documentation
│   ├── bedrock-knowledge-base.md   # Archived: retired Bedrock KB design (historical)
│   ├── cloudflare-access.md        # Archived: retired Cloudflare Access MFA design (historical)
│   ├── architecture-aws.svg        # Auto-generated AWS topology
│   ├── architecture-azure.svg      # Auto-generated Azure topology
│   └── architecture-cloudflare.svg # Auto-generated Cloudflare topology
└── README.md
```

> [!NOTE] Resource Naming Convention
> AWS resources are composed in `terraform/aws/locals.tf` following `<abbrev>-aws-<product>-<env>-<region-code>-<iteration>` (e.g. `s3-aws-backups-prod-use2-001`). IAM roles follow `role-aws-<purpose>-<env>-admin`. Extend the `locals` block rather than hardcoding names inline.

> [!WARNING] Local Provider Cache
> Running `terraform init` locally materializes `.terraform/` directories containing provider binaries that can exceed **600 MB per provider**. These are gitignored, but if this repository is cloned inside a cloud-synced folder, clear them after local plan sessions:
> ```bash
> rm -rf terraform/*/.terraform
> ```

---

## 🗺️ Live Cloud Architecture & Topology

These topology diagrams are **generated on every plan and deployment** by GitHub Actions using [Inframap](https://github.com/cycloidio/inframap) (version- and checksum-pinned) and Graphviz, and published as a downloadable **workflow artifact**.

> [!NOTE]
> CI never commits to `main`. Branch protection applies to everyone, including admins and the CI bot, and the apply jobs hold production cloud credentials with a read-only repository token. To refresh the diagrams committed here, download the artifact from the latest run and include it in a pull request.

### 1. Amazon Web Services (AWS)
![AWS Architecture](docs/architecture-aws.png)
*Vector source:* [`docs/architecture-aws.svg`](docs/architecture-aws.svg)

**Amazon Bedrock Knowledge Base:** retired 2026-11-09. The archived design is in [docs/bedrock-knowledge-base.md](docs/bedrock-knowledge-base.md) and [docs/bedrock-guardrail.md](docs/bedrock-guardrail.md).

### 2. Microsoft Azure
![Azure Architecture](docs/architecture-azure.png)
*Vector source:* [`docs/architecture-azure.svg`](docs/architecture-azure.svg)

### 3. Cloudflare DNS, DDNS, Email Routing & Edge Redirects
![Cloudflare Architecture](docs/architecture-cloudflare.png)
*Vector source:* [`docs/architecture-cloudflare.svg`](docs/architecture-cloudflare.svg)

**Cloudflare Tunnel & Zero Trust Access:** retired 2027-01-01 after cutting personal remote access over to UDM-Pro native WireGuard (`vpn.bar2sek.com`). Cloudflare now manages only DNS/DDNS, Email Routing, Let's Encrypt DNS-01 validation, and the `aws.bar2sek.com` edge redirect, with zero public ingress into the homelab. The archived Access policy design is in [docs/cloudflare-access.md](docs/cloudflare-access.md).



---

## 🚦 Deployment Lifecycle & Protection Gates

All deployment pipelines (`azure-deploy.yml`, `aws-deploy.yml`, and `cloudflare-deploy.yml`) follow an identical two-stage gate:

* **Pull Request (`pull_request`)**:
  * Runs `terraform fmt -check`, `terraform init`, and `terraform validate`.
  * Runs a speculative `terraform plan` and outputs the planned changes into the PR review summary.
  * State remains unmutated (read-only execution).
* **Merge to Main (`push`)**:
  * Triggers the `production` GitHub Environment.
  * Waits for a **required reviewer** (the owner; admin bypass disabled), and only runs from protected branches. The approval is the second look between "merged" and "changed the cloud", because `main` needs a PR but 0 approvals.
  * Applies are serialised per cloud with `concurrency` (`cancel-in-progress: false`), so a second merge queues instead of interrupting an apply.
  * Executes `terraform apply -auto-approve` to deploy changes.
  * Automatically records deployment history in GitHub Deployments dashboard.

> [!NOTE]
> **Azure is gated until a workload subscription exists.** The CI identities hold roles only on the landingzones and sandbox management groups, which contain no subscription yet (Phase 4). While the `AZURE_SUBSCRIPTION_ID` variable is unset, the Azure plan and apply jobs are skipped, and a **Deployment Target Check** job posts a notice explaining why. To enable Azure CI, set `azure_subscription_id` in `personal-technology` `bootstrap/github` and apply it.

> [!IMPORTANT]
> Never bypass the PR plan gate by pushing directly to `main`. The speculative plan is the only review surface between a code change and a mutated cloud resource.

---

## 🗄️ Remote State Backends

State is **never** stored locally or committed to Git.

| Plane | Backend | Locking |
| :--- | :--- | :--- |
| AWS (`terraform/aws/`) | S3 bucket, server-side encrypted, key `aws-workloads/terraform.tfstate` (`us-east-2`) | **Native S3 lockfile** (`use_lockfile = true`) |
| Azure (`terraform/azure/`) | Blob container `tfstate` in `stazutfciprodcus001`, key `azure-workloads/terraform.tfstate`. Entra ID auth only (shared keys off). Data plane only: no resource group or subscription in the backend, so CI needs no management-plane role on the state account. | Native blob lease (apply only; PR plans run `-lock=false` with Blob Data Reader) |
| Cloudflare (`terraform/cloudflare/`) | S3 bucket, server-side encrypted, key `cloudflare-workloads/terraform.tfstate` (`us-east-2`) | **Native S3 lockfile** (`use_lockfile = true`) |

---

## 🧰 Running Terraform Locally

Use the Justfile from the repo root: `just tf-init <provider>`, `just tf-plan <provider>` (always `-lock=false`, so it never blocks a CI apply), `just tf <provider> <subcommand>`. It sets `TF_DATA_DIR` to `~/.terraform-data/infra-cloud-deployments/<provider>` and shares provider binaries through `TF_PLUGIN_CACHE_DIR` (`~/.terraform.d/plugin-cache`), so no `.terraform/` directory is created inside the Google Drive–synced vault (check: `find . -name .terraform` prints nothing). It passes `-backend-config=backend.hcl` automatically and re-runs `init` whenever the data dir is missing or was initialised without a backend. Needs a live `aws login` session (`AWS_PROFILE` defaults to `terraform`).

---

## 📌 Provider Versions & Upgrades

`providers.tf` sets the allowed range; the committed `.terraform.lock.hcl` pins the **exact** version and its checksums, so CI and laptops always run the same provider binary.

| Plane | Constraint | Why |
| :--- | :--- | :--- |
| AWS | `~> 6.27` | Floor set when Bedrock Knowledge Bases needed S3 Vectors (retired 2026-11-09); kept to avoid an unrelated provider change |
| Azure (`azurerm`) | `~> 4.0` (Terraform `>= 1.10.0`, CI pins 1.10.5) | 4.x baseline. `resource_provider_registrations = "none"`, because the Reader-only plan identity can't register resource providers |

**Major-version upgrades ship alone**, in their own PR, before any feature that needs them. The PR plan must show `No changes`; if a later feature PR misbehaves, the upgrade is already ruled out.

```bash
# The Justfile keeps TF_DATA_DIR outside the synced vault and passes backend.hcl.
eval "$(aws configure export-credentials --format env)"
just tf-init aws -upgrade
# Record checksums for BOTH the macOS laptop and the Linux CI runners; a lock
# file with only one platform's hashes fails `terraform init` on the other.
just tf aws providers lock -platform=darwin_arm64 -platform=linux_amd64
just tf-plan aws                            # runs with -lock=false; expect: No changes
```

---

## ⚙️ Declarative Governance

This repository, its `production` environment, branch protection policies, and its Actions configuration are managed declaratively via Terraform from the `bootstrap/github/` module in the `personal-technology` repository.

Values are published at **two scopes**, because GitHub resolves lookups with precedence `environment > repository > organization`:

* **Repository scope** — the shared baseline. This is what the PR `plan` job reads; that job deliberately declares no `environment:`, since adding one would subject every pull request to the production approval gate.
* **Environment scope** — `production` overrides, and the extension point for future `staging`/`dev` environments.

| Name | Kind | Why |
| :--- | :--- | :--- |
| `AZURE_CLIENT_ID` | Variable | Identifier, not a credential: useless without a matching federated credential. **Differs by scope:** repo = plan app, `production` = apply app (same pattern as `AWS_ROLE_TO_ASSUME`) |
| `AZURE_TENANT_ID` | Variable | As above |
| `AZURE_SUBSCRIPTION_ID` | Variable | The workload subscription. **Unset until Phase 4**, which keeps the Azure jobs skipped |
| `AWS_ROLE_TO_ASSUME` | **Secret** | An ARN grants nothing on its own, but it embeds the AWS account ID, and Actions prints step inputs verbatim into the public logs |
| `AWS_REGION` | Variable | Non-sensitive |
| `AWS_TF_STATE_BUCKET` | **Secret** | Embeds the AWS account ID and is interpolated into a `run:` command, which Actions echoes verbatim into logs. A secret is masked to `***`; a variable is not. |
| `CLOUDFLARE_DESTINATION_EMAIL` | **Secret** | Personal email address (PII) |

> [!NOTE]
> Under OIDC there is no static credential to protect, so access is not the deciding factor. **Log exposure is:** this repository's Actions logs are public, and Actions prints step inputs and `run:` commands with values expanded. Anything that embeds the AWS account ID or personal data is a secret; other identifiers stay variables, which keeps them readable and lets Terraform detect drift (`github_actions_secret` is write-only, so Terraform tracks a hash and cannot see out-of-band edits made in the GitHub UI).
>
> As a second layer, both AWS credential steps set `mask-aws-account-id: true`, which masks the account ID in any later output, such as ARNs in Terraform plans and AWS error messages.

---

## 🧭 Repository Boundary

This repository is the cloud **execution plane**. Keep the split clean:

| Belongs here | Belongs in `personal-technology` |
| :--- | :--- |
| AWS / Azure / Cloudflare resources deployed by CI/CD | On-prem Talos, Kubernetes, Ceph, KubeVirt manifests |
| Pipeline-owned remote state and OIDC trust policies | UniFi network provisioning, Ansible playbooks |
| Cloud landing zones and IAM | `nix-mac` workstation state, GitHub governance modules |

Never define the same resource in both repositories—ownership follows whichever plane controls its lifecycle.

> [!IMPORTANT]
> **Guardrail exception: the backup bucket.** `terraform/aws/main.tf` owns the bucket, versioning, encryption, public-access block, and lifecycle. Its **guardrails** are owned by `personal-technology/bootstrap/aws` (applied only by an administrator): the bucket policy (TLS only, `*.age` objects only, no governance bypass), S3 Object Lock (governance, 30 days), and the write-only uploader identity. The CI apply role carries an explicit Deny on changing them. This is deliberate: a pipeline must not control the guardrails that protect against it. Do not add `aws_s3_bucket_policy` or `aws_s3_bucket_object_lock_configuration` for this bucket here. The apply would fail with `AccessDenied` anyway.
