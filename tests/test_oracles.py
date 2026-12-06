import sys, json, tempfile, unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path[:0] = [str(ROOT / "scripts"), str(ROOT / "model")]
from verify import check_transactions, write_trace
from rv32_reference import assemble, execute


class OracleTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name)
        self.trace = self.path / "trace"
        self.tx = self.path / "txn"
        write_trace(self.trace, [(0, 0, 0, 0, 15), (4, 0, 0, 1, 15)])
        self.good = [
            dict(
                request_id=i,
                address=i * 4,
                write=0,
                write_data=0,
                byte_enable=15,
                response_data=(i * 4) ^ 0xA5A5A5E5,
                error=0,
                arrival=i,
                accept_cycle=i + 2,
                complete_cycle=i + 6,
            )
            for i in range(2)
        ]

    def tearDown(self):
        self.tmp.cleanup()

    def run_rows(self, rows):
        self.tx.write_text("\n".join(json.dumps(r) for r in rows))
        return check_transactions(self.trace, self.tx)

    def test_metric_decomposition(self):
        r = self.run_rows(self.good)
        self.assertEqual(
            (r["mean_wait"], r["mean_service"], r["mean_response"]), (2, 4, 6)
        )

    def test_drop_detected(self):
        with self.assertRaises(AssertionError):
            self.run_rows(self.good[:1])

    def test_duplicate_detected(self):
        with self.assertRaises(AssertionError):
            self.run_rows([self.good[0], self.good[0]])

    def test_wrong_data_detected(self):
        self.good[1]["response_data"] ^= 1
        with self.assertRaises(AssertionError):
            self.run_rows(self.good)

    def test_reordered_response_detected(self):
        with self.assertRaises(AssertionError):
            self.run_rows(self.good[::-1])

    def test_impossible_timing_detected(self):
        self.good[0]["complete_cycle"] = 0
        with self.assertRaises(AssertionError):
            self.run_rows(self.good)

    def test_known_instruction_encodings(self):
        code, _ = assemble(
            "lw x1,0(x2)\nadd x3,x1,x4\nsub x5,x3,x6\nbeq x5,x0,8\nebreak"
        )
        self.assertEqual(
            code, [0x00012083, 0x004081B3, 0x406182B3, 0x00028463, 0x00100073]
        )

    def test_wrong_path_store_absent(self):
        code, _ = assemble("beq x0,x0,end\nsw x0,0(x0)\nend: ebreak")
        self.assertEqual(execute(code)["memory"], {})


if __name__ == "__main__":
    unittest.main()
