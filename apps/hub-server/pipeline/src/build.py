from __future__ import annotations

import ctypes
import errno
import hashlib
import json
import os
import platform
import re
import resource
import shutil
import signal
import sqlite3
import stat
import struct
import sys
import tempfile
import unicodedata
from collections.abc import Iterator
from contextlib import closing, contextmanager
from dataclasses import dataclass
from pathlib import Path
from typing import TypedDict, cast

import duckdb

PIPELINE = Path(__file__).resolve().parents[1]
DDL = (PIPELINE.parent / "contracts/catalog.sql").read_text(encoding="utf-8")
INGEST = (PIPELINE / "sql/ingest.sql").read_text(encoding="utf-8")
PROJECTIONS = (PIPELINE / "sql/project.sql").read_text(encoding="utf-8")
LOCALES = {"pt-BR", "pt-PT", "gn-PY", "en-US", "es-ES", "fr-FR"}
KINDS = (
    "product",
    "manufacturer",
    "active_ingredient",
    "condition",
    "life",
    "life_metric",
    "place",
    "protocol",
    "taxonomy",
    "term",
    "translation",
    "association",
    "section",
)
EDITORIAL_KINDS = {"documents", "assets", "media", "document_entities", "document_assets"}
LIMITS = {
    "memoryBytes": 536870912,
    "addressSpaceBytes": 4294967296,
    "tempBytes": 4294967296,
    "fileBytes": 2147483648,
    "totalBytes": 8589934592,
    "timeoutSeconds": 600,
    "threads": 2,
}


class BuildFailure(Exception):
    def __init__(self, code: str) -> None:
        self.code = code
        super().__init__(code)


class Artifact(TypedDict):
    locale: str
    path: str
    contentDigest: str
    sha256: str
    bytes: int


class Versions(TypedDict):
    python: str
    duckdb: str
    sqlite: str
    ruby: str
    commonmarker: str
    marcel: str


class MediaManifest(TypedDict):
    path: str
    sha256: str
    bytes: int
    objectCount: int
    totalBytes: int


class Report(TypedDict):
    protocolVersion: int
    schemaVersion: int
    formatVersion: int
    releaseId: str
    sourceRevisionId: str
    codeRevision: str
    locales: list[str]
    versions: Versions
    artifacts: list[Artifact]
    mediaManifest: MediaManifest


def mapping(value: object) -> dict[str, object]:
    if not isinstance(value, dict) or not all(isinstance(key, str) for key in value):
        raise BuildFailure("invalid_source")
    return cast(dict[str, object], value)


def text(value: object) -> str:
    if not isinstance(value, str):
        raise BuildFailure("invalid_source")
    return value


def sequence(value: object) -> list[object]:
    if not isinstance(value, list):
        raise BuildFailure("invalid_source")
    return cast(list[object], value)


def unique_keys(pairs: list[tuple[str, object]]) -> dict[str, object]:
    result: dict[str, object] = {}
    for key, value in pairs:
        if key in result:
            raise BuildFailure("invalid_source")
        result[key] = value
    return result


def reject_constant(_value: str) -> object:
    raise BuildFailure("invalid_source")


def parse(data: bytes) -> dict[str, object]:
    value: object = json.loads(
        data.decode("utf-8"), object_pairs_hook=unique_keys, parse_constant=reject_constant
    )
    return mapping(value)


