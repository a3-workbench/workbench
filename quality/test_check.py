import contextlib
import io
import tempfile
import unittest
from pathlib import Path

from quality.check import FILE_LIMIT, PROC_LIMIT, main


class StructureTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.enterContext(contextlib.chdir(temp.name))
        self.path = Path("example.odin")

    def check(self, source, status):
        self.path.write_text(source, encoding="utf-8")
        messages = io.StringIO()
        with contextlib.redirect_stderr(messages):
            self.assertEqual(main(), status, messages.getvalue())
        return messages.getvalue()

    def test_file_limit(self):
        source = "".join(f"X{i} :: {i}\n" for i in range(FILE_LIMIT))
        self.check(source + "// a note\n\n", 0)
        self.assertIn("file limit", self.check(source + "Y :: 1\n", 1))

    def test_procedure_limit(self):
        body = "    work()\n" * (PROC_LIMIT - 2)
        self.check("run :: proc() {\n" + body + "}\n", 0)
        message = self.check("\nrun :: proc() {\n" + body + "    work()\n}\n", 1)
        self.assertIn("example.odin:2: run", message)

    def test_multiline_signature_and_nested_blocks(self):
        source = """package example
start :: proc(
    values: [2]int = [2]int{1, 2},
) {
    if values[0] > 0 {
        println("}") // }
    }
    /* outer /* nested */ " */ work() /* " */
    println(`raw
        } // }
    `)
"""
        message = self.check(source + "    work()\n" * PROC_LIMIT + "}\n", 1)
        self.assertIn("example.odin:2: start", message)

    def test_comments_and_literal_braces(self):
        source = """// skipped :: proc() {
/* outer /* } */ " */ run :: proc() {
    println("{")
    println('{')
}
"""
        self.check(source + "/* ignored */\n" * FILE_LIMIT, 0)

    def test_vendor_exclusion(self):
        Path("vendor").mkdir()
        Path("vendor/sdk.odin").write_text("external()\n" * (FILE_LIMIT + 1))
        self.check("package example\n", 0)
