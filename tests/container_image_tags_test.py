"""Image tags after every order of changes on Releases page."""
import itertools
import runpy
import unittest
from pathlib import Path

tags = runpy.run_path(str(Path(__file__).parents[1] / "setup-scripts/update-container-image-tags"))["tags"]


def release(version, minute=0, full=False, draft=False):
    return {"tag_name": f"v{version}", "created_at": f"2026-12-26T18:{minute:02}:00Z",
            "prerelease": not full, "draft": draft}


A, B, C = "0.4.14-20261226-aaaaaaa", "0.4.14-20261226-bbbbbbb", "0.5.0-20261226-ccccccc"


class ImageTags(unittest.TestCase):
    def test_only_pre_releases(self):
        self.assertEqual(tags([release(A, 1), release(B, 2)]), {"latest": B})

    def test_full_release(self):
        self.assertEqual(tags([release(A, 1, full=True), release(B, 2)]),
                         {"latest": B, "0.4.14": A, "0.4": A, "0": A, "stable": A})

    def test_two_releases_of_same_number(self):
        self.assertEqual(tags([release(B, 2, full=True), release(A, 1, full=True)])["0.4.14"], B)

    def test_back_to_pre_release(self):
        self.assertEqual(tags([release(B, 2), release(A, 1, full=True)])["0.4.14"], A)
        self.assertNotIn("0.4.14", tags([release(B, 2), release(A, 1)]))

    def test_fix_for_older_number(self):
        fix = "0.4.15-20261227-ddddddd"
        self.assertEqual(tags([release(fix, 9, full=True), release(C, 3, full=True)]),
                         {"latest": fix, "0.4.15": fix, "0.4": fix, "0.5.0": C, "0.5": C, "0": C, "stable": C})

    def test_compares_numbers_not_text(self):
        ten = "0.10.0-20261226-eeeeeee"
        self.assertEqual(tags([release(ten, 1, full=True), release(C, 2, full=True)])["stable"], ten)

    def test_ignores_drafts_and_other_tags(self):
        by_hand = {**release(A, full=True), "tag_name": "v0.4.14"}
        self.assertEqual(tags([by_hand, release(A, full=True, draft=True)]), {})

    def test_every_order_of_changes(self):
        """Five versions, up to five changes, with or without one run that CI missed."""
        versions = {f"{x}.{y}.{z}-20261226-{i}aaaaaa": ((x, y, z), i)
                    for i, (x, y, z) in enumerate([(0, 4, 13), (0, 4, 14), (0, 4, 14), (0, 5, 0), (0, 4, 14)])}
        for count in range(1, 6):
            for changes in itertools.product(versions, repeat=count):
                for missed in (None, count - 2):
                    full, ever, registry = set(), set(), {}
                    for step, version in enumerate(changes):
                        full ^= {version}
                        ever |= full
                        if step != missed:
                            registry |= tags([release(v, i, v in full) for v, (_, i) in versions.items()])
                    del registry["latest"]
                    self.assertLessEqual(set(registry.values()), ever)
                    for tag, version in registry.items():
                        covered = [v for v in full if tag == "stable" or f"{v.split('-')[0]}.".startswith(f"{tag}.")]
                        if covered:
                            self.assertEqual(version, max(covered, key=versions.get))
                    if full:
                        x, y, z = registry["stable"].split("-")[0].split(".")
                        self.assertEqual({registry[t] for t in (x, f"{x}.{y}", f"{x}.{y}.{z}")}, {registry["stable"]})


if __name__ == "__main__":
    unittest.main()