@dataclass(frozen=True)
class Request:
    release_id: str
    source_id: str
    code_revision: str
    locales: list[str]
    revision_root: Path
    staging_root: Path
    parent_pid: int
    editorial_digest: str

    @classmethod
    def read(cls, payload: dict[str, object]) -> Request:
        expected = {
            "protocolVersion",
            "releaseId",
            "sourceRevisionId",
            "codeRevision",
            "locales",
            "revisionRoot",
            "stagingRoot",
            "parentPid",
            "limits",
            "editorialDigest",
        }
        if (
            set(payload) != expected
            or payload["protocolVersion"] != 1
            or payload["limits"] != LIMITS
        ):
            raise BuildFailure("invalid_source")
        release_id = text(payload["releaseId"])
        source_id = text(payload["sourceRevisionId"])
        code_revision = text(payload["codeRevision"])
        locales = [text(value) for value in sequence(payload["locales"])]
        parent = payload["parentPid"]
        editorial_digest = text(payload["editorialDigest"])
        if (
            not re.fullmatch(
                r"[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}", release_id
            )
            or not re.fullmatch(r"[0-9a-f]{64}", source_id)
            or not re.fullmatch(r"[0-9a-f]{40}", code_revision)
            or not re.fullmatch(r"[0-9a-f]{64}", editorial_digest)
            or not locales
            or len(set(locales)) != len(locales)
            or not set(locales) <= LOCALES
            or type(parent) is not int
            or parent < 1
        ):
            raise BuildFailure("invalid_source")
        revision = Path(text(payload["revisionRoot"]))
        staging = Path(text(payload["stagingRoot"]))
        if (
            not revision.is_absolute()
            or not staging.is_absolute()
            or revision.resolve(strict=True) != revision
            or staging.resolve(strict=True) != staging
            or revision.is_relative_to(staging)
            or staging.is_relative_to(revision)
        ):
            raise BuildFailure("invalid_source")
        return cls(
            release_id,
            source_id,
            code_revision,
            sorted(locales),
            revision,
            staging,
            parent,
            editorial_digest,
        )


def protect_parent(parent_pid: int) -> None:
    libc = ctypes.CDLL(None, use_errno=True)
    prctl = libc.prctl
    prctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong]
    prctl.restype = ctypes.c_int
    if prctl(1, signal.SIGKILL, 0, 0, 0) != 0 or os.getppid() != parent_pid:
        raise BuildFailure("build_cancelled")


def constrain_resources() -> None:
    for kind, limit in (
        (resource.RLIMIT_AS, LIMITS["addressSpaceBytes"]),
        (resource.RLIMIT_FSIZE, LIMITS["fileBytes"]),
        (resource.RLIMIT_CPU, LIMITS["timeoutSeconds"]),
        (resource.RLIMIT_CORE, 0),
    ):
        resource.setrlimit(kind, (limit, limit))
    signal.signal(signal.SIGXFSZ, signal.SIG_IGN)


