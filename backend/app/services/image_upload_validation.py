from __future__ import annotations


MAX_IMAGE_UPLOAD_BYTES = 15 * 1024 * 1024
SUPPORTED_IMAGE_MEDIA_TYPES = frozenset(
    {
        "image/heic",
        "image/heif",
        "image/jpeg",
        "image/jpg",
        "image/png",
    }
)


class UnsupportedImageError(ValueError):
    """Raised when an upload is not a supported raster image type."""


class ImageTooLargeError(ValueError):
    """Raised when an image exceeds the bounded upload size."""


def validate_image_upload(image_bytes: bytes, content_type: str | None) -> None:
    normalized_content_type = (content_type or "").split(";", maxsplit=1)[0].strip().lower()

    if normalized_content_type not in SUPPORTED_IMAGE_MEDIA_TYPES:
        raise UnsupportedImageError

    if len(image_bytes) > MAX_IMAGE_UPLOAD_BYTES:
        raise ImageTooLargeError
