import unittest
from unittest import mock

import play_production
from play_production import Stop

TESTED = {"releases": [{"name": "0.1.3", "status": "completed", "versionCodes": ["470"]}]}
PREVIOUS = {"releases": [{"name": "0.1.2", "status": "completed", "versionCodes": ["400"]}]}


def in_production(status):
    return {"releases": [{"name": "0.1.3", "status": status, "versionCodes": ["470"]}]}


class PlayProductionTest(unittest.TestCase):
    def release(self, internal=TESTED, production=PREVIOUS, refuse=None, **inputs):
        """Runs the script against a fake Play API and keeps its calls in self.calls."""
        self.calls = []

        def request(method, url, token=None, body=None, form=None):
            path = url.removeprefix(play_production.API)
            self.calls.append((method, path, body))
            if refuse and refuse in (method, path.partition("?")[0]):
                raise Stop("refused")
            return {
                "": {"id": "1"},
                "/1/tracks/internal": internal,
                "/1/tracks/production": production,
            }.get(path, {})

        env = {
            "RELEASE_VERSION": "0.1.3",
            "NOTES_EN": "Faster chat",
            "ROLLOUT": "100",
            "CHECK_ONLY": "false",
            "PLAY_SERVICE_ACCOUNT_JSON": "{}",
            **inputs,
        }
        with (
            mock.patch.object(play_production, "request", request),
            mock.patch.object(play_production, "access_token", return_value="token"),
        ):
            return play_production.run(env)

    def paths(self, method):
        return [path for used, path, _ in self.calls if used == method]

    def sent_release(self):
        return next(body["releases"][0] for method, _, body in self.calls if method == "PUT")

    def assert_nothing_sent(self):
        self.assertFalse([path for path in self.paths("POST") if ":commit" in path])
        self.assertEqual(self.paths("DELETE"), ["/1"])

    def test_sends_the_tested_build_without_cancelling_a_review(self):
        _, sent = self.release()
        self.assertTrue(sent)
        self.assertEqual(self.sent_release()["versionCodes"], ["470"])
        self.assertEqual(self.sent_release()["status"], "completed")
        self.assertIn(
            "/1:commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW", self.paths("POST")
        )
        self.assertEqual(self.paths("DELETE"), [])

    def test_check_only_sends_nothing(self):
        _, sent = self.release(CHECK_ONLY="true")
        self.assertFalse(sent)
        self.assertIn("/1:validate", self.paths("POST"))
        self.assert_nothing_sent()

    def test_refuses_a_version_that_is_not_on_internal_testing(self):
        for inputs in ({"RELEASE_VERSION": "0.1.4"}, {"internal": {}}):
            with self.subTest(inputs), self.assertRaisesRegex(Stop, "isn't on internal testing"):
                self.release(**inputs)
            self.assert_nothing_sent()

    def test_refuses_a_version_already_released_or_halted(self):
        for status, message in (("completed", "already sent"), ("halted", "was halted")):
            with self.subTest(status), self.assertRaisesRegex(Stop, message):
                self.release(production=in_production(status))
            self.assert_nothing_sent()

    def test_discards_the_edit_when_play_refuses(self):
        for step in ("PUT", "/1:commit"):
            with self.subTest(step), self.assertRaisesRegex(Stop, "refused"):
                self.release(refuse=step)
            self.assertEqual(self.paths("DELETE"), ["/1"])

    def test_staged_rollout_can_start_and_grow(self):
        for production in (PREVIOUS, in_production("inProgress")):
            with self.subTest(production):
                self.release(production=production, ROLLOUT="12.5")
                self.assertEqual(self.sent_release()["status"], "inProgress")
                self.assertEqual(self.sent_release()["userFraction"], 0.125)

    def test_refuses_a_rollout_that_is_not_a_percentage(self):
        for value in ("0", "101", "-5", "all", ""):
            with self.subTest(value), self.assertRaisesRegex(Stop, "rollout"):
                self.release(ROLLOUT=value)
            self.assertEqual(self.calls, [])

    def test_release_notes(self):
        self.release(NOTES_EN=r"Faster chat\nNew covers", NOTES_ES="Chat más rápido", NOTES_RU=" ")
        self.assertEqual(
            self.sent_release()["releaseNotes"],
            [
                {"language": "en-US", "text": "Faster chat\nNew covers"},
                {"language": "es-419", "text": "Chat más rápido"},
                {"language": "es-ES", "text": "Chat más rápido"},
            ],
        )

    def test_refuses_missing_or_long_notes(self):
        self.release(NOTES_RU="я" * play_production.NOTES_LIMIT)
        for notes, message in (
            ({"NOTES_EN": " "}, "English notes are empty"),
            ({"NOTES_RU": "я" * (play_production.NOTES_LIMIT + 1)}, "501 characters"),
        ):
            with self.subTest(message), self.assertRaisesRegex(Stop, message):
                self.release(**notes)
            self.assertEqual(self.calls, [])


if __name__ == "__main__":
    unittest.main()
