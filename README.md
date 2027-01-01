# zero-trust-entra-terraform

Terraform for Conditional Access and PIM in a Microsoft Entra ID lab tenant, deployed with GitHub Actions over OIDC (no client secrets).

It manages:

- 8 Conditional Access policies, report-only until enforced
- admin roles through PIM for Groups, so nobody except the break-glass accounts needs a standing role
- the pipeline's own app registrations, with separate read-only and write identities

Dev and prod are deployed to the lab tenant through the pipeline. CA001 (MFA), CA002 (legacy authentication) and CA006 (device code flow) are enforced in both, and replace security defaults. The other five are still report-only. Five of the twelve [attack tests](docs/attack-tests.md) have been run and passed: stolen password, device code phishing, two PIM tests and emergency access. All the screenshots are in [docs/evidence.md](docs/evidence.md).

![Conditional Access policies, three enforced in dev and prod](docs/screenshots/17-policies-enforced.png)

## How it fits together

```mermaid
flowchart LR
  admin[Global Admin] -->|run once| boot[bootstrap/]
  pr[PR] -->|read-only| plan[plan + guard]
  main[main] --> plan
  plan --> gate{approval}
  gate -->|write| apply[apply]
  boot --> entra[(Entra ID)]
  apply --> entra
  drift[daily drift check] -.-> entra
```

`bootstrap/` creates the role-assignable groups and the pipeline identities. It runs locally as Global Admin because the permission it needs is too powerful for a pipeline. `environments/` holds everything the pipeline manages.

Prod changes wait for a reviewer:

![Deployment waiting for approval before prod](docs/screenshots/07-pipeline-waiting-for-approval.png)

An admin activates membership of a group in PIM, which needs MFA and a justification. Privileged groups also need approval. The group already has the directory role, and membership is removed after 1 to 8 hours depending on the group.

## Policies

| Key | Policy | Applies to |
| --- | --- | --- |
| CA001 | Require MFA | all users |
| CA002 | Block legacy authentication | all users |
| CA003 | Require phishing-resistant MFA | admin roles |
| CA004 | Require MFA on medium/high sign-in risk | all users |
| CA005 | Require password change on high user risk | all users |
| CA006 | Block device code flow | all users |
| CA007 | Require MFA to register security info | all users |
| CA008 | 4 hour sessions, no persistent browser | admin roles |

The break-glass group is excluded from all of them. In dev every policy targets a pilot group instead.

## Checks

CI runs `terraform validate` and `terraform test`, TFLint, Checkov and the tests for `scripts/plan_guard.py`. The guard reads the plan JSON and fails if a policy doesn't exclude the break-glass group, if PIM rules allow permanent access or activation without MFA, or if a control is being removed.

To run the module tests locally:

```sh
cd modules/conditional-access
terraform init -backend=false
terraform test
```

## Docs

- [Setup](docs/setup.md)
- [Design decisions](docs/decisions.md)
- [Threat model](docs/threat-model.md)
- [Attack tests](docs/attack-tests.md)
- [Screenshots](docs/evidence.md)
