"""Check real input forwarding that the bounded Terraform mock suites omit.

Run: uv run --with 'python-hcl2<8' python tests/check_metrics_ha_wiring.py
"""
from pathlib import Path
import unittest
import hcl2

ROOT = Path(__file__).resolve().parents[1]


def blocks(filename, kind):
    with (ROOT / filename).open() as source:
        return {key: value for block in hcl2.load(source).get(kind, [])
                for key, value in block.items()}


class MetricsWiring(unittest.TestCase):
    def test_root_passes_group_to_metrics_server_child(self):
        owned = blocks("main.tf", "module")["metrics-server"]
        self.assertEqual(owned["count"], "${var.create && var.metrics_server.enabled ? 1 : 0}")
        self.assertEqual(owned["configs"], "${var.metrics_server.configs}")
        self.assertEqual(owned["extra_configs"], "${var.metrics_server.extra_configs}")

    def test_existing_chart_receives_nonempty_exporter_overlay(self):
        owned = blocks("main.tf", "resource")["helm_release"]["kube-state-metrics"]
        self.assertEqual(owned["values"],
            "${length(local.kube_state_metrics_chart_overrides) == 0 ? [] : "
            "['${jsonencode(local.kube_state_metrics_chart_overrides)}']}")


if __name__ == "__main__":
    unittest.main()
