"""Subscription-only local credential checks, not OAuth/token/tier verification.

The official service verifies token validity, entitlement and quota. Never infer
that a local file grants a paid plan, and never accept API-key fallback.
"""

from .contracts import GateError, object_json

POLICY = "chatgpt_plus_or_higher_subscription_only"


def subscription_auth(raw, harness):
    obj = object_json(raw)
    if obj.get("OPENAI_API_KEY") or obj.get("api_keys"):
        raise GateError(
            "API-key credentials are not permitted; use subscription-only ChatGPT login"
        )
    if harness == "codex":
        if obj.get("auth_mode") != "chatgpt":
            raise GateError(
                "Codex requires ChatGPT subscription login, not API-key authentication"
            )
        account = obj.get("tokens")
    elif harness == "freehand":
        accounts = obj.get("accounts")
        active = obj.get("active")
        if not isinstance(accounts, dict) or not isinstance(active, str):
            raise GateError("Freehand requires an active ChatGPT subscription login")
        account = accounts.get(active)
        if not isinstance(account, dict) or account.get("plan_usage") is not True:
            raise GateError("Freehand login must use plan allowance")
    else:
        raise GateError("unknown subscription harness")
    if not isinstance(account, dict) or any(
        not isinstance(account.get(key), str) or not account[key]
        for key in ("access_token", "refresh_token")
    ):
        raise GateError(
            "missing OAuth subscription credentials; sign in with the official harness"
        )
    # Deliberately do not return, print, hash into public metadata or decode tokens.
    return {
        "policy": POLICY,
        "authMode": "chatgpt",
        "tierVerification": "provider_enforced",
    }
