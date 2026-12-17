"""Icon generator: the committed SVGs match icons.json, and the renderer's
primitives behave (squircle-clipped bands, deterministic monograms)."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

SPEC = importlib.util.spec_from_file_location(
    "generate_icons", Path(__file__).resolve().parents[1] / "scripts/generate-icons.py")
G = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(G)


class IconGeneratorTest(unittest.TestCase):
    def test_committed_icons_are_current(self):
        self.assertEqual(G.main(["--check"]), 0)

    def test_every_icon_is_valid_svg_on_the_squircle(self):
        for name, spec in G.load().items():
            root = ET.fromstring(G.render(name, spec))
            self.assertEqual(root.get("viewBox"), "0 0 100 100")
            self.assertIn(G.SQUIRCLE_PATH, G.render(name, spec))

    def test_band_stays_inside_the_squircle(self):
        d = G.clip_band(0, 31)
        pts = [tuple(map(float, p.split())) for p in d[2:-2].split(" L ")]
        self.assertTrue(all(-0.01 <= y <= 31.01 for _, y in pts))
        top = [x for x, y in pts if abs(y) < 0.01]
        # Polygon coordinates round to two decimals near the flat top edge.
        self.assertGreater(min(top), 20)  # excludes the curved corners
        self.assertLess(max(top), 80)
        self.assertTrue(all(0 <= x <= 100 for x, _ in pts))

    def test_continuous_outline_has_straight_sides_and_cubic_corners(self):
        self.assertEqual(G.SQUIRCLE_PATH.count("C "), 12)
        self.assertEqual(G.SQUIRCLE_PATH.count("L "), 4)
        self.assertTrue(all(0 <= x <= 100 and 0 <= y <= 100 for x, y in G.SQUIRCLE))
        self.assertIn("M 0.3 0 L 0.7 0", G.geometry_js())
        self.assertIn(str(G.CORNER_RADIUS_RATIO), G.geometry_js())

    def test_shell_uses_the_generated_geometry(self):
        shell = (G.ROOT / "ui/qml/Shell.qml").read_text()
        self.assertIn('import "assets/icons/icon-shape.js" as IconShape', shell)
        self.assertIn("squirclePath: IconShape.path", shell)
        self.assertIn("appIconSize * IconShape.cornerRadiusRatio", shell)
        self.assertEqual((G.ICON_DIR / "icon-shape.js").read_text(), G.geometry_js())

    def test_monogram_is_deterministic_and_renders(self):
        a = G.render("weather", {"monogram": "W"})
        self.assertEqual(a, G.render("weather", {"monogram": "W"}))
        self.assertIn(">W</text>", a)

    def test_repeat_and_bad_layers(self):
        svg = G.render("x", {"background": "#000", "layers": [{"circle": [50, 20, 2], "repeat": 6}]})
        self.assertEqual(svg.count("<circle"), 6)
        with self.assertRaises(ValueError):
            G.render("x", {"background": "#000", "layers": [{"fill": "#fff"}]})

    def test_writes_to_a_chosen_directory(self):
        with tempfile.TemporaryDirectory() as tmp:
            spec = Path(tmp) / "icons.json"
            spec.write_text(json.dumps({"icons": {"demo": {"monogram": "D"}}}))
            self.assertEqual(G.main(["--spec", str(spec), "--out", tmp]), 0)
            self.assertTrue((Path(tmp) / "demo.svg").exists())
            self.assertEqual((Path(tmp) / "icon-shape.js").read_text(), G.geometry_js())


if __name__ == "__main__":
    unittest.main()
