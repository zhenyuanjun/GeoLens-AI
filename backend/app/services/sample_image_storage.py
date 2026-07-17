from __future__ import annotations

import shutil
from dataclasses import dataclass
from pathlib import Path
from uuid import UUID, uuid4

from app.core.config import get_settings


@dataclass(frozen=True)
class StoredSampleImage:
    relative_path: Path

    @property
    def public_path(self) -> str:
        return f"/media/{self.relative_path.as_posix()}"


class SampleImageStorage:
    def __init__(self, root_directory: Path) -> None:
        self.root_directory = root_directory

    def save(self, sample_id: UUID, image_bytes: bytes, content_type: str) -> StoredSampleImage:
        relative_path = Path("samples") / str(sample_id) / f"{uuid4().hex}{self._extension(content_type)}"
        destination = self.root_directory / relative_path
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(image_bytes)
        return StoredSampleImage(relative_path=relative_path)

    def resolve(self, relative_path: Path) -> Path:
        root = self.root_directory.resolve()
        destination = (root / relative_path).resolve()
        if destination != root and root not in destination.parents:
            raise ValueError("Image path must remain within sample image storage")
        return destination

    def delete_sample_images(self, sample_id: UUID) -> None:
        sample_directory = self.resolve(Path("samples") / str(sample_id))
        if sample_directory.is_dir():
            shutil.rmtree(sample_directory)

    @staticmethod
    def _extension(content_type: str) -> str:
        normalized = content_type.lower()
        if "png" in normalized:
            return ".png"
        if "heic" in normalized or "heif" in normalized:
            return ".heic"
        return ".jpg"


def get_sample_image_storage() -> SampleImageStorage:
    return SampleImageStorage(Path(get_settings().sample_image_root))