@contextmanager
def source_file(root: Path, relative: str) -> Iterator[int]:
    parts = relative.split("/")
    if (
        len(relative) > 1024
        or len(parts) > 32
        or not all(re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", part) for part in parts)
    ):
        raise BuildFailure("invalid_source")
    descriptors = [os.open(root, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)]
    try:
        for index, part in enumerate(parts):
            flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
            if index < len(parts) - 1:
                flags |= os.O_DIRECTORY
            descriptors.append(os.open(part, flags, dir_fd=descriptors[-1]))
        if not stat.S_ISREG(os.fstat(descriptors[-1]).st_mode):
            raise BuildFailure("invalid_source")
        yield descriptors[-1]
    finally:
        for descriptor in reversed(descriptors):
            os.close(descriptor)


def normalize_text(value: str) -> str:
    decomposed = unicodedata.normalize("NFKD", value)
    return "".join(char for char in decomposed if not unicodedata.combining(char)).casefold()


def tables(database: sqlite3.Connection) -> list[str]:
    return [
        text(row[0])
        for row in database.execute(
            "SELECT name FROM sqlite_schema "
            "WHERE type='table' AND name<>'catalog_metadata' ORDER BY name"
        )
    ]


def columns(database: sqlite3.Connection, table: str) -> tuple[list[str], list[str]]:
    info = database.execute(f'PRAGMA table_info("{table}")').fetchall()
    names = [text(row[1]) for row in info]
    primary = [text(row[1]) for row in sorted(info, key=lambda row: row[5]) if row[5]]
    return names, primary


def logical_digest(database: sqlite3.Connection, locale: str) -> str:
    digest = hashlib.sha256(b"catalog-logical-v1\n")

    def update(value: object) -> None:
        digest.update(
            (
                json.dumps(value, ensure_ascii=False, separators=(",", ":"), allow_nan=False) + "\n"
            ).encode("utf-8")
        )

    update([1, locale])
    for table in tables(database):
        names, primary = columns(database, table)
        update([table, names])
        order = ", ".join(f'"{name}"' for name in primary)
        for row in database.execute(f'SELECT * FROM "{table}" ORDER BY {order}'):
            update(
                [
                    {"f64": struct.pack(">d", cell).hex()} if isinstance(cell, float) else cell
                    for cell in row
                ]
            )
    return digest.hexdigest()


def ingest(connection: duckdb.DuckDBPyConnection, request: Request) -> None:
    connection.execute(INGEST)
    with source_file(request.revision_root, "source.json") as descriptor:
        with os.fdopen(os.dup(descriptor), "rb") as file:
            data = file.read(32 * 1024 * 1024 + 1)
    if len(data) > 32 * 1024 * 1024 or hashlib.sha256(data).hexdigest() != request.source_id:
        raise BuildFailure("invalid_source")
    manifest = parse(data)
    entries = [mapping(entry) for entry in sequence(manifest["files"])]
    for entry in sorted(entries, key=lambda entry: text(entry["path"])):
        kind = text(entry["kind"])
        if kind in {"media", "document", "asset"}:
            continue
        if kind not in KINDS:
            raise BuildFailure("invalid_source")
        description: list[tuple[object, ...]] = connection.execute(
            f"DESCRIBE src_{kind}"
        ).fetchall()
        types = {text(row[0]): text(row[1]) for row in description}
        with source_file(request.revision_root, text(entry["path"])) as descriptor:
            if (
                os.fstat(descriptor).st_size != entry["bytes"]
                or os.fstat(descriptor).st_size > 33554432
            ):
                raise BuildFailure("invalid_source")
            with os.fdopen(os.dup(descriptor), "rb") as file:
                if hashlib.file_digest(file, "sha256").hexdigest() != entry["sha256"]:
                    raise BuildFailure("invalid_source")
            anchor = f"/proc/self/fd/{descriptor}"
            connection.read_json(
                anchor,
                columns=types,
                format="array",
                maximum_object_size=33554432,
                ignore_errors=False,
            ).insert_into(f"src_{kind}")


def ingest_editorial(
    connection: duckdb.DuckDBPyConnection, request: Request
) -> tuple[MediaManifest, dict[str, str]]:
    root = request.staging_root / ".editorial"
    with source_file(root, "editorial.json") as descriptor:
        with os.fdopen(os.dup(descriptor), "rb") as file:
            data = file.read(33554433)
    if len(data) > 33554432 or hashlib.sha256(data).hexdigest() != request.editorial_digest:
        raise BuildFailure("invalid_source")
    index = parse(data)
    producers = mapping(index["producerVersions"])
    if (
        set(index) != {"version", "producerVersions", "files", "mediaManifest"}
        or index["version"] != 1
        or producers != {"ruby": "4.0.10", "commonmarker": "2.10.1", "marcel": "1.2.1"}
    ):
        raise BuildFailure("invalid_source")
    entries = [mapping(entry) for entry in sequence(index["files"])]
    if (
        len(entries) != len(EDITORIAL_KINDS)
        or {text(entry["kind"]) for entry in entries} != EDITORIAL_KINDS
    ):
        raise BuildFailure("invalid_source")
    for entry in entries:
        kind = text(entry["kind"])
        if (
            set(entry) != {"kind", "path", "bytes", "sha256", "rows"}
            or entry["path"] != f"{kind}.jsonl"
        ):
            raise BuildFailure("invalid_source")
        table = f"src_editorial_{kind}"
        description: list[tuple[object, ...]] = connection.execute(f"DESCRIBE {table}").fetchall()
        types = {text(row[0]): text(row[1]) for row in description}
        with source_file(root, text(entry["path"])) as descriptor:
            if os.fstat(descriptor).st_size != entry["bytes"]:
                raise BuildFailure("invalid_source")
            with os.fdopen(os.dup(descriptor), "rb") as file:
                if hashlib.file_digest(file, "sha256").hexdigest() != entry["sha256"]:
                    raise BuildFailure("invalid_source")
            rows = ingest_jsonl(
                connection,
                descriptor,
                table,
                types,
                request.staging_root,
                count_only=kind == "documents",
            )
        if rows != entry["rows"]:
            raise BuildFailure("invalid_source")
    media = mapping(index["mediaManifest"])
    if (
        set(media) != {"path", "sha256", "bytes", "objectCount", "totalBytes"}
        or media["path"] != "media.json"
    ):
        raise BuildFailure("invalid_source")
    with source_file(request.staging_root, "media.json") as descriptor:
        with os.fdopen(os.dup(descriptor), "rb") as file:
            data = file.read(33554433)
    if (
        len(data) > 33554432
        or len(data) != media["bytes"]
        or hashlib.sha256(data).hexdigest() != media["sha256"]
    ):
        raise BuildFailure("invalid_source")
    objects = [
        {"sha256": row[0], "bytes": row[1], "contentType": row[2], "path": row[3]}
        for row in connection.execute(
            "SELECT DISTINCT sha256, bytes, content_type, object_path "
            "FROM src_editorial_assets ORDER BY sha256"
        ).fetchall()
    ]
    if (
        parse(data) != {"formatVersion": 1, "objects": objects}
        or media["objectCount"] != len(objects)
        or media["totalBytes"] != sum(int(row["bytes"]) for row in objects)
    ):
        raise BuildFailure("invalid_source")
    return cast(MediaManifest, media), {key: text(value) for key, value in producers.items()}


def ingest_jsonl(
    connection: duckdb.DuckDBPyConnection,
    descriptor: int,
    table: str,
    types: dict[str, str],
    staging: Path,
    *,
    count_only: bool = False,
    documents: sqlite3.Connection | None = None,
) -> int:
    rows = 0
    pending = b""
    os.lseek(descriptor, 0, os.SEEK_SET)
    with os.fdopen(os.dup(descriptor), "rb") as source:
        while True:
            size = 0
            with tempfile.NamedTemporaryFile(dir=staging / ".spill", suffix=".jsonl") as batch:
                while size < 8 * 1024**2:
                    line = pending or source.readline(33554433)
                    pending = b""
                    if not line:
                        break
                    if len(line) > 33554432 or not line.endswith(b"\n"):
                        raise BuildFailure("invalid_source")
                    if size and size + len(line) > 8 * 1024**2:
                        pending = line
                        break
                    rows += 1
                    size += len(line)
                    if not count_only:
                        batch.write(line)
                if size == 0:
                    break
                if count_only:
                    continue
                batch.flush()
                batch.seek(0)
                relation = connection.read_json(
                    f"/proc/self/fd/{batch.fileno()}",
                    columns=types,
                    format="newline_delimited",
                    maximum_object_size=33554432,
                    ignore_errors=False,
                )
                if documents is not None:
                    relation = relation.filter("locale = (SELECT locale FROM build_locale)")
                relation.insert_into(table)
                if documents is not None:
                    cursor = connection.execute(
                        "SELECT section_id, markdown, html FROM projected_documents"
                    )
                    while row := cursor.fetchone():
                        documents.execute("INSERT INTO document_rows VALUES (?, ?, ?)", row)
                    connection.execute("DELETE FROM src_editorial_documents")
                connection.execute("CHECKPOINT")
    return rows


def export_documents(
    connection: duckdb.DuckDBPyConnection, database: sqlite3.Connection, staging: Path
) -> None:
    path = staging / ".spill/documents.sqlite3"
    with path.open("xb"):
        pass
    description: list[tuple[object, ...]] = connection.execute(
        "DESCRIBE src_editorial_documents"
    ).fetchall()
    types = {text(row[0]): text(row[1]) for row in description}
    try:
        with closing(sqlite3.connect(path, isolation_level=None)) as spool:
            spool.execute("PRAGMA page_size = 4096")
            spool.execute(f"PRAGMA max_page_count = {LIMITS['fileBytes'] // 4096}")
            spool.execute("PRAGMA cache_size = -8192")
            spool.execute("PRAGMA temp_store = FILE")
            spool.execute("PRAGMA journal_mode = OFF")
            spool.execute(
                "CREATE TABLE document_rows (section_id TEXT PRIMARY KEY NOT NULL, "
                "markdown TEXT NOT NULL, html TEXT NOT NULL) STRICT"
            )
            spool.execute("BEGIN")
            with source_file(staging / ".editorial", "documents.jsonl") as descriptor:
                ingest_jsonl(
                    connection,
                    descriptor,
                    "src_editorial_documents",
                    types,
                    staging,
                    documents=spool,
                )
            if (
                spool.execute("SELECT COUNT(*) FROM document_rows").fetchone()
                != connection.execute("SELECT COUNT(*) FROM src_section").fetchone()
            ):
                raise BuildFailure("invalid_source")
            for row in spool.execute("SELECT * FROM document_rows ORDER BY section_id"):
                database.execute("INSERT INTO documents VALUES (?, ?, ?)", row)
            spool.execute("COMMIT")
    finally:
        path.unlink(missing_ok=True)


def export_catalog(connection: duckdb.DuckDBPyConnection, staging: Path, locale: str) -> Artifact:
    destination = staging / f"{locale}.sqlite3"
    if os.path.lexists(destination):
        raise FileExistsError(destination)
    path = staging / ".spill" / destination.name
    with path.open("xb"):
        pass
    connection.execute("DELETE FROM build_locale")
    connection.execute("INSERT INTO build_locale VALUES (?)", [locale])
    with closing(sqlite3.connect(path, isolation_level=None)) as database:
        database.execute("PRAGMA page_size = 4096")
        database.execute(f"PRAGMA max_page_count = {LIMITS['fileBytes'] // 4096}")
        database.execute("PRAGMA cache_size = -8192")
        database.execute("PRAGMA temp_store = MEMORY")
        database.execute("PRAGMA journal_mode = DELETE")
        database.execute("PRAGMA synchronous = FULL")
        database.executescript(DDL)
        database.execute("BEGIN")
        database.execute("PRAGMA defer_foreign_keys = ON")
        for table in tables(database):
            if table == "documents":
                export_documents(connection, database, staging)
                continue
            names, primary = columns(database, table)
            projected = [
                name for name in names if name not in {"normalized_name", "normalized_alias"}
            ]
            fields = ", ".join(f'"{name}"' for name in projected)
            order = ", ".join(f'"{name}"' for name in primary)
            cursor = connection.execute(f"SELECT {fields} FROM projected_{table} ORDER BY {order}")
            placeholders = ",".join("?" for _ in names)
            while rows := cursor.fetchmany(128):
                materialized = []
                for row in rows:
                    record = dict(zip(projected, row, strict=True))
                    if table == "entities":
                        record["normalized_name"] = normalize_text(text(record["name"]))
                    elif table == "aliases":
                        record["normalized_alias"] = normalize_text(text(record["alias"]))
                    materialized.append(tuple(record[name] for name in names))
                database.executemany(f'INSERT INTO "{table}" VALUES ({placeholders})', materialized)
        digest = logical_digest(database, locale)
        database.execute("INSERT INTO catalog_metadata VALUES (1, 1, ?, ?)", (locale, digest))
        database.execute("COMMIT")
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro&immutable=1", uri=True)) as database:
        if (
            database.execute("PRAGMA integrity_check").fetchall() != [("ok",)]
            or database.execute("PRAGMA foreign_key_check").fetchone() is not None
        ):
            raise BuildFailure("build_sql_error")
    with path.open("rb") as file:
        os.fsync(file.fileno())
        physical = hashlib.file_digest(file, "sha256").hexdigest()
    size = path.stat().st_size
    path.rename(destination)
    return {
        "locale": locale,
        "path": destination.name,
        "contentDigest": digest,
        "sha256": physical,
        "bytes": size,
    }


def build(payload: dict[str, object]) -> Report:
    request = Request.read(payload)
    if platform.python_version() != "3.14.10" or duckdb.__version__ != "2.0.1":
        raise BuildFailure("pipeline_version_mismatch")
    temporary = request.staging_root / ".spill"
    temporary.mkdir(mode=0o700)
    try:
        with closing(
            duckdb.connect(
                str(temporary / "build.duckdb"),
                config={
                    "memory_limit": f"{LIMITS['memoryBytes']}B",
                    "threads": LIMITS["threads"],
                    "async_threads": LIMITS["threads"],
                    "temp_directory": str(temporary),
                    "max_temp_directory_size": f"{LIMITS['tempBytes']}B",
                    "autoinstall_known_extensions": False,
                    "autoload_known_extensions": False,
                    "preserve_insertion_order": False,
                },
            )
        ) as connection:
            connection.execute(
                "SET allowed_directories = ?",
                [
                    [
                        str(request.revision_root) + "/",
                        str(request.staging_root / ".editorial") + "/",
                        str(temporary) + "/",
                    ]
                ],
            )
            connection.execute("SET enable_external_access = false")
            ingest(connection, request)
            media, producers = ingest_editorial(connection, request)
            connection.execute(PROJECTIONS)
            artifacts = [
                export_catalog(connection, request.staging_root, locale)
                for locale in request.locales
            ]
        return {
            "protocolVersion": 1,
            "schemaVersion": 1,
            "formatVersion": 1,
            "releaseId": request.release_id,
            "sourceRevisionId": request.source_id,
            "codeRevision": request.code_revision,
            "locales": request.locales,
            "versions": {
                "python": platform.python_version(),
                "duckdb": duckdb.__version__,
                "sqlite": sqlite3.sqlite_version,
                "ruby": producers["ruby"],
                "commonmarker": producers["commonmarker"],
                "marcel": producers["marcel"],
            },
            "artifacts": artifacts,
            "mediaManifest": media,
        }
    except duckdb.OutOfMemoryException as error:
        raise BuildFailure("build_resource_limit") from error
    except (duckdb.Error, sqlite3.DatabaseError) as error:
        if (
            isinstance(error, sqlite3.DatabaseError)
            and error.sqlite_errorcode == sqlite3.SQLITE_FULL
        ):
            raise BuildFailure("insufficient_storage") from error
        raise BuildFailure("build_sql_error") from error
    finally:
        shutil.rmtree(temporary)


def main() -> int:
    try:
        data = sys.stdin.buffer.read(16385)
        if len(data) > 16384:
            raise BuildFailure("invalid_source")
        payload = parse(data)
        request = Request.read(payload)
        protect_parent(request.parent_pid)
        constrain_resources()
        report = build(payload)
        print(json.dumps({"protocolVersion": 1, "ok": True, "report": report}, ensure_ascii=False))
        return 0
    except BuildFailure as error:
        code = error.code
    except MemoryError:
        code = "build_resource_limit"
    except OSError as error:
        if error.errno in (errno.ENOSPC, errno.EDQUOT):
            code = "insufficient_storage"
        elif error.errno == errno.EFBIG:
            code = "build_resource_limit"
        else:
            code = "build_failed"
    except ValueError, KeyError, TypeError:
        code = "invalid_source"
    except Exception:
        code = "build_failed"
    if code == "build_cancelled":
        code = "build_failed"
    print(json.dumps({"protocolVersion": 1, "ok": False, "error": code}))
    return 1


if __name__ == "__main__":
    sys.exit(main())
