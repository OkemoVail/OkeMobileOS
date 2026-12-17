"""Icon generator: the committed SVGs match icons.json, and the renderer's
primitives behave (squircle-clipped bands, deterministic monograms)."""
import importlib.util
import json
import math
import re
from pathlib import Path
import tempfile
import unittest
import xml.etree.ElementTree as ET

SPEC = importlib.util.spec_from_file_location(
    "generate_icons", Path(__file__).resolve().parents[1] / "scripts/generate-icons.py")
G = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(G)


def outline_segments():
    """Read the real command stream independently of the generator sampler."""
    segments = []
    start = current = None
    for command, *values in G.OUTLINE:
        if command == "M":
            start = current = tuple(values)
        elif command == "L":
            end = tuple(values)
            segments.append((current, end))
            current = end
        elif command == "C":
            points = (current, tuple(values[:2]), tuple(values[2:4]), tuple(values[4:]))
            segments.append(points)
            current = points[-1]
        elif command == "Z" and current != start:
            segments.append((current, start))
    return segments


def point_at(segment, t):
    points = list(segment)
    while len(points) > 1:
        points = [tuple((1-t)*a[k] + t*b[k] for k in (0, 1))
                  for a, b in zip(points, points[1:])]
    return points[0]


def derivatives_at(segment, t):
    n = len(segment) - 1
    first = [tuple(n*(b[k]-a[k]) for k in (0, 1))
             for a, b in zip(segment, segment[1:])]
    second = [tuple((n-1)*(b[k]-a[k]) for k in (0, 1))
              for a, b in zip(first, first[1:])]
    return point_at(first, t), point_at(second, t) if second else (0, 0)


def curvature_at(segment, t):
    velocity, acceleration = derivatives_at(segment, t)
    return (velocity[0]*acceleration[1] - velocity[1]*acceleration[0]) / math.hypot(*velocity)**3


class IconGeometryTest(unittest.TestCase):
    def test_rounder_icon_corner_extent(self):
        self.assertGreaterEqual(G.CORNER_RADIUS_RATIO, 0.25)
        self.assertEqual(G.OUTLINE[0], ("M", 34, 0))

    def test_outline_is_bounded_and_four_way_symmetric(self):
        points = [point_at(segment, i / 64) for segment in outline_segments() for i in range(64)]
        self.assertTrue(all(0 <= x <= 100 and 0 <= y <= 100 for x, y in points))
        self.assertEqual((min(x for x, _ in points), max(x for x, _ in points)), (0, 100))
        self.assertEqual((min(y for _, y in points), max(y for _, y in points)), (0, 100))
        for x, y in points:
            for image in ((100-x, y), (x, 100-y), (y, x)):
                self.assertLess(min(math.dist(image, point) for point in points), 1e-8)

    def test_outline_is_convex_with_no_stationary_corners(self):
        for index, segment in enumerate(outline_segments()):
            for i in range(129):
                t = i / 128
                with self.subTest(segment=index, t=t):
                    self.assertGreater(math.hypot(*derivatives_at(segment, t)[0]), 1)
                    self.assertGreaterEqual(curvature_at(segment, t), -1e-10)

    def test_every_join_has_aligned_forward_tangents(self):
        segments = outline_segments()
        for index, left in enumerate(segments):
            right = segments[(index + 1) % len(segments)]
            a, b = derivatives_at(left, 1)[0], derivatives_at(right, 0)[0]
            with self.subTest(join=index):
                self.assertEqual(left[-1], right[0])
                self.assertGreater(a[0]*b[0] + a[1]*b[1], 0)
                self.assertAlmostEqual((a[0]*b[1] - a[1]*b[0]) / (math.hypot(*a)*math.hypot(*b)), 0, delta=1e-10)

    def test_curvature_is_continuous_at_every_join(self):
        # Tangent continuity alone permits visibly abrupt changes in bending.
        segments = outline_segments()
        for index, left in enumerate(segments):
            right = segments[(index + 1) % len(segments)]
            with self.subTest(join=index):
                self.assertAlmostEqual(curvature_at(left, 1), curvature_at(right, 0), delta=1e-10)
                self.assertAlmostEqual(curvature_at(left, 1-1e-6), curvature_at(right, 1e-6), delta=1e-5)

    def test_glyph_safe_square_remains_inside_outline(self):
        # The central 70% square must not be cut by any convex supporting line.
        for segment in outline_segments():
            for i in range(65):
                t = i / 64
                x, y = point_at(segment, t)
                dx, dy = derivatives_at(segment, t)[0]
                for gx, gy in ((15, 15), (85, 15), (85, 85), (15, 85)):
                    self.assertGreaterEqual(dx*(gy-y) - dy*(gx-x), -1e-8)

    def test_svg_and_overlay_agree_at_small_and_home_icon_sizes(self):
        # Parse the emitted artifacts rather than comparing their source strings.
        overlay_path = re.search(r'var path = "([^"]+)"', G.geometry_js()).group(1)
        tokens = re.findall(r'[MLCZ]|[-+]?\d*\.?\d+(?:e[-+]?\d+)?', overlay_path)
        overlay_commands = [token for token in tokens if token in "MLCZ"]
        overlay_coordinates = [float(token) for token in tokens if token not in "MLCZ"]
        for name, spec in G.load().items():
            svg = ET.fromstring(G.render(name, spec))
            background = svg.find("{http://www.w3.org/2000/svg}path")
            tokens = re.findall(r'[MLCZ]|[-+]?\d*\.?\d+(?:e[-+]?\d+)?', background.get("d"))
            self.assertEqual([token for token in tokens if token in "MLCZ"], overlay_commands)
            coordinates = [float(token) for token in tokens if token not in "MLCZ"]
            self.assertEqual(len(coordinates), len(overlay_coordinates))
            for size in (38, 40, 62):
                with self.subTest(icon=name, size=size):
                    for svg_value, overlay_value in zip(coordinates, overlay_coordinates):
                        self.assertAlmostEqual(svg_value*size/100, overlay_value*size, delta=1e-8)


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
        self.assertIn("M 0.34 0 L 0.66 0", G.geometry_js())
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
