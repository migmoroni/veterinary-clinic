import contextlib
import importlib.util
import io
import json
import shutil
import tempfile
import unittest
import zipfile
from pathlib import Path

PIPELINE = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location(
    "prepare_validator_artifacts", PIPELINE.parent / "script/prepare_validator_artifacts.py"
)
assert SPEC is not None and SPEC.loader is not None
PREPARE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PREPARE)


class ValidatorArtifactsTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="validator-artifacts-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.artifacts = PIPELINE / ".artifacts/validator"
        self.lock = json.loads((PIPELINE / "validator.lock.json").read_text())
        self.fixtures = json.loads((PIPELINE / "validator-fixtures.lock.json").read_text())
        content = (self.artifacts / "production-examples.zip").read_bytes()
        PREPARE.verify(content, self.fixtures["archive"])
        with zipfile.ZipFile(io.BytesIO(content)) as archive:
            archive.extractall(self.root / "examples")
        self.delivery = self.root / "delivery"
        (self.delivery / "wheels").mkdir(parents=True)
        for record in [self.lock["wheel"], *self.lock["dependencies"]]:
            shutil.copyfile(
                self.artifacts / record["filename"], self.delivery / "wheels" / record["filename"]
            )
        for name in ("delivery.json", "conformance.zip", "runtime.txt"):
            shutil.copyfile(self.artifacts / name, self.delivery / name)
        self.duckdb = json.loads((PIPELINE / "duckdb-wheel.lock.json").read_text())

    def prepare(self, destination):
        with contextlib.redirect_stdout(io.StringIO()) as output:
            PREPARE.prepare(
                self.delivery,
                self.root / "examples/authoring/examples",
                self.root / "examples/tests/fixtures/reading-regulation",
                self.artifacts / self.duckdb["filename"],
                destination,
            )
        return json.loads(output.getvalue())

    def test_original_examples_and_local_delivery_reproduce_the_pinned_artifacts(self):
        destination = self.root / "prepared"
        self.assertEqual(
            {"prepared": True, "files": 14, "installed": False}, self.prepare(destination)
        )
        self.assertEqual(14, len(list(destination.iterdir())))
        PREPARE.verify(
            (destination / "production-examples.zip").read_bytes(), self.fixtures["archive"]
        )
        for record in [self.lock["wheel"], *self.lock["dependencies"], self.duckdb]:
            PREPARE.verify((destination / record["filename"]).read_bytes(), record)

    def test_a_changed_wheel_is_rejected_before_any_output_is_published(self):
        wheel = self.delivery / "wheels" / self.lock["wheel"]["filename"]
        wheel.write_bytes(wheel.read_bytes() + b"changed")
        destination = self.root / "refused"
        with self.assertRaises(ValueError):
            self.prepare(destination)
        self.assertFalse(destination.exists())

    def test_preparation_cannot_create_files_inside_an_authoring_root(self):
        destination = self.root / "knowledge/should-not-exist"
        with self.assertRaises(ValueError):
            self.prepare(destination)
        self.assertFalse(destination.parent.exists())


if __name__ == "__main__":
    unittest.main()
