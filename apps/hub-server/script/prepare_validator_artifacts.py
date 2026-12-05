"""Preparo explícito de artefatos locais fixados; não instala nem acessa a rede."""

from __future__ import annotations

import argparse
import hashlib
import io
import json
import os
import tempfile
import zipfile
from pathlib import Path

HUB = Path(__file__).resolve().parents[1]
EXCLUDED = {"backups", "nao-usar", "__pycache__"}
MAX_ARTIFACT = 64 * 1024**2


def obj(value: object) -> dict[str, object]:
    if not isinstance(value, dict) or not all(isinstance(key, str) for key in value):
        raise ValueError("Objeto de contrato inválido")
    return dict(value)


def text(value: object) -> str:
    if not isinstance(value, str):
        raise TypeError("Texto de contrato inválido")
    return value


def load(path: Path) -> dict[str, object]:
    return obj(json.loads(path.read_bytes()))


def checked_root(path: Path) -> Path:
    path = path.absolute()
    if EXCLUDED.intersection(path.parts) or path.resolve() != path or not path.is_dir():
        raise ValueError("Raiz deve ser diretório regular fora dos caminhos excluídos")
    return path


def checked_bytes(path: Path) -> bytes:
    if path.is_symlink() or not path.is_file() or path.stat().st_size > MAX_ARTIFACT:
        raise ValueError("Artefato deve ser arquivo regular de até 64 MiB")
    return path.read_bytes()


def verify(content: bytes, record: dict[str, object]) -> None:
    if len(content) != record["bytes"] or hashlib.sha256(content).hexdigest() != record["sha256"]:
        raise ValueError("Artefato diverge do tamanho ou SHA-256 fixado")


def examples_archive(examples: Path, regulation: Path) -> bytes:
    examples, regulation = checked_root(examples), checked_root(regulation)
    members: dict[str, bytes] = {}
    for source, prefix in (
        (examples, "authoring/examples"),
        (regulation, "tests/fixtures/reading-regulation"),
    ):
        for current, directories, files in os.walk(source, followlinks=False):
            directories[:] = sorted(name for name in directories if name not in EXCLUDED)
            if any((Path(current) / name).is_symlink() for name in directories):
                raise ValueError("Exemplos não aceitam symlinks")
            for filename in sorted(files):
                path = Path(current) / filename
                members[prefix + "/" + path.relative_to(source).as_posix()] = checked_bytes(path)
                if len(members) > 10000 or sum(map(len, members.values())) > MAX_ARTIFACT:
                    raise ValueError("Exemplos excedem o limite de preparo")
    compositions = sorted(
        {
            "/".join(Path(name).parts[: Path(name).parts.index("knowledge")])
            for name in members
            if "knowledge" in Path(name).parts
        }
    )
    members["standalone/knowledge/geo/places/editorial/sample/_entity.json"] = members[
        "authoring/examples/place/_entity.json"
    ]
    members["standalone/knowledge-taxonomies/geo/places/taxonomies/sample/_entity.json"] = members[
        "authoring/examples/vocabulary/_entity.json"
    ]
    members["standalone/knowledge-taxonomies/_standards/sections.json"] = members[
        "authoring/examples/life/knowledge-taxonomies/_standards/sections.json"
    ]
    compositions.append("standalone")
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w", compression=zipfile.ZIP_DEFLATED) as archive:
        for composition in compositions:
            for part in ("knowledge", "knowledge-taxonomies"):
                entry = zipfile.ZipInfo(composition + "/" + part + "/", (2026, 1, 1, 0, 0, 0))
                entry.external_attr = 0o40755 << 16
                archive.writestr(entry, b"")
        for name, content in sorted(members.items()):
            entry = zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0))
            entry.external_attr = 0o100644 << 16
            entry.compress_type = zipfile.ZIP_DEFLATED
            archive.writestr(entry, content)
    return output.getvalue()


def prepare(
    delivery: Path, examples: Path, regulation: Path, duckdb: Path, destination: Path
) -> None:
    destination = destination.absolute()
    protected = EXCLUDED | {"knowledge", "knowledge-test", "knowledge-taxonomies"}
    if protected.intersection(destination.parts) or destination.resolve() != destination:
        raise ValueError("Destino deve ficar fora da fonte e dos caminhos excluídos")
    delivery = checked_root(delivery)
    lock = load(HUB / "pipeline/validator.lock.json")
    fixtures = load(HUB / "pipeline/validator-fixtures.lock.json")
    database = load(HUB / "pipeline/duckdb-wheel.lock.json")
    descriptor_bytes = checked_bytes(delivery / "delivery.json")
    verify(descriptor_bytes, obj(lock["delivery"]))
    descriptor = obj(json.loads(descriptor_bytes))
    if descriptor["identity"] != lock["identity"]:
        raise ValueError("Identidade da entrega diverge do lock")
    pending = {"delivery.json": descriptor_bytes}
    dependencies = lock["dependencies"]
    if not isinstance(dependencies, list):
        raise TypeError("Dependências inválidas")
    for raw in [lock["wheel"], *dependencies]:
        record = obj(raw)
        filename = text(record["filename"])
        content = checked_bytes(delivery / "wheels" / filename)
        verify(content, record)
        pending[filename] = content
    for name in ("runtimeLock", "conformance"):
        record = obj(descriptor[name])
        filename = text(record["path"])
        content = checked_bytes(delivery / filename)
        verify(content, record)
        pending[filename] = content
    content = checked_bytes(duckdb)
    verify(content, database)
    pending[text(database["filename"])] = content
    content = examples_archive(examples, regulation)
    verify(content, obj(fixtures["archive"]))
    pending[text(obj(fixtures["archive"])["filename"])] = content
    verify(pending["conformance.zip"], obj(fixtures["conformance"]))
    destination.mkdir(parents=True, exist_ok=True, mode=0o700)
    destination = checked_root(destination)
    for filename, content in pending.items():
        if Path(filename).name != filename or (destination / filename).is_symlink():
            raise ValueError("Nome de artefato inválido")
        with tempfile.NamedTemporaryFile(dir=destination, delete=False) as temporary:
            temporary.write(content)
            temporary.flush()
            os.fsync(temporary.fileno())
        os.replace(temporary.name, destination / filename)
    print(json.dumps({"prepared": True, "files": len(pending), "installed": False}))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--delivery", type=Path, required=True)
    parser.add_argument("--examples", type=Path, required=True)
    parser.add_argument("--regulation-example", type=Path, required=True)
    parser.add_argument("--duckdb-wheel", type=Path, required=True)
    parser.add_argument("--destination", type=Path, default=HUB / "pipeline/.artifacts/validator")
    args = parser.parse_args()
    prepare(
        args.delivery,
        args.examples,
        args.regulation_example,
        args.duckdb_wheel,
        args.destination,
    )


if __name__ == "__main__":
    main()
