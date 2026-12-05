import contextlib
import hashlib
import importlib.util
import json
import os
import signal
import sqlite3
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest.mock import patch

PIPELINE = Path(__file__).resolve().parents[1]
SCRIPT = PIPELINE / "src/build.py"
LOCALES = ["pt-BR", "pt-PT", "gn-PY", "en-US", "es-ES", "fr-FR"]
IDS = {
    kind: f"00000000-0000-4000-8000-00000000000{index}"
    for index, kind in enumerate(["product", "manufacturer", "active_ingredient"], 1)
}
LIMITS = {
    "memoryBytes": 536870912,
    "addressSpaceBytes": 4294967296,
    "tempBytes": 4294967296,
    "fileBytes": 2147483648,
    "totalBytes": 8589934592,
    "timeoutSeconds": 600,
    "threads": 2,
}


def source(root, reverse=False, change=False):
    labels = dict.fromkeys(LOCALES, "Tipo com acentuação")
    records = {"taxonomy": [], "term": [], "translation": []}
    for kind, identity in IDS.items():
        records["taxonomy"].append(
            {"id": f"{kind}-types", "domain": kind, "purpose": "type", "labels": labels}
        )
        records["term"].append(
            {
                "id": f"{kind}:root",
                "taxonomyId": f"{kind}-types",
                "parentId": None,
                "position": 0,
                "rank": None,
                "maxSelections": None,
                "labels": labels,
            }
        )
        for locale in LOCALES:
            records["translation"].append(
                {
                    "entityId": identity,
                    "locale": locale,
                    "name": "Alterado" if change and locale == "pt-BR" else "Ação aỹ 🐾",
                    "aliases": ["Ñandutí", "Straße"],
                    "summary": None,
                }
            )
        records[kind] = [
            {"id": identity, "status": "active", "typeTermId": f"{kind}:root", "regionIds": []}
        ]
    records["manufacturer"][0].update(website=None)
    records["active_ingredient"][0].update(
        scientificName="Composto", casNumber=None, atcVetCode=None, denominationStandards=["inn"]
    )
    records["product"][0].update(
        manufacturerId=IDS["manufacturer"],
        activeIngredientIds=[IDS["active_ingredient"]],
        lifeStages=["adult"],
        therapeuticSpectrum=None,
        treatmentKind=None,
        regulatoryIdentifiers=dict.fromkeys(
            ["brazilMapa", "unitedStatesNada", "unitedStatesAnada", "gtinEan"]
        ),
    )
    files = []
    for kind, rows in sorted(records.items(), reverse=reverse):
        path = ("z/" if reverse else "a/") + kind + ".json"
        data = json.dumps(list(reversed(rows)) if reverse else rows, ensure_ascii=False).encode()
        (root / path).parent.mkdir(exist_ok=True)
        (root / path).write_bytes(data)
        files.append(
            {
                "path": path,
                "kind": kind,
                "bytes": len(data),
                "sha256": hashlib.sha256(data).hexdigest(),
            }
        )
    manifest = json.dumps({"formatVersion": 1, "locales": LOCALES, "files": files}).encode()
    (root / "source.json").write_bytes(manifest)
    return hashlib.sha256(manifest).hexdigest()


def request(root, staging, digest):
    editorial = staging / ".editorial"
    editorial.mkdir(exist_ok=True)
    entries = []
    for kind in ["documents", "assets", "media", "document_entities", "document_assets"]:
        path = kind + ".jsonl"
        (editorial / path).write_bytes(b"")
        entries.append(
            {
                "kind": kind,
                "path": path,
                "bytes": 0,
                "rows": 0,
                "sha256": hashlib.sha256(b"").hexdigest(),
            }
        )
    media = json.dumps({"formatVersion": 1, "objects": []}).encode()
    (staging / "media.json").write_bytes(media)
    index = json.dumps(
        {
            "version": 1,
            "files": entries,
            "producerVersions": {"ruby": "4.0.10", "commonmarker": "2.10.1", "marcel": "1.2.1"},
            "mediaManifest": {
                "path": "media.json",
                "sha256": hashlib.sha256(media).hexdigest(),
                "bytes": len(media),
                "objectCount": 0,
                "totalBytes": 0,
            },
        }
    ).encode()
    (editorial / "editorial.json").write_bytes(index)
    return {
        "protocolVersion": 1,
        "releaseId": "10000000-0000-4000-8000-000000000001",
        "sourceRevisionId": digest,
        "codeRevision": "a" * 40,
        "locales": ["en-US", "pt-BR"],
        "revisionRoot": str(root),
        "stagingRoot": str(staging),
        "parentPid": os.getpid(),
        "limits": LIMITS,
        "editorialDigest": hashlib.sha256(index).hexdigest(),
    }


class BuildTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="knowledge-python-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)

    def build(self, name, reverse=False, change=False):
        root = self.root / name
        root.mkdir()
        staging = self.root / (name + "-output")
        staging.mkdir()
        digest = source(root, reverse, change)
        payload = request(root, staging, digest)
        if reverse:
            payload["codeRevision"] = "b" * 40
            payload["releaseId"] = "20000000-0000-4000-8000-000000000002"
        result = subprocess.run(
            [sys.executable, "-I", str(SCRIPT)],
            input=json.dumps(payload),
            text=True,
            capture_output=True,
            timeout=20,
            check=False,
        )
        self.assertEqual(0, result.returncode, result.stdout + result.stderr)
        response = json.loads(result.stdout)
        self.assertTrue(response["ok"])
        return staging, response["report"]

    def test_real_duckdb_exports_native_sqlite_with_relations_unicode_and_indexes(self):
        stage, report = self.build("first")
        self.assertEqual("2.0.1", report["versions"]["duckdb"])
        for artifact in report["artifacts"]:
            path = stage / artifact["path"]
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), artifact["sha256"])
            with contextlib.closing(sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)) as db:
                self.assertEqual("ok", db.execute("PRAGMA integrity_check").fetchone()[0])
                self.assertEqual([], db.execute("PRAGMA foreign_key_check").fetchall())
                self.assertEqual(
                    (IDS["product"], IDS["manufacturer"], IDS["active_ingredient"]),
                    db.execute(
                        "SELECT p.id, m.id, i.id FROM products p "
                        "JOIN manufacturers m ON m.id=p.manufacturer_id "
                        "JOIN product_ingredients pi ON pi.product_id=p.id "
                        "JOIN active_ingredients i ON i.id=pi.ingredient_id"
                    ).fetchone(),
                )
                self.assertEqual(
                    "Ação aỹ 🐾", db.execute("SELECT name FROM entities LIMIT 1").fetchone()[0]
                )
                self.assertEqual(
                    "strasse",
                    db.execute(
                        "SELECT normalized_alias FROM aliases WHERE alias='Straße' LIMIT 1"
                    ).fetchone()[0],
                )
                self.assertIn(
                    "products_manufacturer",
                    {row[1] for row in db.execute("PRAGMA index_list(products)")},
                )

    def test_paths_order_and_provenance_do_not_change_unchanged_artifacts(self):
        _, first = self.build("first")
        _, reordered = self.build("reordered", reverse=True)
        _, changed = self.build("changed", change=True)
        self.assertNotEqual(first["sourceRevisionId"], reordered["sourceRevisionId"])
        self.assertEqual(first["artifacts"], reordered["artifacts"])
        for original, edited in zip(first["artifacts"], changed["artifacts"], strict=True):
            if original["locale"] == "en-US":
                self.assertEqual(original, edited)
            else:
                self.assertNotEqual(original["contentDigest"], edited["contentDigest"])

    def test_sqlite_journals_disappear_only_in_scratch_before_catalog_publication(self):
        spec = importlib.util.spec_from_file_location("knowledge_build", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = module
        spec.loader.exec_module(module)
        root = self.root / "source"
        root.mkdir()
        stage = self.root / "output"
        stage.mkdir()
        payload = request(root, stage, source(root))
        connect = sqlite3.connect
        file_digest = hashlib.file_digest
        commits = []
        hashed = []
        case = self

        class MonitoredConnection(sqlite3.Connection):
            def execute(database, sql, parameters=()):
                path = database.catalog_path
                if (
                    sql != "COMMIT"
                    or path is None
                    or path.name not in {f"{locale}.sqlite3" for locale in payload["locales"]}
                ):
                    return super().execute(sql, parameters)
                journal = Path(str(path) + "-journal")
                case.assertTrue(journal.is_file())
                listed = list(stage.rglob("*"))
                result = super().execute(sql, parameters)
                case.assertFalse(journal.exists())
                for entry in listed:
                    try:
                        entry.lstat()
                    except FileNotFoundError:
                        case.assertTrue(entry.is_relative_to(stage / ".spill"))
                case.assertFalse((stage / path.name).exists())
                commits.append(path.name)
                return result

        def monitored_connect(path, *args, **kwargs):
            database = connect(path, *args, factory=MonitoredConnection, **kwargs)
            database.catalog_path = path if isinstance(path, Path) else None
            return database

        def hash_unpublished(file, algorithm):
            if isinstance(file.name, str) and file.name.endswith(".sqlite3"):
                path = Path(file.name)
                self.assertEqual(stage / ".spill", path.parent)
                self.assertFalse((stage / path.name).exists())
                hashed.append(path.name)
            return file_digest(file, algorithm)

        with (
            patch.object(module.sqlite3, "connect", side_effect=monitored_connect),
            patch.object(module.hashlib, "file_digest", side_effect=hash_unpublished),
        ):
            report = module.build(payload)
        expected = [f"{locale}.sqlite3" for locale in payload["locales"]]
        self.assertEqual(expected, commits)
        self.assertEqual(expected, hashed)
        self.assertFalse((stage / ".spill").exists())
        for artifact in report["artifacts"]:
            path = stage / artifact["path"]
            self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), artifact["sha256"])
            with contextlib.closing(connect(path)) as database:
                self.assertEqual([("ok",)], database.execute("PRAGMA integrity_check").fetchall())

    def test_sql_error_and_interruption_after_first_locale_do_not_report_success(self):
        spec = importlib.util.spec_from_file_location("knowledge_build", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = module
        spec.loader.exec_module(module)
        root = self.root / "source"
        root.mkdir()
        stage = self.root / "output"
        stage.mkdir()
        payload = request(root, stage, source(root))
        with patch.object(module, "PROJECTIONS", "SELECT * FROM nonexistent_table"):
            with self.assertRaises(module.BuildFailure) as error:
                module.build(payload)
            self.assertEqual("build_sql_error", error.exception.code)
        original = module.export_catalog
        calls = []

        def interrupted(*args, **kwargs):
            if calls:
                raise OSError("synthetic interruption")
            calls.append(1)
            return original(*args, **kwargs)

        with patch.object(module, "export_catalog", side_effect=interrupted):
            with self.assertRaises(OSError):
                module.build(payload)
        self.assertEqual(1, len(list(stage.glob("*.sqlite3"))))
        self.assertFalse((stage / "report.json").exists())

    def test_export_does_not_overwrite_an_existing_catalog(self):
        spec = importlib.util.spec_from_file_location("knowledge_build", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        sys.modules[spec.name] = module
        spec.loader.exec_module(module)
        root = self.root / "source"
        root.mkdir()
        stage = self.root / "output"
        stage.mkdir()
        payload = request(root, stage, source(root))
        existing = stage / "en-US.sqlite3"
        existing.write_bytes(b"existing artifact")
        with self.assertRaises(FileExistsError):
            module.build(payload)
        self.assertEqual(b"existing artifact", existing.read_bytes())
        self.assertFalse((stage / ".spill").exists())

    def test_child_dies_when_its_parent_disappears(self):
        code = (
            "import importlib.util, os, sys, time; "
            f"s=importlib.util.spec_from_file_location('knowledge_build',{str(SCRIPT)!r}); "
            "m=importlib.util.module_from_spec(s); sys.modules[s.name]=m; s.loader.exec_module(m); "
            "m.protect_parent(int(sys.argv[1])); print(os.getpid(),flush=True); time.sleep(60)"
        )
        pidfile = self.root / "child.pid"
        parent_code = (
            "import os,subprocess,sys,time; "
            f"f=open({str(pidfile)!r},'w'); "
            f"subprocess.Popen([sys.executable,'-I','-c',{code!r},str(os.getpid())],stdout=f); "
            "time.sleep(60)"
        )
        parent = subprocess.Popen([sys.executable, "-I", "-c", parent_code])
        child = None
        try:
            deadline = time.monotonic() + 10
            while not pidfile.exists() or not pidfile.read_text().strip():
                self.assertLess(time.monotonic(), deadline)
                time.sleep(0.02)
            child = int(pidfile.read_text())
            parent.kill()
            parent.wait(timeout=5)
            while Path(f"/proc/{child}/stat").exists():
                if Path(f"/proc/{child}/stat").read_text().split()[2] == "Z":
                    break
                self.assertLess(time.monotonic(), deadline)
                time.sleep(0.02)
        finally:
            if parent.poll() is None:
                parent.kill()
                parent.wait(timeout=5)
            if child:
                with contextlib.suppress(ProcessLookupError):
                    os.kill(child, signal.SIGKILL)


if __name__ == "__main__":
    unittest.main()
