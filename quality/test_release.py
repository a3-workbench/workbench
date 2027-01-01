import unittest

from ci.release_plan import choose_tag


class ReleasePlanTests(unittest.TestCase):
    def test_unchanged_nightly_skips_all_work(self):
        tags = {"nightly-abc"}
        self.assertIsNone(choose_tag("nightly", "", "abc", tags.__contains__))
        self.assertEqual(
            choose_tag("nightly", "", "def", tags.__contains__), "nightly-def"
        )

    def test_stable_versions_are_unique(self):
        self.assertEqual(choose_tag("stable", "v1.0.0", "abc", tag_missing), "v1.0.0")
        with self.assertRaises(ValueError):
            choose_tag("stable", "v1.0.0", "abc", bool)

    def test_invalid_version_never_reaches_github(self):
        for tag in ("", "latest", "v1.0", "v01.0.0", "v1.0.0\nchannel=nightly"):
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                choose_tag("stable", tag, "abc", self.fail)

    def test_api_errors_stop_the_run(self):
        def unavailable(tag):
            raise ConnectionError

        with self.assertRaises(ConnectionError):
            choose_tag("nightly", "", "abc", unavailable)

    def test_verify_does_not_require_a_tag(self):
        self.assertEqual(choose_tag("verify", "", "abc", self.fail), "verify-abc")


def tag_missing(_tag):
    return False
