import copy
import unittest

from integrations.runner.contracts import GateError
from integrations.runner.runner import encode
from integrations.runner.subscription import POLICY, subscription_auth


class SubscriptionOnly(unittest.TestCase):
    def setUp(self):
        self.tokens = {
            "access_token": "fixture-oauth-access",
            "refresh_token": "fixture-oauth-refresh",
        }
        self.codex = {
            "auth_mode": "chatgpt",
            "OPENAI_API_KEY": None,
            "tokens": self.tokens,
        }
        self.freehand = {
            "active": "fixture-subject",
            "accounts": {"fixture-subject": {**self.tokens, "plan_usage": True}},
        }

    def test_subscription_oauth_is_the_only_accepted_auth_mode(self):
        for name, obj in (("codex", self.codex), ("freehand", self.freehand)):
            report = subscription_auth(encode(obj), name)
            self.assertEqual(report["policy"], POLICY)
            self.assertEqual(report["tierVerification"], "provider_enforced")
            self.assertNotIn("fixture-oauth", str(report))

    def test_api_keys_are_rejected_even_alongside_oauth(self):
        for name, good in (("codex", self.codex), ("freehand", self.freehand)):
            for key in ("OPENAI_API_KEY", "api_keys"):
                obj = dict(good, **{key: "fixture-api-key-not-a-real-key"})
                with (
                    self.subTest(name=name, key=key),
                    self.assertRaises(GateError) as error,
                ):
                    subscription_auth(encode(obj), name)
                self.assertNotIn("fixture-api-key", str(error.exception))

    def test_no_missing_credentials_api_mode_or_non_plan_freehand(self):
        for obj in (
            {},
            dict(self.codex, auth_mode="apikey"),
            dict(self.codex, tokens={}),
        ):
            with self.assertRaises(GateError):
                subscription_auth(encode(obj), "codex")
        for value in (False, None, "true", 1):
            obj = copy.deepcopy(self.freehand)
            obj["accounts"]["fixture-subject"]["plan_usage"] = value
            with self.assertRaises(GateError):
                subscription_auth(encode(obj), "freehand")
