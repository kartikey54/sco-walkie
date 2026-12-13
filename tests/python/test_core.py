"""Plain-Python tests for the Walkie core (no IRIS needed): python3 -m unittest discover tests/python"""
import os
import sys
import unittest

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "src", "python"))

from walkie import embed, guard, llm, router  # noqa: E402


def hit(kind, ref, text, score):
    return {"kind": kind, "ref": ref, "title": text, "text": text, "score": score}


class GuardTest(unittest.TestCase):
    facts = {"supplier": {"supplier": "North Pole Confections", "onTimePct": 55.6, "delivered": 304, "late": 135},
             "lot": {"lotNumber": "LOT-179458B8", "expires": "2028-01-14 00:00", "available": 10}, "value": 12345.67}

    def test_exact_numbers_pass(self):
        r = guard.check("North Pole was on time 55.6% of the time, 135 of 304 late.", self.facts)
        self.assertTrue(r["grounded"], r)

    def test_rounded_and_formatted_pass(self):
        r = guard.check("About 56% on time; value $12,346, lot LOT-179458B8 expires 2028-01-14.", self.facts)
        self.assertTrue(r["grounded"], r)

    def test_spoken_dates_pass(self):
        self.assertTrue(guard.check("It expires on January 14th.", self.facts)["grounded"])

    def test_invented_number_fails(self):
        r = guard.check("North Pole was on time 61.2% of the time.", self.facts)
        self.assertFalse(r["grounded"])
        self.assertIn("61.2", r["unsupported"])

    def test_invented_lot_fails(self):
        r = guard.check("Pack LOT-DEADBEEF next.", self.facts)
        self.assertFalse(r["grounded"])

    def test_small_and_spelled_numbers_are_checked(self):
        self.assertFalse(guard.check("3 trucks are running late.", {"trucksRunningLate": 5})["grounded"])
        self.assertFalse(guard.check("Fourteen orders are late.", {"lateOrders": 2})["grounded"])
        self.assertTrue(guard.check("Five trucks are late; the one in Aisle B first.", {"trucksRunningLate": 5})["grounded"])

    def test_extra_text_allows_handbook_numbers(self):
        r = guard.check("Keep it below 55 percent.", {}, extra_text="Aisle C limit 55 percent")
        self.assertTrue(r["grounded"])


class RouterTest(unittest.TestCase):
    def test_alias_said_word_for_word_wins(self):
        hits = [hit("intent", "next_lot", "which lot should I pack next", 0.71), hit("intent", "stock", "how much stock is left", 0.4),
                hit("product", "PART003", "butter cookies", 0.62), hit("product", "PART001", "candy canes", 0.41)]
        p = router.plan("Which lot of candy canes should I pack next?", hits, "all-MiniLM-L6-v2 (onnx)")
        self.assertEqual(p["tool"], "next_lot")
        self.assertEqual(p["args"]["item"], "PART001")

    def test_days_are_parsed(self):
        self.assertEqual(router.days_in("next lot with at least 30 days left"), 30)
        self.assertEqual(router.days_in("good for 2 weeks"), 14)

    def test_command_beats_topic(self):
        hits = [hit("intent", "humidity", "is the air going to be humid", 0.5), hit("intent", "raise_issue", "flag a problem", 0.45)]
        p = router.plan("Report a problem with the dehumidifier", hits)
        self.assertEqual(p["tool"], "raise_issue")

    def test_model_plan_cannot_invent_ids(self):
        rplan = {"tool": "next_lot", "args": {"item": "PART001"}, "entities": {}}
        plan, notes = router.validate_llm_plan({"tool": "next_lot", "item": "PART999"}, rplan, {"product": {"PART001"}})
        self.assertEqual(plan["args"]["item"], "PART001")
        self.assertTrue(any("not in SCO" in n for n in notes))

    def test_model_plan_wrong_types_do_not_crash(self):
        rplan = {"tool": "stock", "args": {"item": "PART001"}, "entities": {}}
        plan, _ = router.validate_llm_plan({"tool": ["stock"], "item": {"x": 1}}, rplan, {"product": {"PART001"}})
        self.assertEqual(plan["tool"], "stock")

    def test_keywords_match_word_starts(self):
        self.assertNotIn("revenue", router.plan("I need to learn this", [])["scores"])

    def test_model_plan_unknown_tool_falls_back(self):
        rplan = {"tool": "humidity", "args": {}, "entities": {}}
        plan, notes = router.validate_llm_plan({"tool": "drop_table"}, rplan, {})
        self.assertEqual(plan["tool"], "humidity")
        self.assertEqual(plan["source"], "router")


class EmbedTest(unittest.TestCase):
    def test_hash_embedder_is_deterministic_and_normalised(self):
        e = embed.HashEmbedder()
        a, b = e.embed(["candy canes", "candy canes"])
        self.assertEqual(a, b)
        self.assertEqual(len(a), embed.DIM)
        self.assertAlmostEqual(sum(x * x for x in a), 1.0, places=6)

    def test_hash_embedder_similarity_is_sensible(self):
        e = embed.HashEmbedder()
        q, near, far = e.embed(["candy cane lot", "candy canes", "honey roasted cashews"])
        dot = lambda x, y: sum(i * j for i, j in zip(x, y))
        self.assertGreater(dot(q, near), dot(q, far))

    def test_get_falls_back_without_model(self):
        self.assertIsInstance(embed.get("/nonexistent"), embed.HashEmbedder)


class LLMTest(unittest.TestCase):
    def test_parse_json_from_prose(self):
        self.assertEqual(llm.parse_json('Sure! {"tool": "stock", "item": "PART001"} hope that helps')["tool"], "stock")
        self.assertIsNone(llm.parse_json("no json here"))

    def test_unreachable_endpoint_reports_error(self):
        r = llm.chat([{"role": "user", "content": "hi"}], "http://127.0.0.1:9", "x", timeout=2)
        self.assertTrue(r["error"])
        self.assertEqual(r["content"], "")


if __name__ == "__main__":
    unittest.main()
