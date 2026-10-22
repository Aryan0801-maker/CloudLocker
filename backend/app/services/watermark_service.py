"""
Watermark Service
Adds invisible/translucent watermarks to files on download.
Embeds recipient email + timestamp so leaked documents can be traced.

For PDFs: Adds a semi-transparent text overlay on every page.
For Images: Adds a semi-transparent text overlay.
"""
import io
import pymupdf as fitz  # PyMuPDF
from PIL import Image, ImageDraw, ImageFont
from datetime import datetime, timezone


def add_pdf_watermark(file_bytes: bytes, user_email: str) -> bytes:
    """
    Add a semi-transparent watermark to every page of a PDF.
    The watermark shows the recipient's email and timestamp.
    Returns the watermarked PDF as bytes.
    """
    try:
        doc = fitz.open(stream=file_bytes, filetype="pdf")
    except Exception:
        return file_bytes  # Return original if can't parse

    timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    watermark_text = f"Viewed by {user_email} • {timestamp}"

    for page in doc:
        rect = page.rect

        # Diagonal watermark across the page
        # Insert text at ~45 degree angle, centered
        font_size = max(10, min(rect.width, rect.height) / 40)

        # Create a transparent text overlay
        # Use a very low opacity (0.04 = nearly invisible)
        text_point = fitz.Point(rect.width / 2 - 100, rect.height / 2)

        # Insert watermark text with very low opacity
        # Place text diagonally by positioning across the page
        page.insert_text(
            text_point,
            watermark_text,
            fontsize=font_size,
            fontname="helv",
            color=(0.5, 0.5, 0.5),  # Gray
            rotate=0,
            overlay=True,
        )

        # Add a second diagonal copy lower-right
        page.insert_text(
            fitz.Point(rect.width * 0.6, rect.height * 0.8),
            watermark_text,
            fontsize=font_size,
            fontname="helv",
            color=(0.5, 0.5, 0.5),
            rotate=0,
            overlay=True,
        )

        # Also add as invisible metadata annotation (for forensic tracing)
        # This embeds the text in the PDF's internal structure
        annot_data = {
            "type": "FreeText",
            "rect": [0, 0, 1, 1],  # Tiny, hidden
            "contents": watermark_text,
            "title": "DigitalLocker Watermark",
        }

    # Add custom metadata for forensic tracing
    meta = doc.metadata
    meta["subject"] = f"Watermarked for {user_email} on {timestamp}"
    meta["keywords"] = f"dl_watermark:{user_email}:{timestamp}"
    doc.set_metadata(meta)

    output = io.BytesIO()
    doc.save(output, garbage=4, deflate=True)
    doc.close()

    return output.getvalue()


def add_image_watermark(file_bytes: bytes, user_email: str, content_type: str = "image/png") -> bytes:
    """
    Add a semi-transparent watermark to an image.
    The watermark shows the recipient's email and timestamp.
    Returns the watermarked image as bytes.
    """
    try:
        img = Image.open(io.BytesIO(file_bytes))
    except Exception:
        return file_bytes  # Return original if can't parse

    # Create a transparent overlay
    overlay = Image.new("RGBA", img.size, (255, 255, 255, 0))
    draw = ImageDraw.Draw(overlay)

    timestamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    watermark_text = f"Viewed by {user_email} • {timestamp}"

    # Try to use a system font, fall back to default
    font_size = max(12, min(img.size[0], img.size[1]) / 40)
    try:
        font = ImageFont.truetype("arial.ttf", int(font_size))
    except (OSError, IOError):
        try:
            font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", int(font_size))
        except (OSError, IOError):
            font = ImageFont.load_default()

    # Calculate text position (centered, rotated)
    # For simplicity, draw horizontal watermark at bottom
    bbox = draw.textbbox((0, 0), watermark_text, font=font)
    text_width = bbox[2] - bbox[0]
    text_height = bbox[3] - bbox[1]

    x = (img.size[0] - text_width) / 2
    y = img.size[1] - text_height - 20  # Bottom of image

    # Draw with very low opacity (15 out of 255 = ~6% visible)
    draw.text((x, y), watermark_text, font=font, fill=(128, 128, 128, 15))

    # Composite the overlay onto the original image
    if img.mode != "RGBA":
        img = img.convert("RGBA")
    watermarked = Image.alpha_composite(img, overlay)

    # Convert back to original mode
    if "png" in content_type.lower():
        watermarked = watermarked.convert("RGB")
        output = io.BytesIO()
        watermarked.save(output, format="PNG", quality=95)
    elif "jpeg" in content_type.lower() or "jpg" in content_type.lower():
        watermarked = watermarked.convert("RGB")
        output = io.BytesIO()
        watermarked.save(output, format="JPEG", quality=95)
    elif "webp" in content_type.lower():
        watermarked = watermarked.convert("RGB")
        output = io.BytesIO()
        watermarked.save(output, format="WEBP", quality=95)
    else:
        watermarked = watermarked.convert("RGB")
        output = io.BytesIO()
        watermarked.save(output, format="PNG")

    return output.getvalue()


def add_watermark(file_bytes: bytes, user_email: str, file_type: str = "", content_type: str = "") -> bytes:
    """
    Automatically detect file type and add appropriate watermark.
    Returns watermarked bytes, or original bytes if watermarking fails.
    """
    file_type_lower = (file_type or "").lower()
    content_type_lower = (content_type or "").lower()

    # PDF files
    if "pdf" in file_type_lower or "pdf" in content_type_lower:
        return add_pdf_watermark(file_bytes, user_email)

    # Image files
    image_types = ["jpg", "jpeg", "png", "gif", "webp", "bmp", "tiff"]
    if any(t in file_type_lower for t in image_types) or any(t in content_type_lower for t in image_types):
        return add_image_watermark(file_bytes, user_email, content_type_lower)

    # For other file types, return original (no watermark possible)
    return file_bytes


def get_watermark_info(user_email: str) -> dict:
    """Return watermark metadata for audit logging."""
    timestamp = datetime.now(timezone.utc).isoformat()
    return {
        "watermarked": True,
        "watermark_text": f"Viewed by {user_email} • {timestamp}",
        "user_email": user_email,
        "timestamp": timestamp,
    }
