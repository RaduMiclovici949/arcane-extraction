"""Stage the original approved probe without modifying the reference ZIP."""
from pathlib import Path
from zipfile import ZipFile


def stage(archive, destination, names):
    with ZipFile(archive) as source:
        for name in names:
            (destination / name).write_bytes(source.read(f"Arcane_Extraction_0.3/balance/{name}"))
