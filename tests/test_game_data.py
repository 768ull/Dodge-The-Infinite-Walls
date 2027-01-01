import json
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
GODOT = ROOT / "godot"
BALANCE = GODOT / "data" / "game_balance.json"

class GameDataTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.data = json.loads(BALANCE.read_text(encoding="utf-8"))

    def test_four_original_phases_cover_walls_1_to_50(self):
        phases = self.data["phases"]
        self.assertEqual(len(phases), 4)
        self.assertEqual([(p["from"], p["to"]) for p in phases],
                         [(1, 11), (12, 22), (23, 32), (33, 50)])
        covered = [n for p in phases for n in range(p["from"], p["to"] + 1)]
        self.assertEqual(covered, list(range(1, 51)))

    def test_infinite_bank_contains_one_hundred_entries(self):
        patterns = self.data["infinite_patterns"]
        self.assertEqual(len(patterns), 100)
        self.assertEqual([p["id"] for p in patterns], list(range(1, 101)))

    def test_all_patterns_have_valid_kind_and_safe_action(self):
        allowed_kinds = {"totem", "spikes_side", "spikes_top", "laser",
                         "saw_slide", "low_spikes", "low_laser", "low_totem"}
        allowed_holes = {"left", "right", "jump", "duck"}
        for pattern in self.data["infinite_patterns"]:
            self.assertIn(pattern["kind"], allowed_kinds)
            self.assertIn(pattern["hole"], allowed_holes)
            self.assertGreater(pattern["slide_speed"], 0)
            if pattern["kind"] == "spikes_top":
                self.assertEqual(pattern["hole"], "duck")
            if pattern["kind"].startswith("low_"):
                self.assertEqual(pattern["hole"], "jump")

    def test_phase_values_are_positive_and_ordered(self):
        for phase in self.data["phases"]:
            self.assertLessEqual(phase["from"], phase["to"])
            self.assertGreater(phase["speed"], 0)
            self.assertGreater(phase["spacing"], 0)
            self.assertGreater(phase["bpm"], 0)

    def test_project_targets_current_android_and_mobile_texture_compression(self):
        project = (ROOT / "godot" / "project.godot").read_text(encoding="utf-8")
        preset = (ROOT / "godot" / "export_presets.cfg").read_text(encoding="utf-8")
        self.assertIn("import_etc2_astc=true", project)
        self.assertIn('gradle_build/target_sdk="37"', preset)

    def test_resume_uses_saved_progress_before_new_game_initialization(self):
        game = (ROOT / "godot" / "scripts" / "game.gd").read_text(encoding="utf-8")
        continue_block = game.split("func continue_game() -> void:", 1)[1].split("\nfunc ", 1)[0]
        restore_start = continue_block.index("\n\tstart_game()\n\tnext_wall_number")
        self.assertLess(continue_block.index("var saved_passed"), restore_start)
        self.assertIn("_get_next_unresolved_wall_number()", game)
        self.assertNotIn('"wall_num", passed_walls + 1', game)

    def test_infinite_mode_keeps_rotating_original_phase_ids(self):
        catalog = (ROOT / "godot" / "scripts" / "pattern_catalog.gd").read_text(encoding="utf-8")
        self.assertNotIn('phase["id"] = 5', catalog)
        self.assertIn('phase["color"]', catalog)

    def test_active_scene_is_native_first_person_canvas(self):
        scene = (GODOT / "scenes" / "main.tscn").read_text(encoding="utf-8")
        script = (GODOT / "scripts" / "first_person_game.gd").read_text(encoding="utf-8")
        self.assertIn('type="Control"', scene)
        self.assertIn('first_person_game.gd', scene)
        self.assertIn('"camera_mode": "first_person"', script)
        self.assertIn('"visible_player_model": false', script)
        self.assertIn("func _project(", script)
        self.assertIn("func _draw_corridor(", script)
        self.assertIn("func _draw_wall(", script)

    def test_native_game_has_no_webview_or_html_runtime(self):
        scripts = list((GODOT / "scripts").glob("*.gd"))
        self.assertTrue(scripts)
        text = "\n".join(path.read_text(encoding="utf-8").lower() for path in scripts)
        self.assertNotIn("webview", text)
        self.assertNotIn("javascript", text)
        self.assertNotIn("html5", text)

if __name__ == "__main__":
    unittest.main(verbosity=2)
