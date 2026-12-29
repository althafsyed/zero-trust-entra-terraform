# Setup

Steps 1 to 4 deploy from a local machine. Steps 5 and 6 add the pipeline.

Requirements: a tenant with P2, Terraform 1.11+, Azure CLI, GitHub CLI.

## 1. Create the accounts

A PowerShell script creates these. Terraform does not, because their passwords would end up in its state file.

| Account | Purpose | Needs |
| --- | --- | --- |
| `breakglass-01`, `breakglass-02` | Emergency access | Permanent active Global Administrator, on the `.onmicrosoft.com` domain, each with its own passkey |
| `alex.admin` | Requests admin access | P2 licence, MFA registered |
| `sam.approver` | Approves requests | P2 licence, MFA registered |
| `pat.pilot` | Ordinary user for testing | P2 licence |

Run it as a Global Administrator, with your own domain and two-letter country code. The first run changes nothing and shows what would happen.

```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
cd scripts
.\New-LabUsers.ps1 -TenantDomain YOUR-TENANT.onmicrosoft.com -UsageLocation IN -WhatIf
.\New-LabUsers.ps1 -TenantDomain YOUR-TENANT.onmicrosoft.com -UsageLocation IN
```

The script looks up only these five usernames and asks before it touches one that already exists. Passwords go to `zt-lab-passwords.csv` in your user folder. Move them to a password manager, then delete the file.

Next, register MFA for each test user, and a passkey for each emergency account. Sign in once with each emergency account before you go on. Microsoft enforces MFA on its admin portals for [emergency accounts too](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access), so a password alone will not get you in.

### If the tenant already has users

| Step | Effect on existing users |
| --- | --- |
| Bootstrap | None. It creates new groups and assigns roles only to those groups. |
| Dev policies | None, unless you add someone to `ZT-Pilot-Users`. |
| Prod policies in report-only mode | Nobody is prompted or blocked. Results appear in the sign-in logs. |
| PIM | None. Existing admins keep the standing roles they have, so review those separately. |
| Turning off security defaults (step 7) | **Everyone** loses that protection, even if you enforce only a pilot policy. |
| Enforcing a prod policy (step 7) | **Everyone** is covered. People without MFA must register, and old mail clients or device code sign-ins stop working. |

Before step 7, note whether security defaults are on and which Conditional Access policies already exist. Every user covered by an enforced policy also needs a suitable licence: P1 for Conditional Access, and P2 for the risk-based CA004 and CA005.

## 2. Run the identity bootstrap

Sign in as a Global Administrator. `--allow-no-subscriptions` is needed if the tenant has no Azure subscription.

```sh
az login --tenant YOUR-TENANT.onmicrosoft.com --allow-no-subscriptions
cd bootstrap/identity
cp terraform.tfvars.example terraform.tfvars   # then fill it in
terraform init
terraform plan
terraform apply
```

Find the values for `terraform.tfvars` like this:

```sh
az ad user show --id breakglass-01@YOUR-TENANT.onmicrosoft.com --query id --output tsv
gh api repos/OWNER/REPO --jq '{owner_id: .owner.id, repository_id: .id}'
```

If your repository was created before 15 July 2026, check which [subject format](https://learn.microsoft.com/entra/workload-id/workload-identities-github-immutable-subjects) it uses. Set `use_immutable_subject = false` for the older, name-based one.

The state file stays on your computer. Keep a private backup. It holds object IDs but no credentials.

Then add `pat.pilot` to the `ZT-Pilot-Users` group.

## 3. Choose where state lives

**With an Azure subscription.** Needed for the pipeline.

```sh
cd bootstrap/state-storage
export ARM_SUBSCRIPTION_ID=YOUR-SUBSCRIPTION-ID
terraform init
terraform apply -var storage_account_name=YOURUNIQUENAME \
  -var "principal_object_ids=$(terraform -chdir=../identity output -json principal_object_ids)"
```

To deploy from your computer as well, give yourself the Storage Blob Data Contributor role on the storage account. Then create `backend.hcl` in each environment:

```hcl
storage_account_name = "YOURUNIQUENAME"
container_name       = "tfstate-dev" # or tfstate-prod
key                  = "terraform.tfstate"
```

**Without a subscription.** Create `backend_override.tf` in each environment. Git ignores it.

```hcl
terraform {
  backend "local" {}
}
```

## 4. Deploy dev from your computer

```sh
cd environments/dev
cp terraform.tfvars.example terraform.tfvars   # then fill it in
terraform init                                 # add -backend-config=backend.hcl when using Azure storage
terraform plan -out=dev.tfplan
terraform show -json dev.tfplan > plan.json && python3 ../../scripts/plan_guard.py check plan.json
terraform apply dev.tfplan
```

Do the same for prod. Every policy is in report-only mode, so nothing changes for users yet.

## 5. Protect the repository first

Do this before step 6, otherwise nothing stops an unapproved apply.

1. Create the environments `dev` and `prod` under **Settings > Environments**.
2. On both, limit deployment branches to `main`.
3. On `prod`, add a required reviewer.
4. Add a ruleset for `main` that requires a pull request and the CI checks.

On GitHub Free, required reviewers and rulesets work only for public repositories.

## 6. Switch the pipeline on

```sh
gh secret set AZURE_TENANT_ID
gh secret set AZURE_PLAN_CLIENT_ID         # client_ids["plan"] from bootstrap/identity
gh secret set AZURE_APPLY_DEV_CLIENT_ID    # client_ids["apply-dev"]
gh secret set AZURE_APPLY_PROD_CLIENT_ID   # client_ids["apply-prod"]
gh secret set TFSTATE_STORAGE_ACCOUNT
gh secret set TFVARS_DEV < dev.tfvars.json
gh secret set TFVARS_PROD < prod.tfvars.json
gh variable set PIPELINE_ENABLED --body true
```

These are identifiers, not credentials. They are secrets only so GitHub masks them in logs. The two `TFVARS` values hold the same settings as `terraform.tfvars`, written as JSON:

```json
{"eligible_admins": {"alex": {"user_principal_name": "alex.admin@YOUR-TENANT.onmicrosoft.com", "groups": ["reports-reader"]}}}
```

## 7. Enforce policies one at a time

1. Review report-only results under **Entra admin center > Conditional Access > Insights and reporting**, or on individual sign-in log entries.
2. Register a passkey for every admin before you enforce CA003.
3. Turn off security defaults immediately before you enforce the first policy. The two cannot be used together. Start with CA001 and CA002, so there is no gap in protection.
4. Add the policy key to `enforced_policies` in the environment's `main.tf`, and open a pull request.
5. Test with `pat.pilot` before you go on to the next policy.

## If you are locked out

1. Sign in with an emergency account. No policy here applies to it.
2. In Conditional Access, set the faulty policy to report-only.
3. Fix the code. The daily drift check will report the difference until you do.
4. Record the use of the emergency account, and check its sign-in log.

## Clean up

Run `terraform destroy` in `environments/prod` and `environments/dev`, then in the bootstrap folders. The emergency group and the state storage account have `prevent_destroy` set, so remove that line first.
