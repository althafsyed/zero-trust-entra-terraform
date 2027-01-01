# Setup

Commands are for Windows PowerShell. Steps 2 and 3 run locally, the policies and PIM settings are deployed by the pipeline.

Requirements: a tenant with P2, an Azure subscription, Terraform 1.11+, Azure CLI, Git, GitHub CLI.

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

The passwords and MFA aren't needed until step 7. If the file gets lost, reset them in the admin center. Microsoft enforces MFA on its admin portals for [emergency accounts too](https://learn.microsoft.com/en-us/entra/identity/role-based-access-control/security-emergency-access), so a password alone will not get you in.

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

Sign in as a Global Administrator.

```powershell
az login --tenant YOUR-TENANT.onmicrosoft.com
cd bootstrap\identity
Copy-Item terraform.tfvars.example terraform.tfvars
terraform init
terraform plan "-out=bootstrap.tfplan"
terraform apply bootstrap.tfplan
```

Fill in `terraform.tfvars` before the plan. The IDs come from:

```powershell
az ad user show --id breakglass-01@YOUR-TENANT.onmicrosoft.com --query id --output tsv
gh api repos/OWNER/REPO --jq '{owner_id: .owner.id, repository_id: .id}'
```

If your repository was created before 15 July 2026, check which [subject format](https://learn.microsoft.com/entra/workload-id/workload-identities-github-immutable-subjects) it uses. Set `use_immutable_subject = false` for the older, name-based one.

The state file stays on your computer. Keep a private backup. It holds object IDs but no credentials.

Then add `pat.pilot` to the `ZT-Pilot-Users` group.

## 3. Create the state storage

The subscription has to be in the same tenant as the pipeline identities, otherwise Azure can't give them access. Run this as an account with Owner on the subscription.

The storage account name has to be globally unique, 3 to 24 lowercase letters and digits.

```powershell
cd ..\state-storage
$env:ARM_SUBSCRIPTION_ID = az account show --query id --output tsv
az provider register --namespace Microsoft.Storage --wait
$ids = terraform "-chdir=../identity" output -json principal_object_ids | ConvertFrom-Json
@{ storage_account_name = 'YOURUNIQUENAME'; location = 'centralindia'; principal_object_ids = $ids } |
    ConvertTo-Json | Set-Content -Encoding ascii terraform.tfvars.json
terraform init
terraform plan "-out=storage.tfplan"
terraform apply storage.tfplan
```

On a new subscription the apply fails with `MissingSubscriptionRegistration` if the `Microsoft.Storage` provider isn't registered first.

Then add an empty state file for each environment. The plan identity is read-only, and `terraform init` tries to write one if it's missing, which fails with `AuthorizationPermissionMismatch`. Owner doesn't include access to the blobs, so this gives your account that role for a few minutes. The role can take up to 10 minutes to work.

```powershell
$account = 'YOURUNIQUENAME'
$me = az ad signed-in-user show --query id --output tsv
$scope = az storage account show --name $account --query id --output tsv
az role assignment create --assignee-object-id $me --assignee-principal-type User --role "Storage Blob Data Contributor" --scope $scope --output none

foreach ($name in 'dev', 'prod') {
    $state = "$env:TEMP\empty-$name.tfstate"
    @{ version = 4; terraform_version = '1.17.3'; serial = 1; lineage = "$(New-Guid)"; outputs = @{}; resources = @() } |
        ConvertTo-Json | Set-Content -Encoding ascii $state
    az storage blob upload --account-name $account --container-name "tfstate-$name" --name terraform.tfstate --file $state --auth-mode login --output none
}
```

If the upload is refused, wait a few minutes and run the loop again. It won't replace a state file that already exists. Remove the role afterwards:

```powershell
az role assignment delete --assignee $me --role "Storage Blob Data Contributor" --scope $scope
```

## 4. Protect the repository

Do this before step 6, otherwise nothing stops an unapproved apply.

1. Create the environments `dev` and `prod` under **Settings > Environments**.
2. On both, limit deployment branches to `main`.
3. On `prod`, add a required reviewer.
4. Add a ruleset for `main` that requires a pull request and the CI checks.

On GitHub Free this only works for public repositories.

## 5. Add the secrets

```powershell
$c = terraform "-chdir=../identity" output -json client_ids | ConvertFrom-Json
$tenant = az account show --query tenantId --output tsv
$alex = 'alex.admin@YOUR-TENANT.onmicrosoft.com'
$dev  = @{ eligible_admins = @{ alex = @{ user_principal_name = $alex; groups = @('reports-reader') } } } | ConvertTo-Json -Depth 5 -Compress
$prod = @{ eligible_admins = @{ alex = @{ user_principal_name = $alex; groups = @('conditional-access-admin') } } } | ConvertTo-Json -Depth 5 -Compress

$file = "$env:TEMP\zt-secrets.env"
Set-Content -Encoding ascii -Path $file -Value @(
    "AZURE_TENANT_ID=$tenant"
    "AZURE_PLAN_CLIENT_ID=$($c.plan)"
    "AZURE_APPLY_DEV_CLIENT_ID=$($c.'apply-dev')"
    "AZURE_APPLY_PROD_CLIENT_ID=$($c.'apply-prod')"
    "TFSTATE_STORAGE_ACCOUNT=YOURUNIQUENAME"
    "TFVARS_DEV='$dev'"
    "TFVARS_PROD='$prod'"
)
```

Check the file before uploading it. This should print `7 good lines, 0 hidden characters`:

```powershell
$guid = '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}'
$good = @(Get-Content $file | Where-Object { $_ -cmatch "^AZURE_[A-Z_]+=$guid$|^TFSTATE_STORAGE_ACCOUNT=[a-z0-9]{3,24}$|^TFVARS_(DEV|PROD)='\{[ -~]+\}'$" }).Count
$odd = @([IO.File]::ReadAllBytes($file) | Where-Object { $_ -gt 126 }).Count
"$good good lines, $odd hidden characters"
```

Then upload it, delete it, and list the names:

```powershell
gh secret set --env-file $file
Remove-Item $file
gh secret list
```

Don't pipe values into `gh secret set` from Windows PowerShell. Depending on the console encoding it can add a byte order mark, which gets saved as part of the secret, and the Azure sign-in then fails.

These are identifiers, not credentials. They are secrets only so GitHub masks them in logs.

## 6. Deploy

```powershell
gh variable set PIPELINE_ENABLED --body true
gh workflow run Deploy
gh run watch
```

Dev is applied first, then prod waits for approval. Every policy is report-only, so nothing changes for users yet.

Deploying from a local machine with `az login` doesn't work reliably here. The Azure CLI app [isn't authorized](https://github.com/Azure/azure-cli/issues/33062) for the Conditional Access and PIM permissions in Microsoft Graph. The pipeline identities have exactly the ones they need.

## 7. Enforce policies one at a time

Before turning off security defaults or enforcing anything:

- both emergency accounts have a saved password and a passkey
- both have signed in successfully with the passkey
- the test users have a password and MFA

1. Review report-only results under **Entra admin center > Conditional Access > Insights and reporting**, or on individual sign-in log entries.
2. Register a passkey for every admin before you enforce CA003.
3. Turn off security defaults immediately before you enforce the first policy. The two cannot be used together. Start with CA001 and CA002, so there is no gap in protection.
4. Add the policy key to `enforced_policies` in the environment's `main.tf`, and open a pull request.
5. Test with `pat.pilot` before you go on to the next policy. Changes aren't instant: in prod, a sign-in 20 minutes after the apply didn't list the new policies yet, and one after 30 minutes did.

## If you are locked out

1. Sign in with an emergency account. No policy here applies to it.
2. In Conditional Access, set the faulty policy to report-only.
3. Fix the code. The daily drift check will report the difference until you do.
4. Record the use of the emergency account, and check its sign-in log.

## Clean up

Run `terraform destroy` in `environments/prod` and `environments/dev`, then in the bootstrap folders. The emergency group and the state storage account have `prevent_destroy` set, so remove that line first.
