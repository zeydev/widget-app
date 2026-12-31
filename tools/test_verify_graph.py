import tempfile
import unittest
from pathlib import Path

from verify_graph import GraphError, parse_project_yml


class RemotePackageTests(unittest.TestCase):
    def parse(self, location):
        with tempfile.TemporaryDirectory() as folder:
            project = Path(folder) / "project.yml"
            project.write_text(f"""packages:
  BillingKit: {{ path: Packages/BillingKit }}
  purchases-ios-spm:
    {location}
    from: "5.108.1"
targets:
  App:
    dependencies:
      - package: BillingKit
      - package: purchases-ios-spm
        product: RevenueCatUI
""", encoding="utf-8")
            return parse_project_yml(project)

    def test_remote_sdk_does_not_become_a_local_package(self):
        url = "https://github.com/RevenueCat/purchases-ios-spm.git"
        project = self.parse(f"url: {url}")
        self.assertEqual(project["packages"], {"BillingKit": "Packages/BillingKit"})
        self.assertEqual(project["targets"]["App"]["packages"], ["BillingKit"])
        self.assertEqual(project["targets"]["App"]["external"], [url])

    def test_package_still_requires_a_location(self):
        with self.assertRaises(GraphError):
            self.parse("url:")
