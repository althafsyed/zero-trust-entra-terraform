import copy
import sys
from pathlib import Path

import pytest

sys.path.insert(0, str(Path(__file__).parents[1]))
import plan_guard  # noqa: E402

BREAK_GLASS = "bg-id"


def resource(kind, after, actions=("create",), before=None):
    return {
        "address": f"{kind}.x", "mode": "managed", "type": kind,
        "change": {"actions": list(actions), "before": before, "after": after, "after_unknown": {}},
    }


def ca_policy(state="enabled", excluded=(BREAK_GLASS,)):
    return {"state": state, "conditions": [{"users": [{"excluded_groups": list(excluded)}]}]}


def pim_policy(**activation):
    rules = {"require_multifactor_authentication": True, "require_justification": True, "maximum_duration": "PT2H"}
    return {
        "activation_rules": [{**rules, **activation}],
        "eligible_assignment_rules": [{"expiration_required": True}],
        "active_assignment_rules": [{"expiration_required": True}],
    }


def plan(*resources):
    return {
        "planned_values": {"outputs": {"break_glass_group_object_id": {"value": BREAK_GLASS}}},
        "resource_changes": list(resources),
    }


def test_good_plan_passes():
    assert plan_guard.check(plan(
        resource(plan_guard.CA_POLICY, ca_policy()),
        resource(plan_guard.PIM_POLICY, pim_policy()),
        resource(plan_guard.PIM_ELIGIBILITY, {"duration": "P90D"}),
    )) == []


@pytest.mark.parametrize("excluded", [(), ("someone-else",)])
def test_policy_must_exclude_break_glass(excluded):
    problems = plan_guard.check(plan(resource(plan_guard.CA_POLICY, ca_policy(excluded=excluded))))
    assert "break-glass" in problems[0]


def test_unchanged_policy_is_still_checked():
    bad = ca_policy(excluded=())
    assert plan_guard.check(plan(resource(plan_guard.CA_POLICY, bad, ["no-op"], bad)))


def test_fails_closed_when_break_glass_output_is_missing():
    broken = plan(resource(plan_guard.CA_POLICY, ca_policy()))
    broken["planned_values"] = {}
    assert plan_guard.check(broken)


@pytest.mark.parametrize("rule", [
    {"require_multifactor_authentication": False},
    {"require_justification": False},
    {"maximum_duration": "PT8H30M"},
    {"maximum_duration": "P1D"},
    {"maximum_duration": None},
])
def test_weak_activation_rules_are_blocked(rule):
    assert plan_guard.check(plan(resource(plan_guard.PIM_POLICY, pim_policy(**rule))))


def test_permanent_assignments_are_blocked():
    policy = pim_policy()
    policy["eligible_assignment_rules"] = [{"expiration_required": False}]
    assert plan_guard.check(plan(resource(plan_guard.PIM_POLICY, policy)))
    assert plan_guard.check(plan(resource(plan_guard.PIM_ELIGIBILITY, {"permanent_assignment": True})))


@pytest.mark.parametrize("change", [
    resource(plan_guard.CA_POLICY, None, ["delete"], ca_policy()),
    resource(plan_guard.CA_POLICY, ca_policy(), ["delete", "create"], ca_policy()),
    resource(plan_guard.CA_POLICY, ca_policy("disabled"), ["update"], ca_policy()),
])
def test_weakening_needs_an_explicit_flag(change):
    assert plan_guard.check(plan(change))
    assert plan_guard.check(plan(change), allow_weakening=True) == []


def test_flag_does_not_excuse_a_missing_exclusion():
    assert plan_guard.check(plan(resource(plan_guard.CA_POLICY, ca_policy(excluded=()))), allow_weakening=True)


def test_unexpected_resource_types_are_blocked():
    assert plan_guard.check(plan(resource("azuread_application_password", {})))


def test_summary_names_changed_fields_without_values():
    before = {"duration": "P30D", "justification": "same"}
    text = plan_guard.summary(plan(resource(
        plan_guard.PIM_ELIGIBILITY, {"duration": "P90D", "justification": "same"}, ["update"], before)))
    assert "duration" in text
    assert "justification" not in text and "P90D" not in text and "P30D" not in text


def test_summary_has_addresses_but_no_values():
    text = plan_guard.summary(plan(resource(plan_guard.CA_POLICY, ca_policy())))
    assert f"{plan_guard.CA_POLICY}.x" in text
    assert BREAK_GLASS not in text


def test_digest_tracks_changes_only():
    original = plan(resource(plan_guard.CA_POLICY, ca_policy()))
    changed = copy.deepcopy(original)
    changed["resource_changes"][0]["change"]["after"]["state"] = "disabled"
    unchanged_extra = copy.deepcopy(original)
    unchanged_extra["resource_changes"].append(resource(plan_guard.PIM_POLICY, pim_policy(), ["no-op"]))

    assert plan_guard.digest(original) != plan_guard.digest(changed)
    assert plan_guard.digest(original) == plan_guard.digest(unchanged_extra)
