import importlib.util
import json
import sqlite3
import tempfile
import unittest
from decimal import Decimal, localcontext
from pathlib import Path

import duckdb

PIPELINE = Path(__file__).resolve().parents[1]
REPOSITORY = PIPELINE.parents[2]
SPEC = importlib.util.spec_from_file_location(
    "catalog_numbers", PIPELINE / "src/catalog_numbers.py"
)
assert SPEC is not None and SPEC.loader is not None
NUMBERS = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(NUMBERS)
DDL = (REPOSITORY / "docs/plans/knowledge-server/contracts/catalog.sql").read_text()


class CatalogNumbersTest(unittest.TestCase):
    def test_tokens_are_exact_even_with_a_small_decimal_context(self):
        values = [
            Decimal("0.123456789012345678901234567890123456789"),
            Decimal("-23.550000000000000000000000001"),
            9007199254740993,
            Decimal("5e-324"),
            Decimal("1e-10000"),
            Decimal("1e10000"),
            Decimal("-" + "9" * 1000),
        ]
        with localcontext() as context:
            context.prec = 2
            for value in values:
                coefficient, exponent = NUMBERS.number_parts(value)
                self.assertEqual(Decimal(value), Decimal(f"{coefficient}e{exponent}"))

    def test_canonical_parts_and_representation_limits(self):
        for value, expected in [
            (Decimal("-0.000"), ("0", 0)),
            (Decimal("12.50"), ("125", -1)),
            (1000, ("1", 3)),
            (Decimal("-0.125"), ("-125", -3)),
        ]:
            self.assertEqual(expected, NUMBERS.number_parts(value))
        for value in [Decimal("1e10001"), Decimal("1e-10001"), Decimal("9" * 1001)]:
            with self.assertRaises(ValueError):
                NUMBERS.number_parts(value)
        for value in [Decimal("NaN"), Decimal("Infinity"), Decimal("-Infinity")]:
            with self.assertRaises(ValueError):
                NUMBERS.number_parts(value)
        for value in [0.1, True]:
            with self.assertRaises(TypeError):
                NUMBERS.number_parts(value)

    def test_original_json_duckdb_relations_and_sqlite_keep_all_digits(self):
        raw = (
            '{"id":"precision","data":{"label":"Precisão Ω",'
            '"fraction":0.123456789012345678901234567890123456789,'
            '"count":9007199254740993,"small":1e-10000,"large":' + "9" * 1000 + "}}"
        )
        original = json.loads(raw, parse_float=Decimal)
        with tempfile.TemporaryDirectory(prefix="catalog-precision-") as directory:
            path = Path(directory) / "_entity.json"
            path.write_text(raw)
            connection = duckdb.connect(config={"threads": 2, "memory_limit": "512MiB"})
            try:
                connection.execute("SET autoinstall_known_extensions=false")
                connection.execute("SET autoload_known_extensions=false")
                connection.execute(
                    "CREATE TEMP TABLE exact_numbers (owner_id VARCHAR, field VARCHAR, "
                    "coefficient VARCHAR, exponent INTEGER)"
                )
                for field in ("fraction", "count", "small", "large"):
                    coefficient, exponent = NUMBERS.number_parts(original["data"][field])
                    connection.execute(
                        "INSERT INTO exact_numbers VALUES (?,?,?,?)",
                        [original["id"], field, coefficient, exponent],
                    )
                # Numeric leaves are omitted from the typed JSON transformation.
                rows = connection.execute(
                    "SELECT source.id, source.data.label, n.field, n.coefficient, n.exponent "
                    "FROM read_json(?,format='unstructured', "
                    "columns={id:'VARCHAR',data:'STRUCT(label VARCHAR)'}) source "
                    "JOIN exact_numbers n ON n.owner_id=source.id ORDER BY n.field",
                    [str(path)],
                ).fetchall()
            finally:
                connection.close()
            with sqlite3.connect(":memory:") as catalog:
                catalog.executescript(DDL)
                for owner, label, field, coefficient, exponent in rows:
                    self.assertEqual("precision", owner)
                    self.assertEqual("Precisão Ω", label)
                    canonical = f"{coefficient}e{exponent}"
                    catalog.execute(
                        "INSERT INTO numbers VALUES (?,?,?)", (canonical, coefficient, exponent)
                    )
                    actual = catalog.execute(
                        "SELECT value FROM numbers WHERE value=?", (canonical,)
                    ).fetchone()[0]
                    self.assertEqual(Decimal(original["data"][field]), Decimal(actual))
                self.assertEqual(4, catalog.execute("SELECT count(*) FROM numbers").fetchone()[0])


if __name__ == "__main__":
    unittest.main()
