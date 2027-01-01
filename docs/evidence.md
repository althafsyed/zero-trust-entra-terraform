# Screenshots

From the lab tenant. Tenant name, IDs, IP addresses and the names of other users are covered.

## Pipeline

First deployment. Dev is applied, and prod waits for a reviewer.

![Pipeline waiting for approval](screenshots/07-pipeline-waiting-for-approval.png)

The same run after the approval.

![Pipeline complete](screenshots/08-pipeline-complete.png)

Enforcing CA001, CA002 and CA006 in prod, 1 Jan 2027. Dev had no changes, so its apply was skipped.

![Pipeline prod enforced](screenshots/16-pipeline-prod-enforced.png)

## Policies

Before: all 16 policies in report-only mode.

![Policies report only](screenshots/09-policies-report-only.png)

After: CA001, CA002 and CA006 are on in dev and prod. The rest are still report-only.

![Policies enforced](screenshots/17-policies-enforced.png)

`labadmin` signs in 30 minutes after the prod change. CA001 in prod applies and its result is Success. MFA was already satisfied in that session, so there was no new prompt.

![Labadmin prod mfa success](screenshots/18-labadmin-prod-mfa-success.png)

## Stolen password (test 1)

The password was right, but the Authenticator request was denied.

![Pat mfa request denied](screenshots/11-pat-mfa-request-denied.png)

The log entry: correct password, and the app notification did not succeed.

![Mfa denied authentication details](screenshots/12-mfa-denied-authentication-details.png)

The same entry. CA001 in dev has the result Failure.

![Mfa denied conditional access](screenshots/13-mfa-denied-conditional-access.png)

## Device code phishing (test 3)

What `pat.pilot` saw after entering the device code.

![Pat device code blocked](screenshots/14-pat-device-code-blocked.png)

The log entry. CA006 blocked it. CA001 is also Failure, because MFA had not been done.

![Device code blocked log](screenshots/15-device-code-blocked-log.png)

## Just-in-time admin access (tests 6 and 8)

All on 31 Dec 2026, IST. The log in the third picture shows UTC.

`alex.admin` asks for 30 minutes in the reports reader group.

![Alex request](screenshots/01-alex-request.png)

`sam.approver` reviews the request.

![Sam approval](screenshots/02-sam-approval.png)

While the role is active, Alex can read the sign-in logs of the whole tenant.

![Alex access active](screenshots/03-alex-access-active.png)

Taken at 02:54, after the 30 minutes: no active assignments.

![Alex access ended](screenshots/06-alex-access-ended.png)

Taken at 03:23: the sign-in, audit and provisioning logs are greyed out. The error on the right is from the Health page.

![Alex logs closed](screenshots/10-alex-logs-closed.png)

## Break-glass accounts (test 12)

`breakglass-01` signs in with its passkey, before the policies were enforced.

![Breakglass 01 passkey](screenshots/04-breakglass-01-passkey.png)

The same for `breakglass-02`.

![Breakglass 02 passkey](screenshots/05-breakglass-02-passkey.png)

`breakglass-01` at 16:22:22 on 1 Jan 2027, with the policies enforced. None of them applied. The log doesn't show which sign-in method was used.

![Breakglass 01 not applied](screenshots/19-breakglass-01-not-applied.png)
