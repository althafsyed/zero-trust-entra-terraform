# Attack tests

Run against the lab tenant with the accounts from [setup](setup.md).

Add the date and result for each, and a screenshot in [evidence.md](evidence.md) with tenant name, IPs and IDs hidden. Tests with an empty result haven't been run yet.

Tests 1 to 5 need the policy to be enforced for `pat.pilot` in dev. In report-only mode, look at the **Report-only** tab of the sign-in log entry instead.

| # | Attack | Policy | How | Expected | Result |
| --- | --- | --- | --- | --- | --- |
| 1 | Sign in with a stolen password | CA001 | Sign in as `pat.pilot` in a private window, knowing only the password | MFA prompt, no access | 1 Jan 2027: passed. The password was accepted, the Authenticator request was denied and there was no access. The log entry shows CA001 in dev with result Failure. |
| 2 | Password spray over legacy protocols | CA002 | Connect with an old client that uses basic authentication | Blocked, client app shown as legacy | |
| 3 | Device code phishing | CA006 | Run `az login --use-device-code --allow-no-subscriptions` and enter the code as `pat.pilot` | Blocked by CA006 | 1 Jan 2027: passed. Blocked with error 53003, the sign-in log shows CA006 with result Failure and control Block. |
| 4 | Sign in from an anonymous network | CA004 | Sign in as `pat.pilot` through Tor Browser | Risky sign-in detected, MFA required | |
| 5 | Register an attacker's MFA method | CA007 | With only the password, open `https://aka.ms/mysecurityinfo` | MFA required before anything can be registered | |
| 6 | Use an admin role without activating it | PIM | As `alex.admin`, try to open a report that needs the role | Access denied | 31 Dec 2026: passed. The tenant sign-in logs were greyed out and the Health page returned 401, insufficient privileges. While the role was active, Alex could read the sign-in logs. |
| 7 | Approve your own request | PIM | Make `alex.admin` an approver too, then request and try to approve | Not possible | |
| 8 | Keep access after the time limit | PIM | Activate for 30 minutes and check membership afterwards | Membership removed | 31 Dec 2026: passed. `sam.approver` approved the request at about 02:14 IST. By 02:54 there was no active assignment left. |
| 9 | Weaken a policy in the portal | Drift | Set a dev policy to **Off**, then run the drift workflow | An issue names the policy | |
| 10 | Remove the break-glass exclusion | Guard | In a pull request, remove `excluded_groups` from the module | Tests and the plan guard fail | |
| 11 | Use the write identity from a pull request | OIDC | In a pull request, make the plan job use an apply client ID | Sign-in fails because the subject does not match | |
| 12 | Emergency access still works | Break-glass | Sign in with an emergency account while the policies are enforced | Access granted | 1 Jan 2027: passed with CA001, CA002 and CA006 enforced. `breakglass-01` got into the Azure portal and the log shows all three as Not Applied in dev and prod. The entry has no authentication details, so it doesn't show which method was used. |

Undo the changes from tests 7, 9, 10 and 11 afterwards.

Exchange Online has already turned off basic authentication for most protocols, so test 2 may fail before Conditional Access sees it. If so, use the **What If** tool with the client app set to **Other clients**, and say so in the result.
