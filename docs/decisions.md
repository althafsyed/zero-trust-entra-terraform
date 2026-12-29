# Design decisions

## PIM for Groups, not PIM on roles

The `azuread` provider can manage activation rules for groups but not for directory roles. Using groups also means one activation can cover several roles later. The downside is that the groups themselves need protecting, so they are all role-assignable.

## Bootstrap runs locally

Creating role-assignable groups needs `RoleManagement.ReadWrite.Directory`, and anything holding that can make itself Global Admin. Adding a new admin group is therefore a manual step.

## Separate plan and apply identities

PRs use a read-only app. The apply apps only trust the `environment:` OIDC subject, so editing the workflow in a PR isn't enough to get write access. The subject uses GitHub's numeric owner and repo IDs, so it still can't be matched if the account name is ever reused.

## No plan artifact

Normally you'd save the plan and apply that file. Plans contain UPNs and object IDs, and artifacts on a public repo can be downloaded by anyone logged in to GitHub. The apply job plans again and compares a hash of the changes. If they differ it stops.

## Plan guard on top of the tests

The module tests don't help if someone adds a resource outside the modules. The guard checks the final plan. To remove a control on purpose, label the PR `security-exception` and run Deploy manually with `allow_weakening`.

## Dev and prod in one tenant

There is only one trial tenant. Dev policies have a `ZT-DEV` prefix and target the pilot group. Graph permissions are tenant-wide though, so the dev identity could change prod policies. Two tenants would fix that.

## Users are not in Terraform

Their passwords would end up in state. `scripts/New-LabUsers.ps1` creates them instead.

## CA005 uses password change

Microsoft recommends the newer "Require risk remediation" control. `azuread` 3.10 doesn't support it.
