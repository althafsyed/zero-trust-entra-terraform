#!/usr/bin/env python3
"""Safety checks for a Terraform plan, run before anything is applied.

    plan_guard.py check plan.json [--allow-weakening]
    plan_guard.py summary plan.json
    plan_guard.py digest plan.json

The input is the output of `terraform show -json`. Messages name resource addresses
only, never attribute values, so they are safe in the logs of a public repository.
"""

import argparse
import hashlib
import json
import re
import sys

CA_POLICY = "azuread_conditional_access_policy"
PIM_POLICY = "azuread_group_role_management_policy"
PIM_ELIGIBILITY = "azuread_privileged_access_group_eligibility_schedule"
NAMED_LOCATION = "azuread_named_location"

# anything else in a plan is blocked
ALLOWED_TYPES = {CA_POLICY, PIM_POLICY, PIM_ELIGIBILITY, NAMED_LOCATION}
MAX_ACTIVATION_MINUTES = 8 * 60


def managed_changes(plan):
    """Resources that Terraform manages, whether or not they change."""
    return [c for c in plan.get("resource_changes", []) if c.get("mode") == "managed"]


def real_changes(plan):
    return [c for c in managed_changes(plan) if c["change"]["actions"] not in (["no-op"], ["read"])]


def first(blocks):
    """Terraform shows a nested block as a list, which is empty when the block is absent."""
    return blocks[0] if blocks else {}


def duration_minutes(text):
    """Minutes in a PIM duration such as PT8H, PT1H30M or P1D. None if it is anything else."""
    match = re.fullmatch(r"P(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?)?", text or "")
    if not match or not any(match.groups()):
        return None
    days, hours, minutes = (int(group or 0) for group in match.groups())
    return days * 1440 + hours * 60 + minutes


def check_ca_policy(after, break_glass_id):
    users = first(first(after.get("conditions")).get("users"))
    if not break_glass_id or break_glass_id not in (users.get("excluded_groups") or []):
        yield "does not exclude the break-glass group"


def check_pim_policy(after):
    activation = first(after.get("activation_rules"))
    if not activation.get("require_multifactor_authentication"):
        yield "allows activation without MFA"
    if not activation.get("require_justification"):
        yield "allows activation without a justification"
    minutes = duration_minutes(activation.get("maximum_duration"))
    if minutes is None or minutes > MAX_ACTIVATION_MINUTES:
        yield "allows activation for more than 8 hours"
    for block in ("eligible_assignment_rules", "active_assignment_rules"):
        if not first(after.get(block)).get("expiration_required"):
            yield f"allows permanent assignments ({block})"


def check_weakening(change):
    before, after = change["change"].get("before"), change["change"].get("after")
    if "delete" in change["change"]["actions"]:
        yield "removes a security control"
    elif before and before.get("state") == "enabled" and after.get("state") != "enabled":
        yield "stops enforcing a policy"


def check(plan, allow_weakening=False):
    outputs = plan.get("planned_values", {}).get("outputs", {})
    break_glass_id = outputs.get("break_glass_group_object_id", {}).get("value")
    problems = []

    for change in managed_changes(plan):
        kind, after = change["type"], change["change"].get("after")
        found = []
        if kind not in ALLOWED_TYPES:
            found.append(f"has type {kind}, which this pipeline may not manage")
        if after is not None and kind == CA_POLICY:
            found.extend(check_ca_policy(after, break_glass_id))
        if after is not None and kind == PIM_POLICY:
            found.extend(check_pim_policy(after))
        if after is not None and kind == PIM_ELIGIBILITY and after.get("permanent_assignment"):
            found.append("is a permanent assignment")
        if kind in (CA_POLICY, PIM_POLICY) and not allow_weakening:
            found.extend(check_weakening(change))
        problems.extend(f"{change['address']} {problem}" for problem in found)

    return problems


def changed_fields(change):
    """Names of the top-level fields an update touches, never their values."""
    if change["actions"] != ["update"]:
        return ""
    before, after = change.get("before") or {}, change.get("after") or {}
    unknown = change.get("after_unknown") or {}
    fields = {key for key in {*before, *after} if before.get(key) != after.get(key)}
    return ", ".join(sorted(fields | {key for key, value in unknown.items() if value is True}))


def summary(plan):
    changes = real_changes(plan)
    if not changes:
        return "No changes."
    lines = ["| Action | Resource | Changed fields |", "| --- | --- | --- |"]
    lines += [
        f"| {' then '.join(c['change']['actions'])} | `{c['address']}` | {changed_fields(c['change'])} |"
        for c in changes
    ]
    return "\n".join(lines)


def digest(plan):
    """Fingerprint of the exact changes, so an apply can prove it matches what was approved."""
    changes = [
        [c["address"], c["change"]["actions"], c["change"].get("before"), c["change"].get("after"),
         c["change"].get("after_unknown")]
        for c in real_changes(plan)
    ]
    return hashlib.sha256(json.dumps(sorted(changes, key=lambda c: c[0]), sort_keys=True).encode()).hexdigest()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("command", choices=["check", "summary", "digest"])
    parser.add_argument("plan")
    parser.add_argument("--allow-weakening", action="store_true",
                        help="permit removing or un-enforcing a control, after review")
    args = parser.parse_args()

    with open(args.plan, encoding="utf-8") as handle:
        plan = json.load(handle)

    if args.command == "summary":
        print(summary(plan))
    elif args.command == "digest":
        print(digest(plan))
    else:
        problems = check(plan, args.allow_weakening)
        for problem in problems:
            print(f"BLOCKED: {problem}", file=sys.stderr)
        if problems:
            sys.exit(1)
        print("Plan guard passed.")


if __name__ == "__main__":
    main()
