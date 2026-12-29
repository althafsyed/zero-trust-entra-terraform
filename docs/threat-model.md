# Threat model

| Threat | Control | Gap |
| --- | --- | --- |
| Password spray, reused passwords | CA001, CA002 | MFA fatigue on push prompts |
| Phishing an admin | CA003 | Malware on the admin's device |
| Device code phishing | CA006 | Consent phishing |
| Stolen session token | CA004, CA008 | Token works until it expires. Compliant device rules would help but need Intune |
| Attacker adds their own MFA method | CA007 | New users need a Temporary Access Pass or a trusted IP |
| Leaked credentials | CA005 | Relies on Microsoft detecting the leak |
| Compromised admin account | PIM: no standing role, MFA and approval to activate | Standard tier has no approval |
| Requester approves their own request | PIM doesn't allow it | Two people working together |
| Lockout from a bad policy | Break-glass exclusion, checked in the module and the guard | Break-glass sign-in has to be tested regularly |
| Someone joins the break-glass group | Group is role-assignable | Global Admins can still change it |
| Leaked pipeline secret | There isn't one, OIDC only | A compromised runner has a valid token during the job |
| Malicious PR | Read-only identity, nothing for forks | Anyone with push access can read state |
| Branch asks for the prod environment | Environments limited to `main`, reviewer on prod | Set in GitHub, not in code. See [setup](setup.md) |
| Compromised action | Pinned to commit SHAs | Updates still need a look |
| Portal changes | Daily drift check | Up to a day late, and new objects outside Terraform aren't seen |

## Apply identities

These are the most sensitive part. They can turn off Conditional Access policies and change who is eligible for an admin group, so they should be treated like tier 0 accounts.

They can't assign directory roles or create apps. The groups they control can't hold Global Administrator, Privileged Role Administrator or Privileged Authentication Administrator. There is a validation rule for that in `bootstrap/identity`.
